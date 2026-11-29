#!/usr/bin/env python3
"""Create tables and seed dummy data for the KALTA FARM dashboard replica.

Usage:
    python seed.py
    python seed.py --reset     # drop all tables first (lab only!)

Reads ADMIN_USER / ADMIN_PASSWORD / PETANI_USER / PETANI_PASSWORD from .env.
ADMIN_PASSWORD and PETANI_PASSWORD are required; no weak defaults are baked in.
"""
from __future__ import annotations

import argparse
import os
import random
from datetime import datetime, timedelta, timezone

from app import NORMAL_RANGES, Node, Reading, Setpoint, User, app, db
from werkzeug.security import generate_password_hash

NODES = [
    {
        "code": "node-ppm",
        "name": "Sensor PPM / TDS",
        "metric": "ppm",
        "unit": "ppm",
        "location": "Greenhouse Kalta Farm",
    },
    {
        "code": "node-suhu",
        "name": "Sensor Suhu Air",
        "metric": "suhu",
        "unit": "°C",
        "location": "Greenhouse Kalta Farm",
    },
    {
        "code": "node-ph",
        "name": "Sensor pH Air",
        "metric": "ph",
        "unit": "pH",
        "location": "Greenhouse Kalta Farm",
    },
    {
        "code": "node-level",
        "name": "Sensor Level Nutrisi",
        "metric": "level",
        "unit": "%",
        "location": "Tandon AB Mix",
    },
]


def clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def seed_readings(node: Node, hours: int = 24, step_minutes: int = 15) -> int:
    low, high = NORMAL_RANGES[node.metric]
    mid = (low + high) / 2
    spread = (high - low) / 2
    value = mid + random.uniform(-spread * 0.25, spread * 0.25)
    now = datetime.now(timezone.utc)
    total = int(hours * 60 / step_minutes)
    count = 0

    for i in range(total):
        # Random walk with a gentle pull back to the middle of the normal range.
        value += random.gauss(0, spread * 0.06)
        value += (mid - value) * 0.04
        value = clamp(value, low, high)
        created = now - timedelta(minutes=step_minutes * (total - i))
        db.session.add(Reading(node_id=node.id, value=round(value, 2), created_at=created))
        count += 1

    return count


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--reset", action="store_true", help="drop all tables before seeding")
    args = parser.parse_args()

    admin_user = os.environ.get("ADMIN_USER", "admin")
    admin_password = os.environ.get("ADMIN_PASSWORD", "").strip()
    petani_user = os.environ.get("PETANI_USER", "petani")
    petani_password = os.environ.get("PETANI_PASSWORD", "").strip()
    if not admin_password or not petani_password:
        raise SystemExit(
            "ERROR: set ADMIN_PASSWORD and PETANI_PASSWORD in the environment "
            "(for example: set -a; . .env; set +a; python seed.py)."
        )

    with app.app_context():
        if args.reset:
            print("[!] Dropping all tables (lab reset).")
            db.drop_all()

        db.create_all()

        user = User.query.filter_by(username=admin_user).first()
        if not user:
            user = User(
                username=admin_user,
                password_hash=generate_password_hash(admin_password),
                role="owner",
            )
            db.session.add(user)
            print(f"[+] Created owner user: {admin_user}")

        petani = User.query.filter_by(username=petani_user).first()
        if not petani:
            petani = User(
                username=petani_user,
                password_hash=generate_password_hash(petani_password),
                role="petani",
            )
            db.session.add(petani)
            print(f"[+] Created petani user: {petani_user}")

        created_nodes = []
        for spec in NODES:
            node = Node.query.filter_by(code=spec["code"]).first()
            if not node:
                node = Node(**spec)
                db.session.add(node)
                db.session.flush()
                created_nodes.append(node)
                print(f"[+] Created node: {node.code} ({node.metric})")

        if Reading.query.count() == 0:
            total = 0
            for spec in NODES:
                node = Node.query.filter_by(code=spec["code"]).first()
                total += seed_readings(node)
            print(f"[+] Seeded {total} dummy readings (24 hours, 15-minute interval).")
        else:
            print("[=] Readings already exist; skipping seed. Use --reset to start over.")

        defaults = {"ppm_target": 700.0, "ph_target": 6.5}
        for name, value in defaults.items():
            if not Setpoint.query.filter_by(name=name).first():
                db.session.add(Setpoint(name=name, value=value, updated_by="seed"))
                print(f"[+] Created setpoint: {name}={value}")

        db.session.commit()

        print()
        print("Summary")
        print(f"  users     : {User.query.count()}")
        print(f"  nodes     : {Node.query.count()}")
        print(f"  readings  : {Reading.query.count()}")
        print(f"  setpoints : {Setpoint.query.count()}")
        print()
        if admin_password == "admin123":
            print("[!] WARNING: default owner password 'admin123' is active.")
            print("    Change ADMIN_PASSWORD in .env, then run: python seed.py --reset")
        if petani_password == "petani123":
            print("[!] WARNING: default petani password 'petani123' is active.")
        if not os.environ.get("DEVICE_API_KEY"):
            print("[!] WARNING: DEVICE_API_KEY is empty; HTTP telemetry POST will reject all requests.")
        print("[i] MQTT bridge does not use DEVICE_API_KEY; secure it with broker auth/ACL.")


if __name__ == "__main__":
    main()
