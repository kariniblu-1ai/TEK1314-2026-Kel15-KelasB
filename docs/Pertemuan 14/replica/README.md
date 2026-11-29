# Replika Backend IoT — KALTA FARM

Starter replika untuk PBL Keamanan Siber Kelompok 5: **ESP32-S3 (sensor PPM/TDS, pH, suhu, level) → MQTT → backend/bridge → database → dashboard monitoring**.

Tujuan folder ini **bukan** membuat produk IoT produksi, tetapi menyediakan Target Node yang cukup realistis untuk:

- baseline traffic & nmap,
- hardening (SSH, UFW, patch, secrets, MQTT ACL, validasi input, least-privilege DB, TLS),
- serangan Fase 2 (recon, brute-force, MQTT topic hijack/spoofing, Web/API, ARP spoofing, DoS),
- demo Security Onion.

> **Data 100% dummy.** Jangan hubungkan ke sistem Mitra atau perangkat fisik.

---

## 1. Arsitektur

```
ESP32-S3 / simulator              Target Node 192.168.56.20
┌──────────────────────┐          ┌──────────────────────────────────────────┐
│ sensor PPM/TDS       │  MQTT    │ Mosquitto :1883 (baseline)              │
│ sensor pH            │ ───────► │           :8883 (TLS, setelah hardening)│
│ sensor suhu DS18B20  │  JSON    │        │                                 │
│ level + relay/pompa  │          │        ▼                                 │
└──────────────────────┘          │ mqtt_bridge.py (subscribe telemetry)     │
                                  │        │                                 │
                                  │        ▼                                 │
                                  │ PostgreSQL 127.0.0.1:5432               │
                                  │        │                                 │
                                  │        ▼                                 │
                                  │ Nginx :443 → Flask/Gunicorn :8080        │
                                  │           └── dashboard + /api/v1/*     │
                                  └──────────────────────────────────────────┘
```

| Komponen | Teknologi replika |
|---|---|
| OS | Ubuntu Server 22.04 LTS |
| Broker MQTT | Eclipse Mosquitto 2.x |
| Backend/bridge | Python 3.10 + `paho-mqtt` |
| Web server / reverse proxy | Nginx |
| Aplikasi dashboard | Python 3.10 + Flask 3 + Gunicorn |
| Database | PostgreSQL 14/15 (produksi lab) atau SQLite (quick start) |
| Dashboard | HTML/CSS + server-rendered SVG sparkline (tanpa CDN) |
| Protokol sensor | **MQTT/JSON** (utama) + HTTP REST/JSON (fallback) |
| Autentikasi dashboard | Session cookie + password hash (Werkzeug scrypt) |
| Otorisasi | Role `owner` (ubah setpoint) / `petani` (read-only) |
| Autentikasi device | MQTT username/password + ACL (setelah hardening); API key untuk fallback HTTP |
| Data | Dummy: 24 jam terakhir, interval 15 menit |

### Pemetaan ke proyek asli

| Proyek asli (laporan KALTA FARM) | Replika lab | Catatan |
|---|---|---|
| ESP32-S3 + sensor TDS/pH/suhu/level | `mqtt_simulator.py` | Simulator, bukan hardware |
| MQTT → backend/bridge | Mosquitto → `mqtt_bridge.py` | **Protokol sama** |
| Firebase (Auth + penyimpanan) | PostgreSQL + session auth | **Limitasi** — Firebase managed tidak direplikasi penuh |
| Aplikasi mobile owner/petani | Web dashboard Flask | Fungsi login, monitoring, setpoint, role sama |
| Integrasi MQTT/Firebase/mobile asli belum selesai | Replika ini | Dipakai untuk latihan SOC, bukan klaim sistem asli |

**Limitasi yang harus disebut di slide:** Firebase diganti PostgreSQL, mobile app diganti web dashboard, dan sensor disimulasikan. Yang dipertahankan: OS Linux, MQTT, broker, backend/bridge, database, dashboard login, role owner/petani, dan data dummy.

### Status pengujian

