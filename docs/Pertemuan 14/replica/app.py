"""
KALTA FARM — IoT nutrient monitoring dashboard (SOC lab replica).

This is NOT production software. It is a small, intentionally simple replica
of the KALTA FARM ESP32-S3 -> MQTT -> bridge -> database -> dashboard stack,
used to practise hardening, monitoring, and attack/defence in an isolated lab.

Primary data path:
    mqtt_simulator.py -> Mosquitto -> mqtt_bridge.py -> PostgreSQL -> dashboard

HTTP fallback (for a quick start or API testing):
    POST /api/v1/telemetry with X-API-Key

Stack:
    Flask + Flask-SQLAlchemy + Gunicorn
    SQLite (quick start) or PostgreSQL (recommended replica)
    Server-rendered dashboard with inline SVG sparklines (no CDN / internet needed)

Run (development only):
    cp .env.example .env
    python seed.py
    flask --app app run --host 127.0.0.1 --port 8080

Production lab path: Nginx :443 -> Gunicorn 127.0.0.1:8080.
"""
from __future__ import annotations

import hmac
import os
import secrets
from datetime import datetime, timedelta, timezone
from functools import wraps

import click
from dotenv import load_dotenv
from flask import (
    Flask,
    abort,
    flash,
    jsonify,
    redirect,
    render_template,
    request,
    session,
    url_for,
)
from flask_sqlalchemy import SQLAlchemy
from werkzeug.middleware.proxy_fix import ProxyFix
from werkzeug.security import check_password_hash, generate_password_hash

load_dotenv()

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
app = Flask(__name__)

_secret = os.environ.get("SECRET_KEY")
if not _secret:
    _secret = secrets.token_hex(32)
    app.logger.warning("SECRET_KEY not set; using an ephemeral key (sessions reset on restart).")

app.config.update(
    SECRET_KEY=_secret,
    SQLALCHEMY_DATABASE_URI=os.environ.get("DATABASE_URL", "sqlite:///iot.db"),
    SQLALCHEMY_TRACK_MODIFICATIONS=False,
    DEVICE_API_KEY=os.environ.get("DEVICE_API_KEY", ""),
    DEVICE_ID=os.environ.get("DEVICE_ID", "kaltafarm-01"),
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=os.environ.get("COOKIE_SECURE", "0") == "1",
    PERMANENT_SESSION_LIFETIME=timedelta(hours=8),
    MAX_CONTENT_LENGTH=16 * 1024,
)

db = SQLAlchemy(app)

# Nginx is the only network-facing proxy. Trust one X-Forwarded-For/Proto hop
# so audit logs show the real client IP and redirects keep the HTTPS scheme.
app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1)

# Normal operating ranges (used for dashboard badges) and accepted telemetry
# ranges (used for API validation).
NORMAL_RANGES = {
    "ppm": (350.0, 950.0),
    "suhu": (24.0, 32.0),
    "ph": (6.4, 8.6),
    "level": (30.0, 90.0),
}
TELEMETRY_RANGES = {
    "ppm": (0.0, 2000.0),
    "suhu": (-10.0, 60.0),
    "ph": (0.0, 14.0),
    "level": (0.0, 100.0),
}
# Operator-adjustable targets. Keep these narrower than the telemetry ranges:
# a setpoint is a control input, not a raw sensor value.
SETPOINT_RANGES = {
    "ppm_target": (300.0, 1200.0, "ppm"),
    "ph_target": (5.5, 8.0, "pH"),
}
SETPOINT_LABELS = {
    "ppm_target": "Target PPM / TDS",
    "ph_target": "Target pH",
}

METRIC_LABELS = {
    "ppm": "PPM / TDS",
    "suhu": "Suhu Air",
    "ph": "pH Air",
    "level": "Level Nutrisi",
}

METRIC_ICONS = {
    "ppm": "◉",
    "suhu": "🌡",
    "ph": "⚗",
    "level": "▤",
}

METRIC_COLORS = {
    "ppm": "#0f766e",
    "suhu": "#b45309",
    "ph": "#1d4ed8",
    "level": "#6d28d9",
}


