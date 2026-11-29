#!/usr/bin/env python3
"""ESP32-S3 / sensor simulator for the KALTA FARM MQTT replica.

Publishes one JSON telemetry message every few seconds to:

    kaltafarm/<device_id>/telemetry

and listens for operator setpoints on:

    kaltafarm/<device_id>/setpoint

The real device publishes TDS/PPM, pH, water temperature and level; this
simulator generates the same fields with dummy values.

Examples:
    # Baseline lab (anonymous MQTT on 1883)
    python mqtt_simulator.py --host 192.168.56.20

    # After hardening (TLS + credentials on 8883)
    MQTT_USERNAME=kalta-device-01 MQTT_PASSWORD='...' \
    python mqtt_simulator.py --host 192.168.56.20 --port 8883 \
        --tls --ca-cert /etc/mosquitto/certs/ca.crt
"""
from __future__ import annotations

import argparse
import json
import logging
import os
import random
import signal
import ssl
import sys
import time
from datetime import datetime, timezone

import paho.mqtt.client as mqtt

logging.basicConfig(
    level=os.environ.get("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
LOG = logging.getLogger("kalta-simulator")


class SensorState:
    def __init__(self) -> None:
        self.ppm = 700.0
        self.ph = 6.5
        self.suhu = 27.0
        self.level = 72.0
        self.ppm_target = 700.0
        self.ph_target = 6.5

    def step(self) -> dict:
        # Gentle random walk with a pull toward the operator setpoint.
        self.ppm += random.gauss(0, 8) + (self.ppm_target - self.ppm) * 0.03
        self.ph += random.gauss(0, 0.03) + (self.ph_target - self.ph) * 0.03
        self.suhu += random.gauss(0, 0.15)
        self.level += random.gauss(0, 0.2) + (72.0 - self.level) * 0.02

        self.ppm = max(300.0, min(1200.0, self.ppm))
        self.ph = max(5.5, min(8.0, self.ph))
        self.suhu = max(20.0, min(35.0, self.suhu))
        self.level = max(20.0, min(95.0, self.level))

        pump = "idle"
        if self.ppm < self.ppm_target - 40:
            pump = "dosing_ppm"
        elif self.ph < self.ph_target - 0.15:
            pump = "dosing_ph"

        return {
            "device_id": DEVICE_ID,
            "ppm": round(self.ppm, 2),
            "ph": round(self.ph, 2),
            "suhu": round(self.suhu, 2),
            "level": round(self.level, 1),
            "pump_status": pump,
            "ts": datetime.now(timezone.utc).isoformat(),
        }


DEVICE_ID = os.environ.get("DEVICE_ID", "kaltafarm-01")
STATE = SensorState()
STOP = False


def on_connect(client, userdata, flags, reason_code, properties=None):
    code = getattr(reason_code, "value", reason_code)
    if code == 0:
        topic = f"kaltafarm/{DEVICE_ID}/setpoint"
        client.subscribe(topic, qos=1)
        LOG.info("connected; subscribed to %s", topic)
    else:
        LOG.error("connection refused: %s", reason_code)


def on_message(client, userdata, message):
    if message.topic != f"kaltafarm/{DEVICE_ID}/setpoint":
        return
    try:
        payload = json.loads(message.payload.decode("utf-8"))
        if payload.get("ppm_target") is not None:
            STATE.ppm_target = float(payload["ppm_target"])
        if payload.get("ph_target") is not None:
            STATE.ph_target = float(payload["ph_target"])
        LOG.info(
            "setpoint received: ppm_target=%.2f ph_target=%.2f",
            STATE.ppm_target,
            STATE.ph_target,
        )
    except (UnicodeDecodeError, json.JSONDecodeError, TypeError, ValueError) as exc:
        LOG.warning("invalid setpoint payload: %s", exc)


def build_client(args) -> mqtt.Client:
    client = mqtt.Client(
        callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
        client_id=f"kalta-device-{DEVICE_ID}",
        clean_session=True,
    )
    if args.username:
        client.username_pw_set(args.username, args.password or None)
    if args.tls:
        client.tls_set(
            ca_certs=args.ca_cert or None,
            certfile=args.cert or None,
            keyfile=args.key or None,
            tls_version=ssl.PROTOCOL_TLS_CLIENT,
        )
        if args.insecure:
            client.tls_insecure_set(True)
    client.on_connect = on_connect
    client.on_message = on_message
    return client


def main() -> int:
    global DEVICE_ID

    parser = argparse.ArgumentParser(description="KALTA FARM MQTT sensor simulator")
    parser.add_argument("--host", default=os.environ.get("MQTT_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("MQTT_PORT", "1883")))
    parser.add_argument("--interval", type=float, default=float(os.environ.get("INTERVAL", "5")))
    parser.add_argument("--device-id", default=DEVICE_ID)
    parser.add_argument("--username", default=os.environ.get("MQTT_USERNAME", ""))
    parser.add_argument("--password", default=os.environ.get("MQTT_PASSWORD", ""))
    parser.add_argument("--tls", action="store_true", default=os.environ.get("MQTT_TLS", "0") == "1")
    parser.add_argument("--ca-cert", default=os.environ.get("MQTT_CA_CERT", ""))
    parser.add_argument("--cert", default=os.environ.get("MQTT_CLIENT_CERT", ""))
    parser.add_argument("--key", default=os.environ.get("MQTT_CLIENT_KEY", ""))
    parser.add_argument("--insecure", action="store_true", default=os.environ.get("MQTT_INSECURE", "0") == "1")
    parser.add_argument("--once", action="store_true", help="publish one message and exit")
    args = parser.parse_args()
    DEVICE_ID = args.device_id

    client = build_client(args)
    try:
        client.connect(args.host, args.port, keepalive=60)
    except OSError as exc:
        LOG.error("cannot connect to %s:%s: %s", args.host, args.port, exc)
        return 1

    client.loop_start()
    telemetry_topic = f"kaltafarm/{DEVICE_ID}/telemetry"

    if args.once:
        payload = json.dumps(STATE.step())
        client.publish(telemetry_topic, payload, qos=1).wait_for_publish(timeout=5)
        LOG.info("published once: %s", payload)
        time.sleep(0.5)
        client.loop_stop()
        client.disconnect()
        return 0

    def shutdown(signum, frame):
        global STOP
        LOG.info("signal %s received; stopping", signum)
        STOP = True

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)

    LOG.info("publishing to %s every %.1fs", telemetry_topic, args.interval)
    try:
        while not STOP:
            payload = json.dumps(STATE.step())
            result = client.publish(telemetry_topic, payload, qos=1)
            if result.rc == mqtt.MQTT_ERR_SUCCESS:
                LOG.info("telemetry %s", payload)
            else:
                LOG.warning("publish failed rc=%s", result.rc)
            time.sleep(args.interval)
    finally:
        client.loop_stop()
        client.disconnect()
        LOG.info("simulator stopped")
    return 0


if __name__ == "__main__":
    sys.exit(main())