| Yang diuji | Status | Catatan |
|---|---|---|
| Flask + SQLite (login, role, setpoint, API) | ✅ | Test client; 4 metrik + status pompa |
| Mosquitto baseline → bridge → SQLite | ✅ | Broker 2.0.18; 4 reading + `device_state` |
| Setpoint owner → bridge → MQTT → simulator | ✅ | Retained setpoint diterima simulator |
| Auth/ACL (anon ditolak, topic lain ditolak) | ✅ | Diuji dengan config `kalta-auth.conf` |
| TLS listener + CA lab | ✅ | Config `kalta-hardened.conf`, port uji 8885 (hindari konflik) |
| PostgreSQL + Nginx + systemd di VM target | ❌ | Belum dieksekusi; lihat `docs/lab-setup/README.md` |
| Firewall/SSH/fail2ban hardening | ❌ | Belum ada bukti before/after |

---

## 2. Quick start (SQLite, 5 menit)

Cocok untuk mencoba aplikasi sebelum membangun PostgreSQL/Mosquitto.

```bash
cd replica
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt

cp .env.example .env
# Edit .env: ganti SECRET_KEY, DEVICE_API_KEY, ADMIN_PASSWORD, PETANI_PASSWORD

python seed.py
flask --app app run --host 127.0.0.1 --port 8080
```

Buka `http://127.0.0.1:8080` → login dengan `ADMIN_USER`/`ADMIN_PASSWORD` dari `.env` (default `admin` / `admin123`, owner) atau `PETANI_USER`/`PETANI_PASSWORD` (default `petani` / `petani123`, read-only). Jika Anda mengganti password di langkah sebelumnya, pakai password baru.

### 2.1 Jalankan Mosquitto baseline dan bridge

Di terminal lain:

```bash
# Terminal 2 — broker (kalau Mosquitto sudah terpasang)
sudo cp mosquitto/kalta-baseline.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
mosquitto_sub -h 127.0.0.1 -t 'kaltafarm/#' -v

# Terminal 3 — bridge MQTT -> SQLite
set -a; . .env; set +a
python mqtt_bridge.py

# Terminal 4 — simulator ESP32-S3
set -a; . .env; set +a
python mqtt_simulator.py --host 127.0.0.1 --interval 5
```

Dashboard akan menampilkan empat metrik dan status pompa. Setpoint yang diubah owner akan dipublikasikan bridge ke `kaltafarm/kaltafarm-01/setpoint`.

> Baseline `kalta-baseline.conf` sengaja **anonim dan plaintext**. Ini kondisi "before" untuk hardening; jangan dipakai di luar lab.

---

## 3. Full replica (PostgreSQL)

Panduan 3 VM lengkap ada di [`docs/lab-setup/README.md`](../docs/lab-setup/README.md). Ringkasan untuk satu Target:

### 3.1 Install & deploy

```bash
sudo apt update
sudo apt install -y postgresql postgresql-contrib python3-venv nginx mosquitto mosquitto-clients
sudo systemctl enable --now postgresql mosquitto

sudo useradd --system --home /opt/iot-dashboard --shell /usr/sbin/nologin iotapp 2>/dev/null || true
sudo mkdir -p /opt/iot-dashboard
cd /path/ke/soc-iot-pbl/replica
sudo cp -r app.py seed.py mqtt_bridge.py mqtt_simulator.py simulator.py \
  templates static requirements.txt deploy mosquitto README.md /opt/iot-dashboard/
sudo python3 -m venv /opt/iot-dashboard/venv
sudo /opt/iot-dashboard/venv/bin/pip install --upgrade pip
sudo /opt/iot-dashboard/venv/bin/pip install -r /opt/iot-dashboard/requirements.txt
sudo mkdir -p /opt/iot-dashboard/instance
sudo chown -R iotapp:iotapp /opt/iot-dashboard
```

### 3.2 Buat database owner

```bash
sudo -u postgres psql <<'SQL'
CREATE ROLE iot_owner LOGIN PASSWORD 'GANTI-PASSWORD-OWNER';
CREATE DATABASE iotdb OWNER iot_owner;
SQL
```

### 3.3 Konfigurasi environment runtime

Baseline sengaja memakai `iot_owner`; kontrol **C4** nanti mempersempit runtime ke `iot_app`.