# ---------------------------------------------------------------------------
# Models
# ---------------------------------------------------------------------------
class User(db.Model):
    __tablename__ = "users"

    id = db.Column(db.Integer, primary_key=True)
    username = db.Column(db.String(80), unique=True, nullable=False, index=True)
    password_hash = db.Column(db.String(255), nullable=False)
    role = db.Column(db.String(20), nullable=False, default="viewer")
    created_at = db.Column(db.DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class Node(db.Model):
    __tablename__ = "nodes"

    id = db.Column(db.Integer, primary_key=True)
    code = db.Column(db.String(32), unique=True, nullable=False, index=True)
    name = db.Column(db.String(80), nullable=False)
    metric = db.Column(db.String(20), nullable=False)
    unit = db.Column(db.String(16), nullable=False)
    location = db.Column(db.String(80), nullable=False, default="Lab")
    created_at = db.Column(db.DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class Reading(db.Model):
    __tablename__ = "readings"

    id = db.Column(db.Integer, primary_key=True)
    node_id = db.Column(db.Integer, db.ForeignKey("nodes.id"), nullable=False, index=True)
    value = db.Column(db.Float, nullable=False)
    created_at = db.Column(
        db.DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
        index=True,
    )
    node = db.relationship("Node", backref=db.backref("readings", lazy=True))


class Setpoint(db.Model):
    """Operator-set target values. The bridge publishes these to the device."""

    __tablename__ = "setpoints"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(32), unique=True, nullable=False, index=True)
    value = db.Column(db.Float, nullable=False)
    updated_by = db.Column(db.String(80), nullable=False, default="system")
    updated_at = db.Column(
        db.DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc),
        nullable=False,
    )


