#!/usr/bin/env python3
"""Simulate the KALTA FARM sensors posting telemetry over HTTP (fallback).

Usage:
    python simulator.py
    TARGET_URL=https://192.168.56.20 python simulator.py
    SSL_VERIFY=0 python simulator.py        # self-signed lab cert only
    INTERVAL=2 python simulator.py

The device API key is read from DEVICE_API_KEY (same value as the server).
"""
from __future__ import annotations

import json
import os
import random
import ssl
import time
import urllib.error
import urllib.request

from dotenv import load_dotenv

load_dotenv()

TARGET_URL = os.environ.get("TARGET_URL", "http://127.0.0.1:8080").rstrip("/")
API_KEY = os.environ.get("DEVICE_API_KEY", "")
INTERVAL = float(os.environ.get("INTERVAL", "5"))

# node_code -> (metric, current value, noise, min, max)
STATE = {
    "node-ppm": ["ppm", 650.0, 18.0, 350.0, 950.0],
    "node-suhu": ["suhu", 27.5, 0.35, 24.0, 32.0],
    "node-ph": ["ph", 7.2, 0.06, 6.4, 8.6],
    "node-level": ["level", 72.0, 0.4, 30.0, 90.0],
}

SSL_CONTEXT = None
if TARGET_URL.startswith("https://") and os.environ.get("SSL_VERIFY", "1") == "0":
    SSL_CONTEXT = ssl._create_unverified_context()
    print("[!] TLS verification disabled (lab self-signed certificate only).")


def next_value(node_code: str) -> float:
    _, value, noise, low, high = STATE[node_code]
    value += random.gauss(0, noise)
    value += ((low + high) / 2 - value) * 0.05
    value = max(low, min(high, value))
    STATE[node_code][1] = value
    return round(value, 2)


def post(node_code: str, value: float) -> None:
    body = json.dumps({"node_code": node_code, "value": value}).encode("utf-8")
    request = urllib.request.Request(
        f"{TARGET_URL}/api/v1/telemetry",
        data=body,
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-API-Key": API_KEY,
            "User-Agent": "esp32-simulator/1.0",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=5, context=SSL_CONTEXT) as response:
            payload = json.loads(response.read().decode("utf-8"))
            print(f"[{response.status}] {payload.get('node')} = {payload.get('value')} {payload.get('unit')}")
    except urllib.error.HTTPError as exc:
        print(f"[HTTP {exc.code}] {exc.read().decode('utf-8', errors='replace')[:200]}")
    except Exception as exc:  # noqa: BLE001 - lab script
        print(f"[ERROR] {exc}")


def main() -> None:
    if not API_KEY:
        raise SystemExit("DEVICE_API_KEY is empty. Set it in .env or the environment.")

    print(f"[*] Target : {TARGET_URL}")
    print(f"[*] Interval: {INTERVAL}s")
    print("[*] Ctrl+C to stop.")
    try:
        while True:
            node_code = random.choice(list(STATE))
            post(node_code, next_value(node_code))
            time.sleep(INTERVAL)
    except KeyboardInterrupt:
        print("\n[*] Stopped.")


if __name__ == "__main__":
    main()