```bash
cd /opt/iot-dashboard
sudo cp deploy/iot-dashboard.env.example /etc/iot-dashboard.env
sudo chmod 640 /etc/iot-dashboard.env
sudo chown root:iotapp /etc/iot-dashboard.env
sudo nano /etc/iot-dashboard.env
```

Isi minimal:

```dotenv
SECRET_KEY=<openssl rand -hex 32>
DATABASE_URL=postgresql+psycopg2://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1:5432/iotdb
ADMIN_USER=admin
ADMIN_PASSWORD=<password owner lab>
PETANI_USER=petani
PETANI_PASSWORD=<password petani lab>
DEVICE_ID=kaltafarm-01
DEVICE_API_KEY=<openssl rand -hex 24>
MQTT_HOST=127.0.0.1
MQTT_PORT=1883
MQTT_TOPIC=kaltafarm/+/telemetry
MQTT_USERNAME=
MQTT_PASSWORD=
MQTT_TLS=0
COOKIE_SECURE=0
```

Generate secret:

```bash
openssl rand -hex 32   # SECRET_KEY
openssl rand -hex 24   # DEVICE_API_KEY
```

### 3.4 Seed dengan owner

```bash
# /etc/iot-dashboard.env hanya bisa dibaca root:iotapp.
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/python seed.py'
sudo chown -R iotapp:iotapp /opt/iot-dashboard
```

Cek:

```bash
psql "postgresql://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1/iotdb" -c '\dt'
psql "postgresql://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1/iotdb" -c 'SELECT * FROM setpoints;'
```

### 3.5 Siapkan role runtime least-privilege (dipakai saat C4)

```bash
sudo -u postgres psql -d iotdb <<'SQL'
CREATE ROLE iot_app LOGIN PASSWORD 'GANTI-PASSWORD-APP';
GRANT CONNECT ON DATABASE iotdb TO iot_app;
GRANT USAGE ON SCHEMA public TO iot_app;
GRANT SELECT, INSERT ON readings TO iot_app;
GRANT SELECT ON nodes, users, setpoints TO iot_app;
GRANT UPDATE ON setpoints TO iot_app;
GRANT SELECT, INSERT, UPDATE ON device_state TO iot_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO iot_app;
SQL
```

Uji role (belum dipakai aplikasi):

```bash
psql "postgresql://iot_app:GANTI-PASSWORD-APP@127.0.0.1/iotdb" -c "SELECT count(*) FROM readings;"
psql "postgresql://iot_app:GANTI-PASSWORD-APP@127.0.0.1/iotdb" -c "DROP TABLE readings;"   # harus gagal
```

Saat C4, ganti `DATABASE_URL` di `/etc/iot-dashboard.env` ke `iot_app`, lalu restart:

```bash
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_app:GANTI-PASSWORD-APP@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge
```

---

## 4. Jalankan sebagai service (Gunicorn + bridge + systemd)

```bash
sudo cp /opt/iot-dashboard/deploy/iot-dashboard.service /etc/systemd/system/
sudo cp /opt/iot-dashboard/deploy/kalta-mqtt-bridge.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now iot-dashboard kalta-mqtt-bridge
sudo systemctl status iot-dashboard kalta-mqtt-bridge --no-pager
curl -s http://127.0.0.1:8080/health
```

> Service memakai `/etc/iot-dashboard.env`, bukan `.env`. Untuk SQLite, set `DATABASE_URL=sqlite:///iot.db` dan pastikan `/opt/iot-dashboard/instance` bisa ditulis user `iotapp`.

> Nginx tidak dijalankan otomatis di sini. Untuk baseline HTTP dan TLS, gunakan `deploy/nginx-iot.conf` serta langkah di [`docs/lab-setup/README.md`](../docs/lab-setup/README.md) §4.6 dan §8.12. Set `COOKIE_SECURE=1` hanya setelah HTTPS aktif.

---

## 5. Mosquitto: baseline vs hardened

### 5.1 Baseline (before)

```bash
sudo cp mosquitto/kalta-baseline.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo ss -tulpn | grep 1883
mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v
```

Siapa pun di lab dapat subscribe dan publish. Ini **sengaja** untuk baseline evidence.