class DeviceState(db.Model):
    """Last actuator state reported by the ESP32-S3 (simulated relay/pump)."""

    __tablename__ = "device_state"

    id = db.Column(db.Integer, primary_key=True)
    device_id = db.Column(db.String(64), unique=True, nullable=False, index=True)
    pump_status = db.Column(db.String(32), nullable=False, default="unknown")
    last_seen = db.Column(
        db.DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def csrf_token() -> str:
    token = session.get("_csrf")
    if not token:
        token = secrets.token_urlsafe(32)
        session["_csrf"] = token
    return token


def require_csrf() -> None:
    expected = session.get("_csrf", "")
    provided = request.form.get("_csrf", "")
    if not expected or not provided or not hmac.compare_digest(expected, provided):
        abort(400, description="Invalid CSRF token")


def login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if not session.get("user_id"):
            if request.path.startswith("/api/"):
                return jsonify({"error": "unauthorized", "message": "login required"}), 401
            return redirect(url_for("login"))
        return view(*args, **kwargs)

    return wrapped


def require_api_key():
    expected = app.config.get("DEVICE_API_KEY", "")
    provided = request.headers.get("X-API-Key", "")
    if not expected or not provided or not hmac.compare_digest(expected, provided):
        return jsonify({"error": "unauthorized", "message": "valid X-API-Key required"}), 401
    return None


def reading_status(metric: str, value: float) -> str:
    low, high = NORMAL_RANGES.get(metric, (float("-inf"), float("inf")))
    if low <= value <= high:
        return "normal"
    if value < low * 0.8 or value > high * 1.2:
        return "critical"
    return "warning"


def setpoint_payload() -> dict:
    """Return the current setpoints in the shape published to MQTT."""
    rows = {row.name: row for row in Setpoint.query.all()}
    payload = {}
    for name in SETPOINT_RANGES:
        row = rows.get(name)
        payload[name] = round(row.value, 2) if row else None
    return payload


def apply_setpoints(values: dict, actor: str) -> None:
    """Persist already-validated setpoint values."""
    for name, value in values.items():
        if name not in SETPOINT_RANGES:
            continue
        row = Setpoint.query.filter_by(name=name).first()
        if row is None:
            row = Setpoint(name=name, value=value, updated_by=actor)
            db.session.add(row)
        else:
            row.value = value
            row.updated_by = actor
    db.session.commit()
    app.logger.info("setpoints updated actor=%s values=%s", actor, values)


def sparkline_points(values: list[float], width: int = 260, height: int = 56, pad: int = 5) -> str:
    if not values:
        return ""
    low, high = min(values), max(values)
    span = (high - low) or 1.0
    step = (width - 2 * pad) / max(len(values) - 1, 1)
    points = []
    for i, value in enumerate(values):
        x = pad + i * step
        y = height - pad - ((value - low) / span) * (height - 2 * pad)
        points.append(f"{x:.1f},{y:.1f}")
    return " ".join(points)


def iso(dt: datetime | None) -> str | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat()


@app.context_processor
def inject_globals():
    return {
        "csrf_token": csrf_token,
        "metric_labels": METRIC_LABELS,
        "metric_icons": METRIC_ICONS,
        "metric_colors": METRIC_COLORS,
        "reading_status": reading_status,
        "setpoint_labels": SETPOINT_LABELS,
        "setpoint_ranges": SETPOINT_RANGES,
    }


# ---------------------------------------------------------------------------
# Auth routes
# ---------------------------------------------------------------------------
@app.route("/")
def index():
    return redirect(url_for("dashboard") if session.get("user_id") else url_for("login"))


@app.route("/login", methods=["GET", "POST"])
def login():
    if session.get("user_id"):
        return redirect(url_for("dashboard"))

    if request.method == "POST":
        require_csrf()
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")
        user = User.query.filter_by(username=username).first()
        if user and check_password_hash(user.password_hash, password):
            session.clear()
            session["user_id"] = user.id
            session["username"] = user.username
            session["role"] = user.role
            session.permanent = True
            app.logger.info("login success user=%s ip=%s", user.username, request.remote_addr)
            return redirect(url_for("dashboard"))
        app.logger.warning("login failed user=%s ip=%s", username, request.remote_addr)
        flash("Username atau password salah.", "error")

    return render_template("login.html")


@app.post("/logout")
@login_required
def logout():
    require_csrf()
    session.clear()
    return redirect(url_for("login"))


# ---------------------------------------------------------------------------
# Dashboard
# ---------------------------------------------------------------------------
@app.get("/dashboard")
@login_required
def dashboard():
    nodes = Node.query.order_by(Node.id).all()
    series = {}
    latest = {}
    status = {}

    for node in nodes:
        rows = (
            Reading.query.filter_by(node_id=node.id)
            .order_by(Reading.created_at.desc())
            .limit(48)
            .all()
        )
        rows.reverse()
        values = [row.value for row in rows]
        series[node.code] = {
            "points": sparkline_points(values),
            "labels": [row.created_at.strftime("%H:%M") for row in rows],
            "values": values,
        }
        latest[node.code] = values[-1] if values else None
        status[node.code] = reading_status(node.metric, values[-1]) if values else "unknown"

    recent = (
        db.session.query(Reading, Node)
        .join(Node, Reading.node_id == Node.id)
        .order_by(Reading.created_at.desc())
        .limit(12)
        .all()
    )

    setpoints = {row.name: row for row in Setpoint.query.order_by(Setpoint.name).all()}
    device_state = DeviceState.query.filter_by(device_id=app.config["DEVICE_ID"]).first()

    return render_template(
        "dashboard.html",
        nodes=nodes,
        series=series,
        latest=latest,
        status=status,
        recent=recent,
        setpoints=setpoints,
        setpoint_values=setpoint_payload(),
        device_state=device_state,
        now=utcnow(),
    )


@app.post("/setpoints")
@login_required
def update_setpoints_form():
    """Owner-only setpoint update from the dashboard form (C2 authorisation)."""
    require_csrf()
    if session.get("role") != "owner":
        abort(403, description="Hanya owner yang boleh mengubah setpoint.")

    values = {}
    errors = []
    for name, (low, high, unit) in SETPOINT_RANGES.items():
        raw = request.form.get(name, "").strip()
        try:
            value = float(raw)
        except (TypeError, ValueError):
            errors.append(f"{SETPOINT_LABELS[name]} harus berupa angka.")
            continue
        if not (low <= value <= high):
            errors.append(f"{SETPOINT_LABELS[name]} harus {low:g}–{high:g} {unit}.")
            continue
        values[name] = round(value, 2)

    if errors:
        for message in errors:
            flash(message, "error")
        return redirect(url_for("dashboard"))

    apply_setpoints(values, session.get("username", "unknown"))
    flash("Setpoint diperbarui dan akan dikirim ke device melalui MQTT.", "success")
    return redirect(url_for("dashboard"))


# ---------------------------------------------------------------------------
# JSON API
# ---------------------------------------------------------------------------
@app.get("/health")
def health():
    return jsonify(
        {
            "status": "ok",
            "service": "kaltafarm-iot-dashboard",
            "time": iso(utcnow()),
        }
    )


@app.get("/api/v1/nodes")
@login_required
def api_nodes():
    nodes = Node.query.order_by(Node.id).all()
    return jsonify(
        [
            {
                "id": n.id,
                "code": n.code,
                "name": n.name,
                "metric": n.metric,
                "unit": n.unit,
                "location": n.location,
            }
            for n in nodes
        ]
    )


@app.get("/api/v1/readings")
@login_required
def api_readings():
    node_code = request.args.get("node", "").strip()
    try:
        limit = min(max(int(request.args.get("limit", "50")), 1), 500)
    except ValueError:
        return jsonify({"error": "invalid limit"}), 400

    query = Reading.query
    if node_code:
        node = Node.query.filter_by(code=node_code).first()
        if not node:
            return jsonify({"error": "unknown node"}), 404
        query = query.filter_by(node_id=node.id)

    rows = query.order_by(Reading.created_at.desc()).limit(limit).all()
    return jsonify(
        [
            {
                "id": r.id,
                "node": r.node.code,
                "metric": r.node.metric,
                "value": r.value,
                "unit": r.node.unit,
                "created_at": iso(r.created_at),
            }
            for r in rows
        ]
    )


@app.get("/api/v1/setpoints")
@login_required
def api_get_setpoints():
    rows = {row.name: row for row in Setpoint.query.all()}
    return jsonify(
        {
            "device_id": app.config["DEVICE_ID"],
            "setpoints": setpoint_payload(),
            "updated_by": {
                name: rows[name].updated_by for name in SETPOINT_RANGES if name in rows
            },
            "updated_at": {
                name: iso(rows[name].updated_at) for name in SETPOINT_RANGES if name in rows
            },
        }
    )


@app.post("/api/v1/setpoints")
@login_required
def api_update_setpoints():
    if session.get("role") != "owner":
        return jsonify({"error": "forbidden", "message": "owner role required"}), 403

    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "invalid_json"}), 400

    values = {}
    for name, (low, high, unit) in SETPOINT_RANGES.items():
        if name not in payload:
            continue
        try:
            value = float(payload[name])
        except (TypeError, ValueError):
            return jsonify({"error": "invalid_value", "field": name}), 400
        if not (low <= value <= high):
            return (
                jsonify(
                    {
                        "error": "value_out_of_range",
                        "field": name,
                        "min": low,
                        "max": high,
                        "unit": unit,
                    }
                ),
                422,
            )
        values[name] = round(value, 2)

    if not values:
        return jsonify({"error": "no_setpoint_fields"}), 400

    apply_setpoints(values, session.get("username", "unknown"))
    return jsonify({"status": "ok", "device_id": app.config["DEVICE_ID"], "setpoints": setpoint_payload()})


