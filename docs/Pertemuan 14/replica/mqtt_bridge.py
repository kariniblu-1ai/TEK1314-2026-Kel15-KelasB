#!/usr/bin/env python3
"""MQTT -> database bridge for the KALTA FARM replica.

This service is the small "backend/bridge" layer from the real project:

    ESP32-S3 / simulator --MQTT--> Mosquitto --subscribe--> this bridge
                                                   |
                                                   v
                                            PostgreSQL/SQLite
                                                   |
                                                   v
                                             Flask dashboard

It also polls the ``setpoints`` table and publishes changes back to the device
on ``kaltafarm/<device_id>/setpoint``. The real project uses Firebase; this
replica uses PostgreSQL/SQLite and documents the difference in the tech-stack
declaration.

Run (development):
    cp .env.example .env
    python seed.py
    python mqtt_bridge.py

Run (systemd):
    sudo systemctl enable --now kalta-mqtt-bridge
"""
from __future__ import annotations

import json
import logging
import os
import signal
import sys
import threading
import time
from datetime import datetime, timezone

import paho.mqtt.client as mqtt

from app import DeviceState, Node, Reading, TELEMETRY_RANGES, app, db, setpoint_payload

logging.basicConfig(
    level=os.environ.get("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
LOG = logging.getLogger("kalta-bridge")

MQTT_HOST = os.environ.get("MQTT_HOST", "127.0.0.1")
MQTT_PORT = int(os.environ.get("MQTT_PORT", "1883"))
MQTT_USERNAME = os.environ.get("MQTT_USERNAME", "")
MQTT_PASSWORD = os.environ.get("MQTT_PASSWORD", "")
MQTT_TOPIC = os.environ.get("MQTT_TOPIC", "kaltafarm/+/telemetry")
MQTT_TLS = os.environ.get("MQTT_TLS", "0") == "1"
MQTT_CA_CERT = os.environ.get("MQTT_CA_CERT", "")
MQTT_INSECURE = os.environ.get("MQTT_INSECURE", "0") == "1"
MQTT_SETPOINT_INTERVAL = float(os.environ.get("MQTT_SETPOINT_INTERVAL", "5"))
DEVICE_ID = os.environ.get("DEVICE_ID", "kaltafarm-01")

METRIC_TO_NODE = {
    "ppm": "node-ppm",
    "suhu": "node-suhu",
    "ph": "node-ph",
    "level": "node-level",
}

# Only these states are accepted from the device; arbitrary strings would make
# the dashboard/status field untrusted text.
PUMP_STATES = {"idle", "dosing_ppm", "dosing_ph", "off", "error"}

# MQTT messages are tiny JSON; reject oversized payloads before JSON parsing.
MAX_PAYLOAD_BYTES = 8192

STOP = threading.Event()


def parse_timestamp(raw: object) -> datetime:
    """Accept ISO-8601, Unix seconds, or an empty value."""
    if raw in (None, ""):
        return datetime.now(timezone.utc)
    if isinstance(raw, (int, float)):
        return datetime.fromtimestamp(float(raw), tz=timezone.utc)
    text = str(raw).strip()
    if text.isdigit():
        return datetime.fromtimestamp(float(text), tz=timezone.utc)
    try:
        parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        LOG.warning("invalid ts=%r; using server time", raw)
        return datetime.now(timezone.utc)
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def on_connect(client, userdata, flags, reason_code, properties=None):
    code = getattr(reason_code, "value", reason_code)
    if code == 0:
        LOG.info("connected to MQTT broker %s:%s", MQTT_HOST, MQTT_PORT)
        client.subscribe(MQTT_TOPIC, qos=1)
        LOG.info("subscribed to %s", MQTT_TOPIC)
    else:
        LOG.error("MQTT connection refused: %s", reason_code)


def on_disconnect(client, userdata, flags, reason_code, properties=None):
    LOG.warning("disconnected from MQTT broker: %s", reason_code)


def on_message(client, userdata, message):
    if len(message.payload) > MAX_PAYLOAD_BYTES:
        LOG.warning(
            "rejected oversized payload topic=%s bytes=%d",
            message.topic,
            len(message.payload),
        )
        return

    try:
        payload = json.loads(message.payload.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        LOG.warning("rejected non-JSON message topic=%s error=%s", message.topic, exc)
        return

    if not isinstance(payload, dict):
        LOG.warning("rejected non-object message topic=%s", message.topic)
        return

    device_id = str(payload.get("device_id", DEVICE_ID)).strip()
    if device_id != DEVICE_ID:
        LOG.warning("rejected unknown device_id=%r topic=%s", device_id, message.topic)
        return

    created_at = parse_timestamp(payload.get("ts"))
    inserted = 0
    state_changed = False
    rejected: list[str] = []

    try:
        with app.app_context():
            try:
                for metric, node_code in METRIC_TO_NODE.items():
                    if metric not in payload:
                        continue
                    try:
                        value = float(payload[metric])
                    except (TypeError, ValueError):
                        rejected.append(f"{metric}=not_numeric")
                        continue

                    low, high = TELEMETRY_RANGES[metric]
                    if not (low <= value <= high):
                        rejected.append(f"{metric}={value:g}_out_of_range")
                        continue

                    node = Node.query.filter_by(code=node_code).first()
                    if node is None:
                        LOG.error("node missing from database: %s (run seed.py)", node_code)
                        continue

                    db.session.add(
                        Reading(node_id=node.id, value=round(value, 2), created_at=created_at)
                    )
                    inserted += 1

                if "pump_status" in payload:
                    pump_status = str(payload["pump_status"]).strip().lower()
                    if pump_status in PUMP_STATES:
                        state = DeviceState.query.filter_by(device_id=DEVICE_ID).first()
                        if state is None:
                            state = DeviceState(device_id=DEVICE_ID)
                            db.session.add(state)
                        state.pump_status = pump_status
                        state.last_seen = datetime.now(timezone.utc)
                        state_changed = True
                    else:
                        rejected.append("pump_status=invalid")

                if inserted or state_changed:
                    db.session.commit()
                else:
                    db.session.rollback()
            except Exception:
                db.session.rollback()
                raise
    except Exception:  # keep the bridge alive; log a full traceback for Blue Team
        LOG.exception("database write failed topic=%s", message.topic)
        return

    LOG.info(
        "telemetry device=%s topic=%s inserted=%d state_changed=%s rejected=%s",
        device_id,
        message.topic,
        inserted,
        state_changed,
        ",".join(rejected) if rejected else "-",
    )


def setpoint_loop(client: mqtt.Client) -> None:
    """Publish the current setpoints when they change (retained message)."""
    last_values: tuple[float | None, ...] | None = None
    topic = f"kaltafarm/{DEVICE_ID}/setpoint"

    while not STOP.wait(MQTT_SETPOINT_INTERVAL):
        if not client.is_connected():
            continue
        try:
            with app.app_context():
                values = setpoint_payload()
            current = (values.get("ppm_target"), values.get("ph_target"))
            if current == last_values:
                continue
            body = {
                "device_id": DEVICE_ID,
                "ppm_target": current[0],
                "ph_target": current[1],
                "ts": datetime.now(timezone.utc).isoformat(),
            }
            encoded = json.dumps(body, sort_keys=True)
            result = client.publish(topic, encoded, qos=1, retain=True)
            if result.rc == mqtt.MQTT_ERR_SUCCESS:
                last_values = current
                LOG.info("published setpoint topic=%s payload=%s", topic, encoded)
            else:
                LOG.warning("setpoint publish failed rc=%s", result.rc)
        except Exception:
            LOG.exception("setpoint loop failed")


def build_client() -> mqtt.Client:
    client = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id=f"kalta-bridge-{os.getpid()}",
        clean_session=True,
    )
    if MQTT_USERNAME:
        client.username_pw_set(MQTT_USERNAME, MQTT_PASSWORD or None)
    if MQTT_TLS:
        client.tls_set(ca_certs=MQTT_CA_CERT or None)
        if MQTT_INSECURE:
            client.tls_insecure_set(True)
    client.on_connect = on_connect
    client.on_disconnect = on_disconnect
    client.on_message = on_message
    return client


def main() -> int:
    client = build_client()
    try:
        client.connect(MQTT_HOST, MQTT_PORT, keepalive=60)
    except OSError as exc:
        LOG.error("cannot connect to %s:%s: %s", MQTT_HOST, MQTT_PORT, exc)
        return 1

    client.loop_start()
    worker = threading.Thread(target=setpoint_loop, args=(client,), daemon=True)
    worker.start()

    def shutdown(signum, frame):
        LOG.info("signal %s received; stopping", signum)
        STOP.set()

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)

    try:
        while not STOP.wait(1):
            pass
    finally:
        STOP.set()
        client.loop_stop()
        client.disconnect()
        LOG.info("bridge stopped")
    return 0


if __name__ == "__main__":
    sys.exit(main())