### 5.2 Hardened (after): auth/ACL lalu TLS

```bash
# 1. Buat user MQTT (password akan diminta)
sudo mosquitto_passwd -c /etc/mosquitto/passwd kalta-bridge
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-device-01
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-dashboard

# 2. ACL
sudo cp mosquitto/aclfile.example /etc/mosquitto/aclfile
sudo chown mosquitto:mosquitto /etc/mosquitto/passwd /etc/mosquitto/aclfile
sudo chmod 640 /etc/mosquitto/passwd /etc/mosquitto/aclfile

# 3. C2 dulu: auth/ACL, masih plaintext (untuk bukti before TLS)
sudo cp mosquitto/kalta-auth.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v   # harus ditolak

# 4. Sertifikat lab (contoh; lihat docs/lab-setup/README.md untuk CA)
sudo mkdir -p /etc/mosquitto/certs
# salin ca.crt, server.crt, server.key ke folder ini

# 5. C6: aktifkan konfigurasi TLS hardened
sudo cp mosquitto/kalta-hardened.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo systemctl restart kalta-mqtt-bridge
sudo ss -tulpn | grep -E '1883|8883'
```

Beri kredensial bridge agar bisa subscribe setelah `allow_anonymous false`:

```bash
sudo sed -i 's/^MQTT_USERNAME=.*/MQTT_USERNAME=kalta-bridge/' /etc/iot-dashboard.env
sudo sed -i 's/^MQTT_PASSWORD=.*/MQTT_PASSWORD=GANTI-PASSWORD-BRIDGE/' /etc/iot-dashboard.env
sudo systemctl restart kalta-mqtt-bridge
```

Uji dari Kali:

```bash
# Tanpa kredensial harus ditolak
mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt -t 'kaltafarm/#' -v

# Dengan kredensial read-only
mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-dashboard -P '...' -t 'kaltafarm/#' -v
```

> `kalta-hardened.conf` membatasi listener plaintext 1883 ke `127.0.0.1`; device remote wajib 8883/TLS. Bridge lokal boleh tetap 1883 atau diubah ke 8883.

---

## 6. Simulator ESP32-S3

Jalankan dari **Kali** (meniru device eksternal) atau dari folder `replica` di Target:

```bash
cd /path/ke/replica

# Baseline (anonim, 1883)
python3 mqtt_simulator.py --host 192.168.56.20 --interval 5

# Setelah hardening (TLS, 8883); salin ca.crt dari target lebih dulu
MQTT_USERNAME=kalta-device-01 MQTT_PASSWORD='...' \
python3 mqtt_simulator.py --host 192.168.56.20 --port 8883 \
  --tls --ca-cert ./ca.crt --interval 5
```

| Metrik | Unit | Rentang normal | Rentang valid |
|---|---|---|---|
| PPM/TDS | ppm | 350–950 | 0–2000 |
| Suhu air | °C | 24–32 | -10–60 |
| pH air | pH | 6.4–8.6 | 0–14 |

Payload:

```json
{
  "device_id": "kaltafarm-01",
  "ppm": 704.2,
  "ph": 6.52,
  "suhu": 27.1,
  "level": "normal",
  "pump_status": "idle",
  "ts": "2026-10-25T09:00:00+00:00"
}
```

---

## 7. Endpoint

| Method | Path | Auth | Fungsi |
|---|---|---|---|
| GET | `/` | — | Redirect ke login/dashboard |
| GET/POST | `/login` | CSRF | Login dashboard |
| POST | `/logout` | Session + CSRF | Logout |
| GET | `/dashboard` | Session | Dashboard 4 metrik + status pompa + setpoint |
| POST | `/setpoints` | Session owner + CSRF | Ubah setpoint dari form |
| GET | `/health` | — | Health check |
| GET | `/api/v1/nodes` | Session | Daftar node |
| GET | `/api/v1/readings?node=node-ppm&limit=50` | Session | Data historis |
| GET | `/api/v1/setpoints` | Session | Setpoint + audit singkat |
| POST | `/api/v1/setpoints` | Session owner | Ubah setpoint via JSON |
| POST | `/api/v1/telemetry` | `X-API-Key` | Fallback HTTP telemetry |