@app.post("/api/v1/telemetry")
def telemetry():
    denied = require_api_key()
    if denied:
        return denied

    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "invalid_json"}), 400

    node_code = str(payload.get("node_code", "")).strip()
    node = Node.query.filter_by(code=node_code).first()
    if not node:
        return jsonify({"error": "unknown_node", "node_code": node_code}), 404

    try:
        value = float(payload.get("value"))
    except (TypeError, ValueError):
        return jsonify({"error": "value must be numeric"}), 400

    low, high = TELEMETRY_RANGES.get(node.metric, (float("-inf"), float("inf")))
    if not (low <= value <= high):
        return jsonify({"error": "value_out_of_range", "min": low, "max": high}), 422

    reading = Reading(node_id=node.id, value=round(value, 2))
    db.session.add(reading)
    db.session.commit()
    app.logger.info("telemetry node=%s value=%.2f ip=%s", node.code, value, request.remote_addr)

    return (
        jsonify(
            {
                "status": "ok",
                "node": node.code,
                "metric": node.metric,
                "value": reading.value,
                "unit": node.unit,
                "created_at": iso(reading.created_at),
            }
        ),
        201,
    )


# ---------------------------------------------------------------------------
# Error handlers & headers
# ---------------------------------------------------------------------------
@app.errorhandler(400)
def bad_request(error):
    if request.path.startswith("/api/"):
        return jsonify({"error": "bad_request", "message": getattr(error, "description", "bad request")}), 400
    return render_template("error.html", code=400, message="Permintaan tidak valid."), 400


@app.errorhandler(403)
def forbidden(error):
    if request.path.startswith("/api/"):
        return (
            jsonify({"error": "forbidden", "message": getattr(error, "description", "forbidden")}),
            403,
        )
    return render_template("error.html", code=403, message="Akses ditolak."), 403


@app.errorhandler(404)
def not_found(error):
    if request.path.startswith("/api/"):
        return jsonify({"error": "not_found"}), 404
    return render_template("error.html", code=404, message="Halaman tidak ditemukan."), 404


@app.errorhandler(413)
def too_large(error):
    return jsonify({"error": "payload_too_large"}), 413


@app.after_request
def security_headers(response):
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "DENY")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    response.headers.setdefault(
        "Content-Security-Policy",
        "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; base-uri 'self'; form-action 'self'",
    )
    if request.path.startswith(("/dashboard", "/login")) or request.path.startswith("/api/"):
        response.headers.setdefault("Cache-Control", "no-store")
    return response


@app.cli.command("set-password")
@click.argument("username")
@click.option("--password", prompt=True, hide_input=True, confirmation_prompt=True)
def set_password_command(username: str, password: str):
    """Set a user's password without reseeding the database."""
    user = User.query.filter_by(username=username).first()
    if not user:
        raise click.ClickException(f"user not found: {username}")
    user.password_hash = generate_password_hash(password)
    db.session.commit()
    click.echo(f"password updated for {username}")


if __name__ == "__main__":
    # Development only. Use Gunicorn behind Nginx for the lab "production" run.
    app.run(host="127.0.0.1", port=8080, debug=False)
