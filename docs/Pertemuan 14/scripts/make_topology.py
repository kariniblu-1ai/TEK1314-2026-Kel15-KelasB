#!/usr/bin/env python3
"""
Generate docs/design/topology.png — lab topology for the SOC IoT PBL.

Usage:
    python3 scripts/make_topology.py

Requires: Pillow (pip install pillow)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "design" / "topology.png"

W, H = 1800, 1050
BG = "#F4F7FB"
DARK = "#1B263B"
MUTED = "#5C677D"
LINE = "#94A3B8"

RED = "#C1121F"
RED_BG = "#FFF1F2"
BLUE = "#1D4E89"
BLUE_BG = "#EEF5FF"
GREEN = "#2D6A4F"
GREEN_BG = "#ECFDF3"
GRAY = "#495057"
GRAY_BG = "#F1F3F5"
AMBER = "#B45309"
AMBER_BG = "#FFF7ED"
WHITE = "#FFFFFF"

FONT_REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
FONT_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def font(size, bold=False):
    return ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size)


img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)


def text(x, y, s, f, fill=DARK, anchor="la"):
    d.text((x, y), s, font=f, fill=fill, anchor=anchor)


def fit(s, max_width, size, bold=False, min_size=12):
    f = font(size, bold)
    while d.textlength(s, font=f) > max_width and size > min_size:
        size -= 1
        f = font(size, bold)
    return f


def box(xy, fill, outline, width=3, radius=16):
    d.rounded_rectangle(xy, radius=radius, fill=fill, outline=outline, width=width)


def pill(xy, fill, label, f, fg=WHITE):
    d.rounded_rectangle(xy, radius=(xy[3] - xy[1]) // 2, fill=fill)
    cx = (xy[0] + xy[2]) / 2
    cy = (xy[1] + xy[3]) / 2
    text(cx, cy, label, f, fg, anchor="mm")


def dashed(p1, p2, fill, width=4, dash=14, gap=10):
    x1, y1 = p1
    x2, y2 = p2
    dx, dy = x2 - x1, y2 - y1
    length = (dx * dx + dy * dy) ** 0.5
    if length == 0:
        return
    ux, uy = dx / length, dy / length
    step = 0
    while step < length:
        end = min(step + dash, length)
        d.line([(x1 + ux * step, y1 + uy * step),
                (x1 + ux * end, y1 + uy * end)], fill=fill, width=width)
        step += dash + gap


def arrow_right(x, y, color, size=16):
    d.polygon([(x, y), (x - size, y - size * 0.55), (x - size, y + size * 0.55)], fill=color)


# ---------------------------------------------------------------- header
text(80, 38, "SIMULATED SOC ENGAGEMENT — LAB TOPOLOGY",
     font(38, True), DARK)
text(80, 92, "Replika backend KALTA FARM  ·  ESP32-S3 + MQTT  ·  host-only 192.168.56.0/24  ·  data dummy",
     font(18), MUTED)

# ---------------------------------------------------------------- gateway
box((710, 130, 1090, 202), GRAY_BG, GRAY, 3, 14)
text(900, 146, "GATEWAY / HYPERVISOR", font(18, True), GRAY, anchor="ma")
text(900, 172, "192.168.56.1  ·  NAT hanya untuk update",
     fit("192.168.56.1  ·  NAT hanya untuk update", 350, 15), MUTED, anchor="ma")
d.line([(900, 202), (900, 228)], fill=LINE, width=3)

# ---------------------------------------------------------------- network bar
box((80, 228, 1720, 288), "#E2E8F0", LINE, 3, 18)
text(900, 258, "HOST-ONLY LAB NETWORK — 192.168.56.0/24", font(24, True), DARK, anchor="mm")

for cx in (260, 900, 1540):
    d.line([(cx, 288), (cx, 318)], fill=LINE, width=3)

# ---------------------------------------------------------------- attacker
ax0, ay0, ax1, ay1 = 80, 318, 440, 840
box((ax0, ay0, ax1, ay1), RED_BG, RED, 4)
text(ax0 + 28, ay0 + 26, "ATTACKER NODE", font(26, True), RED)
text(ax0 + 28, ay0 + 64, "Kali Linux 2024.x", font(18), MUTED)
pill((ax0 + 28, ay0 + 96, ax0 + 330, ay0 + 140), RED, "192.168.56.10", font(22, True))
d.line([(ax0 + 28, ay0 + 162), (ax1 - 28, ay0 + 162)], fill="#F3C1C6", width=2)
text(ax0 + 28, ay0 + 182, "TOOLS", font(18, True), RED)

tools = [
    "Nmap · Wireshark",
    "Hydra · NSE scripts",
    "mosquitto_pub / sub",
    "Ettercap / Bettercap",
    "Burp Suite / OWASP ZAP",
]
for i, t in enumerate(tools):
    y = ay0 + 218 + i * 38
    d.ellipse((ax0 + 30, y + 8, ax0 + 38, y + 16), fill=RED)
    text(ax0 + 50, y, t, fit(t, 290, 18), DARK)

box((ax0 + 28, 742, ax1 - 28, 812), WHITE, "#F3C1C6", 2, 12)
text((ax0 + ax1) / 2, 764, "Tidak ada service inbound", font(16, True), RED, anchor="mm")
text((ax0 + ax1) / 2, 790, "Hanya client / attacker", font(14), MUTED, anchor="mm")

# ---------------------------------------------------------------- target
tx0, ty0, tx1, ty1 = 560, 318, 1240, 872
box((tx0, ty0, tx1, ty1), BLUE_BG, BLUE, 4)
text(tx0 + 30, ty0 + 26, "TARGET NODE — REPLIKA BACKEND IoT", font(25, True), BLUE)
text(tx0 + 30, ty0 + 64,
     "Ubuntu 22.04 LTS  ·  ESP32-S3: PPM/TDS · pH · suhu · level",
     fit("Ubuntu 22.04 LTS  ·  ESP32-S3: PPM/TDS · pH · suhu · level", 620, 17),
     MUTED)

pill((tx0 + 30, ty0 + 96, tx0 + 330, ty0 + 140), BLUE, "192.168.56.20", font(22, True))
pill((tx0 + 350, ty0 + 100, tx0 + 560, ty0 + 136), AMBER, "DATA DUMMY", font(15, True))

services = [
    ("Mosquitto MQTT", ":1883 baseline · :8883 TLS", tx0 + 30, ty0 + 172),
    ("MQTT bridge", "telemetry → DB · setpoint → device", tx0 + 350, ty0 + 172),
    ("Nginx + Flask dashboard", ":443 (dashboard/API)", tx0 + 30, ty0 + 292),
    ("PostgreSQL", ":5432  (localhost)", tx0 + 350, ty0 + 292),
]
for name, port, x, y in services:
    box((x, y, x + 290, y + 96), WHITE, "#B6CDE8", 2, 12)
    text(x + 18, y + 18, name, fit(name, 254, 18, True), DARK)
    text(x + 18, y + 50, port, fit(port, 254, 16), MUTED)

text(tx0 + 30, ty0 + 418, "Device: satu kaltafarm-01 · PPM/TDS · suhu · pH · level · status pompa  ·  MQTT/JSON",
     fit("Device: satu kaltafarm-01 · PPM/TDS · suhu · pH · level · status pompa  ·  MQTT/JSON", 620, 16), MUTED)
text(tx0 + 30, ty0 + 450, "Hardening: UFW · key-only SSH · fail2ban · MQTT ACL · validasi input · least-privilege DB · TLS",
     fit("Hardening: UFW · key-only SSH · fail2ban · MQTT ACL · validasi input · least-privilege DB · TLS", 620, 16), MUTED)

# ---------------------------------------------------------------- monitoring
mx0, my0, mx1, my1 = 1360, 318, 1720, 840
box((mx0, my0, mx1, my1), GREEN_BG, GREEN, 4)
text(mx0 + 28, my0 + 26, "MONITORING NODE", font(26, True), GREEN)
text(mx0 + 28, my0 + 64, "Security Onion 2.4.x", font(18), MUTED)
pill((mx0 + 28, my0 + 96, mx0 + 330, my0 + 140), GREEN, "192.168.56.30", font(22, True))
d.line([(mx0 + 28, my0 + 162), (mx1 - 28, my0 + 162)], fill="#BFE3CD", width=2)
text(mx0 + 28, my0 + 182, "STACK", font(18, True), GREEN)

stack = [
    "Zeek (NSM)",
    "Suricata (IDS)",
    "Elastic + Hunt",
    "PCAP retention",
]
for i, t in enumerate(stack):
    y = my0 + 218 + i * 38
    d.ellipse((mx0 + 30, y + 8, mx0 + 38, y + 16), fill=GREEN)
    text(mx0 + 50, y, t, fit(t, 290, 18), DARK)

box((mx0 + 28, 742, mx1 - 28, 812), WHITE, "#BFE3CD", 2, 12)
text((mx0 + mx1) / 2, 764, "Promiscuous / SPAN", font(16, True), GREEN, anchor="mm")
text((mx0 + mx1) / 2, 790, "Analyst UI via HTTPS :443", font(14), MUTED, anchor="mm")

# ---------------------------------------------------------------- arrows
# attack path
d.line([(ax1, 560), (tx0 - 18, 560)], fill=RED, width=6)
arrow_right(tx0 - 4, 560, RED, 20)

# monitoring path (dashed)
dashed((tx1, 560), (mx0 - 18, 560), GREEN, width=5)
arrow_right(mx0 - 4, 560, GREEN, 18)
text((tx1 + mx0) / 2, 520, "mirror / log", font(15, True), GREEN, anchor="mm")

# ---------------------------------------------------------------- legend
legend_y = 916
d.line([(80, legend_y), (140, legend_y)], fill=RED, width=6)
text(152, legend_y - 12, "Jalur serangan (RT-01 s.d. RT-05)", font(17), DARK)

dashed((500, legend_y), (560, legend_y), GREEN, width=5)
text(572, legend_y - 12, "Traffic mirror / log ke Security Onion", font(17), DARK)

d.line([(930, legend_y), (990, legend_y)], fill=LINE, width=4)
text(1002, legend_y - 12, "Gateway / update (NAT, sementara)", font(17), DARK)

text(80, 982, "Tidak ada route ke jaringan produksi / Mitra  ·  seluruh data adalah dummy",
     font(19, True), RED)

text(1720, 982, "docs/design/topology.png", font(14), MUTED, anchor="ra")

OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT, "PNG", optimize=True)
print(f"written: {OUT} ({OUT.stat().st_size / 1024:.1f} KB)")