Contoh setpoint API:

```bash
curl -k -b cookies.txt -X POST https://192.168.56.20/api/v1/setpoints \
  -H 'Content-Type: application/json' \
  -d '{"ppm_target":720,"ph_target":6.6}'
```

Fallback HTTP telemetry:

```bash
curl -k -X POST https://192.168.56.20/api/v1/telemetry \
  -H "Content-Type: application/json" \
  -H "X-API-Key: $DEVICE_API_KEY" \
  -d '{"node_code":"node-ppm","value":712.4}'
```

---

## 8. Kelemahan yang sengaja ada (untuk latihan)

| Kelemahan | Kontrol yang memperbaiki | Skenario uji |
|---|---|---|
| MQTT anonim + plaintext 1883 | B1/B4/C2/C6 | RT-03 (subscribe/publish palsu) |
| Password default `admin123` / `petani123` | B4/C1 | RT-02 |
| HTTP sebelum TLS dikonfigurasi | C6 | RT-04 |
| Satu API key global untuk fallback HTTP | C1/C2 | RT-03 |
| Rate limit hanya di Nginx, belum tentu aktif | C3 | RT-02/RT-05 |
| SSH password auth & root login (default Ubuntu) | A1/A2/A4 | RT-02 |
| UFW belum aktif | B1 | RT-01 |
| User DB owner dipakai app (jika quick start) | C4 | RT-03 |

> Jangan menganggap aplikasi ini aman. Setelah checklist hardening selesai, ulangi skenario yang sama (Purple Team Loop tahap 5).

---

## 9. Struktur file

```
replica/
├── app.py                      # Flask: auth, dashboard, setpoint, API
├── seed.py                     # tabel + user owner/petani + 4 metrik + data dummy
├── mqtt_bridge.py              # MQTT -> DB, dan setpoint DB -> MQTT
├── mqtt_simulator.py           # simulator ESP32-S3 (MQTT)
├── simulator.py                # simulator lama (HTTP fallback)
├── requirements.txt
├── .env.example
├── templates/
├── static/style.css
├── mosquitto/
│   ├── kalta-baseline.conf
│   ├── kalta-auth.conf
│   ├── kalta-hardened.conf
│   └── aclfile.example
└── deploy/
    ├── nginx-iot.conf
    ├── iot-dashboard.service
    ├── kalta-mqtt-bridge.service
    └── iot-dashboard.env.example
```

---

## 10. Troubleshooting

| Gejala | Penyebab umum | Solusi |
|---|---|---|
| `unable to open database file` | folder `instance/` tidak writable | `sudo mkdir -p instance && sudo chown iotapp:iotapp instance` |
| `ModuleNotFoundError: psycopg2` / `paho` | dependency belum di-install | `pip install -r requirements.txt` |
| Nginx 502 | Gunicorn mati / port salah | `systemctl status iot-dashboard`, `ss -tulpn \| grep 8080` |
| Bridge tidak menulis data | Mosquitto mati / topic salah / device_id beda | `systemctl status mosquitto kalta-mqtt-bridge`; cek `journalctl -u kalta-mqtt-bridge` |
| MQTT connection refused | listener/port/firewall | `ss -tulpn \| grep 1883`; cek `ufw status` |
| TLS error di simulator | self-signed / CA salah | gunakan `--ca-cert` yang benar; `--insecure` hanya untuk lab |
| Setpoint 403 | login sebagai `petani` | login `admin` (owner) |
| CSRF invalid | cookie hilang / secret key berubah | login ulang; pastikan `SECRET_KEY` tetap |
| Dashboard kosong | seed/bridge belum jalan | `python seed.py`, `python mqtt_bridge.py` |
| Kartu level belum muncul | DB lama dibuat sebelum `node-level` | `python seed.py --reset` (data dummy, aman di lab) |
| `permission denied for table ...` setelah reset | `seed.py --reset` menghapus grant tabel C4 | jalankan ulang grant `iot_app` (C4) |

---

## 11. Etika

Aplikasi ini hanya untuk lab `192.168.56.0/24`. Jangan deploy ke internet, jangan gunakan data nyata, dan jangan menyerang sistem di luar lab.
