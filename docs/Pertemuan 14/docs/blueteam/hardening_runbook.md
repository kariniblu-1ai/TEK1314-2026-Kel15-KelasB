# Hardening Runbook — Eksekusi & Capture Bukti

**Tujuan:** menyelesaikan minimal **8 kontrol inti + B4 + C4** (target 10) dengan bukti before/after yang bisa langsung dipakai di slide dan `hardening_checklist.md`.
**Target:** `iot-target` (`192.168.56.20`) — Ubuntu 22.04 + Mosquitto + bridge + Nginx + Flask/Gunicorn + PostgreSQL
**Estimasi:** 5–7 jam (replika sudah berjalan)
**Prasyarat:** snapshot `baseline-clean`, akses konsol hypervisor, user sudo non-root.

> Kerjakan **satu kontrol → verifikasi → ambil bukti → update checklist**. Jangan menyalin semua command sekaligus.

---

## 0. Pre-flight (15 menit)

```bash
hostnamectl
ip -brief addr
ip route
ping -c 2 192.168.56.10
ping -c 2 192.168.56.30

systemctl status ssh nginx postgresql mosquitto iot-dashboard kalta-mqtt-bridge --no-pager
curl -s http://127.0.0.1:8080/health
curl -sI http://192.168.56.20/
sudo ss -tulpn
sudo ufw status verbose
timeout 3 mosquitto_sub -h 127.0.0.1 -t 'kaltafarm/#' -v || true
```

**Checklist:**
- [ ] Snapshot `baseline-clean`.
- [ ] User `blueadmin` bisa sudo dan login SSH.
- [ ] Key SSH diuji dari sesi baru.
- [ ] Konsol hypervisor bisa diakses.
- [ ] Password baru disimpan di password manager.
- [ ] Folder evidence siap.

---

## 1. Capture bukti (10 menit)

```bash
mkdir -p ~/evidence/{before,after,logs}
cd ~/evidence
script -q -a logs/hardening_session_$(date +%F).log
```

Screenshot:
```bash
gnome-screenshot -f before/B1_ufw_before.png
scrot after/B1_ufw_after.png
```

Output command:
```bash
sudo ufw status verbose > after/B1_ufw_status.txt 2>&1
sudo ss -tulpn > after/B2_ss.txt 2>&1
sudo sshd -T > after/A1_sshd_effective.txt 2>&1
```

Naming:
```
<ID>_<before|after>_<artifact>_<YYYYMMDD>.<ext>
```

---

## 2. Baseline before (20 menit)

```bash
# Dari Attacker
nmap -sS -sV -O -p 22,80,443,1883,8883,8080,5432,2222 \
  -oA docs/blueteam/evidence/nmap_before 192.168.56.20

curl -sI http://192.168.56.20/
curl -s http://192.168.56.20/health
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v

# Di Target
sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak.$(date +%F)
sudo ufw status verbose > docs/blueteam/evidence/ufw_before.txt 2>&1
sudo ss -tulpn > docs/blueteam/evidence/ss_before.txt
dpkg -l | grep -E 'openssh-server|nginx|postgresql|python3' \
  > docs/blueteam/evidence/packages_before.txt
curl -s http://127.0.0.1:8080/health > docs/blueteam/evidence/app_health_before.json
```

Catat di checklist: port terbuka sebelum = «isi».

---

## 3. Fase A — Access & Authentication

### A1 — Root login off (10 menit)
```bash
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
grep -qi '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin no' | sudo tee -a /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl restart ssh
sudo sshd -T | grep -i permitrootlogin
ssh root@192.168.56.20   # harus Permission denied
```
**Bukti:** config before/after + login root ditolak.

### A2 — Key-only SSH (20 menit)
```bash
ssh-keygen -t ed25519 -a 100 -f ~/.ssh/iot_lab -C "blue-team@lab"
ssh-copy-id -i ~/.ssh/iot_lab.pub blueadmin@192.168.56.20
ssh -i ~/.ssh/iot_lab blueadmin@192.168.56.20 'echo KEY_OK'

sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?KbdInteractiveAuthentication.*/KbdInteractiveAuthentication no/' /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl reload ssh

ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no blueadmin@192.168.56.20
```
**Bukti:** key login berhasil, password ditolak. Jika terkunci: konsol → restore backup.

### A3 — Port 2222 (10 menit, opsional)
```bash
sudo sed -i 's/^#\?Port .*/Port 2222/' /etc/ssh/sshd_config
grep -qi '^Port ' /etc/ssh/sshd_config || echo 'Port 2222' | sudo tee -a /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl restart ssh
sudo ss -tulpn | grep sshd
```
**Bukti:** nmap 22 tertutup, 2222 terbuka.

### A4 — fail2ban (15 menit)
```bash
sudo apt install -y fail2ban
sudo tee /etc/fail2ban/jail.local >/dev/null <<'EOF'
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5
backend  = systemd

[sshd]
enabled = true
port    = 22
logpath = %(sshd_log)s
EOF
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
```
A3 opsional: jika SSH sudah dipindah ke 2222, ganti `port = 22` menjadi `port = 2222`.

Uji dari attacker:
```bash
for i in $(seq 1 6); do
  ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no \
      wrong@192.168.56.20 -p 22
done
sudo fail2ban-client status sshd
```
**Bukti:** status jail + daftar banned + `auth.log`.

### A5 — MFA dashboard (opsional, 60 menit)
Implementasi TOTP dengan `pyotp` atau OAuth. Jika belum, tandai `[!] N/A` dengan alasan jujur. Jangan klaim MFA hanya karena password kuat.

---

## 4. Fase B — Service & Attack Surface

### B1 — UFW (20 menit)
```bash
sudo apt install -y ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw default deny routed
# A3 opsional: jika belum pindah port, buka 22. Jika sudah, buka 2222 dan tutup 22.
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
# sudo ufw allow from 192.168.56.0/24 to any port 2222 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 80 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 443 proto tcp
# 1883 untuk baseline/C2; hapus setelah C6
sudo ufw allow from 192.168.56.0/24 to any port 1883 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 8883 proto tcp
sudo ufw --force enable
sudo ufw status numbered
```
**Bukti:** `ufw status` + nmap after. Pastikan 1883/8080/5432 tidak terbuka setelah TLS.

> Jika terkunci: konsol → `sudo ufw disable`, perbaiki rule, enable lagi.

### B2 — Disable service (10 menit)
```bash
sudo systemctl disable --now avahi-daemon cups cups-browsed bluetooth rpcbind 2>/dev/null || true
sudo ss -tulpn > docs/blueteam/evidence/ss_after_services.txt
```
**Bukti:** `ss` before/after; daftar service enabled.

### B3 — Patch (30–60 menit)
```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
sudo reboot
```
Setelah reboot:
```bash
uname -a
apt list --upgradable
sudo unattended-upgrade --dry-run -d
```
**Bukti:** `apt` before/after; versi kernel/paket.

### B4 — Hapus default credential (30 menit)
```bash
# Dashboard — /etc/iot-dashboard.env hanya bisa dibaca root:iotapp.
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password admin'
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password petani'

# Jalankan B4 sebelum C4; setelah C4, gunakan iot_owner sementara untuk langkah ini.

# MQTT: matikan anonim (detail di C2)
sudo grep -R "allow_anonymous" /etc/mosquitto/conf.d/
sudo systemctl restart mosquitto
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v   # harus gagal

# PostgreSQL
sudo -u postgres psql -c "ALTER ROLE iot_owner WITH PASSWORD 'GANTI-OWNER';"
# Jika role iot_app belum dibuat, lewati baris ini.
sudo -u postgres psql -c "ALTER ROLE iot_app WITH PASSWORD 'GANTI-APP';"
sudo grep -vE '^\s*#|^\s*$' /etc/postgresql/*/main/pg_hba.conf

# Samakan URL runtime dengan password baru (baseline = iot_owner).
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_owner:GANTI-OWNER@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge

# API key
NEW_KEY=$(openssl rand -hex 24)
sudo sed -i "s/^DEVICE_API_KEY=.*/DEVICE_API_KEY=$NEW_KEY/" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard
```
**Bukti:** login `admin123`/`petani123` gagal; API key lama 401; key baru 201. Bukti MQTT anonim ada di C2.

---

## 5. Fase C — Data & Application

### C1 — Secrets ke env (20 menit)
```bash
# Runtime memakai /etc; jangan menimpa .env hanya dengan dua variabel.
sudo chmod 640 /etc/iot-dashboard.env
sudo chown root:iotapp /etc/iot-dashboard.env
sudo sed -i "s#^SECRET_KEY=.*#SECRET_KEY=$(openssl rand -hex 32)#" /etc/iot-dashboard.env
sudo sed -i "s#^DEVICE_API_KEY=.*#DEVICE_API_KEY=$(openssl rand -hex 24)#" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard

# Verifikasi dari root repo
git check-ignore -v replica/.env || true
grep -RInE "(password|secret|token|api_key)[[:space:]]*=[[:space:]]*[\"']" --include='*.py' replica | grep -v '.env' | grep -v venv || true
```
**Bukti:** snippet before/after, `.env` tidak ter-track.

### C2 — Validasi input, otorisasi, dan MQTT ACL (30 menit)
- Pastikan query memakai ORM/parameterized.
- Validasi `node_code` dan range `value`; bridge memvalidasi `device_id` dan range metrik.
- Jinja autoescape; jangan `|safe`.
- Endpoint dashboard wajib login; telemetry HTTP wajib API key.
- Hanya owner yang bisa setpoint; petani read-only.
- MQTT: `allow_anonymous false`, password_file, ACL per device.
- Untuk produksi: API key/token per device.

```bash
sudo mosquitto_passwd -c /etc/mosquitto/passwd kalta-bridge
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-device-01
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-dashboard
sudo cp /opt/iot-dashboard/mosquitto/aclfile.example /etc/mosquitto/aclfile
sudo cp /opt/iot-dashboard/mosquitto/kalta-auth.conf /etc/mosquitto/conf.d/kalta.conf
sudo chown mosquitto:mosquitto /etc/mosquitto/passwd /etc/mosquitto/aclfile
sudo chmod 640 /etc/mosquitto/passwd /etc/mosquitto/aclfile
sudo systemctl restart mosquitto

sudo sed -i 's/^MQTT_USERNAME=.*/MQTT_USERNAME=kalta-bridge/' /etc/iot-dashboard.env
sudo sed -i 's/^MQTT_PASSWORD=.*/MQTT_PASSWORD=GANTI-PASSWORD-BRIDGE/' /etc/iot-dashboard.env
sudo systemctl restart kalta-mqtt-bridge
```

**Catatan:** C6 belum dijalankan pada urutan ini, jadi gunakan `http://`. Setelah C6, ulangi dengan `https://`.

```bash
# SQLi login harus gagal
CSRF=$(curl -s -c /tmp/c.txt http://192.168.56.20/login | grep -oP 'name="_csrf" value="\K[^"]+')
curl -s -b /tmp/c.txt -c /tmp/c.txt -X POST http://192.168.56.20/login \
  --data-urlencode "username=' OR '1'='1" \
  --data-urlencode "password=x" \
  --data-urlencode "_csrf=$CSRF" -i

# Telemetry tanpa key harus 401
curl -s -X POST http://192.168.56.20/api/v1/telemetry \
  -H 'Content-Type: application/json' \
  -d '{"node_code":"node-ppm","value":650}'

# Dengan key harus 201
curl -s -X POST http://192.168.56.20/api/v1/telemetry \
  -H "X-API-Key: $DEVICE_API_KEY" \
  -H 'Content-Type: application/json' \
  -d '{"node_code":"node-ppm","value":650}'

# MQTT anonim harus ditolak
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v

# MQTT auth + ACL: topic sendiri boleh
mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-01/telemetry \
  -m '{"device_id":"kaltafarm-01","ppm":700,"ph":6.5,"suhu":27}'

# Topic device lain harus ditolak
mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-02/telemetry -m '{}'
```
**Bukti:** respons SQLi gagal, 401/201, MQTT anonim/ACL ditolak, log.

### C3 — Rate limit login (15 menit, opsional)
```bash
sudo nginx -t && sudo systemctl reload nginx
for i in $(seq 1 10); do
  curl -sk -o /dev/null -w "%{http_code}\n" https://192.168.56.20/login
done
```
**Bukti:** config + HTTP 429.

### C4 — Least privilege DB (30 menit)
```bash
# Jika role iot_app sudah dibuat saat deployment, lewati CREATE ROLE.
sudo -u postgres psql -d iotdb <<'SQL'
REVOKE ALL ON DATABASE iotdb FROM PUBLIC;
CREATE ROLE iot_app LOGIN PASSWORD 'GANTI-APP';
GRANT CONNECT ON DATABASE iotdb TO iot_app;
GRANT USAGE ON SCHEMA public TO iot_app;
GRANT SELECT, INSERT ON readings TO iot_app;
GRANT SELECT ON nodes, users, setpoints TO iot_app;
GRANT UPDATE ON setpoints TO iot_app;
GRANT SELECT, INSERT, UPDATE ON device_state TO iot_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO iot_app;
SQL
```
Uji:
```bash
# Baseline sengaja memakai iot_owner; C4 mempersempit runtime ke iot_app.
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_app:GANTI-APP@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge
psql "postgresql://iot_app:GANTI-APP@127.0.0.1/iotdb" -c "DROP TABLE readings;"   # harus gagal
psql "postgresql://iot_app:GANTI-APP@127.0.0.1/iotdb" -c "SELECT count(*) FROM readings;"
```
**Bukti:** `\du`, `\dp`, DROP gagal.

### C5 — Logging (20 menit)
```bash
sudo sed -i 's/^#\?Storage=.*/Storage=persistent/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald

sudo -u postgres psql <<'SQL'
ALTER SYSTEM SET log_connections = on;
ALTER SYSTEM SET log_disconnections = on;
ALTER SYSTEM SET log_min_duration_statement = 500;
SELECT pg_reload_conf();
SQL

logger "SOC-TEST from iot-target $(date -Is)"
journalctl -n 5 --no-pager
journalctl -u mosquitto -n 20 --no-pager
journalctl -u kalta-mqtt-bridge -n 20 --no-pager
```
**Bukti:** `journalctl` persistent; `logger`, MQTT, dan bridge log terlihat di SO (jika forwarding aktif).

### C6 — TLS (30 menit)
```bash
sudo mkdir -p /etc/nginx/ssl
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/iot-target.key \
  -out /etc/nginx/ssl/iot-target.crt \
  -subj "/CN=iot-target.lab" \
  -addext "subjectAltName=IP:192.168.56.20,DNS:iot-target.lab"

sudo cp replica/deploy/nginx-iot.conf /etc/nginx/sites-available/iot-dashboard
sudo ln -sf /etc/nginx/sites-available/iot-dashboard /etc/nginx/sites-enabled/iot-dashboard
sudo nginx -t && sudo systemctl reload nginx

sudo sed -i 's/^COOKIE_SECURE=.*/COOKIE_SECURE=1/' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard

openssl s_client -connect 192.168.56.20:443 -servername iot-target.lab </dev/null
curl -sI http://192.168.56.20/ | grep -i location

# MQTT TLS: buat CA/server cert lalu aktifkan kalta-hardened.conf
# (langkah lengkap: docs/lab-setup/README.md §8.12)
sudo cp /opt/iot-dashboard/mosquitto/kalta-hardened.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo systemctl restart kalta-mqtt-bridge
mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-dashboard -P '...' -t 'kaltafarm/#' -v

# Tutup 1883 dari lab; listener tetap localhost untuk bridge
sudo ufw delete allow from 192.168.56.0/24 to any port 1883 proto tcp || true
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v
```
**Bukti:** handshake TLS, redirect HTTP→HTTPS, cookie `Secure`, MQTT 8883 TLS, 1883 tertutup dari attacker.

---

## 6. Verifikasi akhir (30 menit)

```bash
# Dari Attacker
nmap -sS -sV -O -p 22,80,443,1883,8883,8080,5432,2222 \
  -oA docs/blueteam/evidence/nmap_after 192.168.56.20

# Di Target
sudo ufw status verbose
sudo ss -tulpn
sudo fail2ban-client status sshd
systemctl --failed
curl -s http://127.0.0.1:8080/health
curl -sk https://192.168.56.20/health
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v
```

**Kriteria lulus:**
- [ ] Hanya SSH yang dipakai (22 atau 2222), 80/443/8883 yang relevan terbuka dari attacker.
- [ ] 1883/8080/5432 tidak terekspos.
- [ ] Login root & password SSH gagal.
- [ ] Password default dashboard gagal.
- [ ] MQTT anonim ditolak; ACL device bekerja.
- [ ] Telemetry tanpa API key 401; key benar 201.
- [ ] `ufw` aktif; `fail2ban` jalan.
- [ ] Tidak ada service failed.
- [ ] Checklist terisi + bukti tersalin ke repo.

---

## 7. Rollback

| Situasi | Tindakan |
|---|---|
| SSH terkunci | Konsol → restore `/etc/ssh/sshd_config.bak.*`, restart ssh |
| UFW memblokir semua | Konsol → `sudo ufw disable`, perbaiki, enable |
| Dashboard mati | `systemctl status iot-dashboard`; cek `/etc/iot-dashboard.env`; restart |
| MQTT/bridge mati | `systemctl status mosquitto kalta-mqtt-bridge`; cek listener/ACL; rollback config |
| DB user salah | `sudo -u postgres psql` → perbaiki grant/role |
| Nginx 502 | cek Gunicorn `ss -tulpn \| grep 8080`, log journal |
| Semua gagal | Restore snapshot `baseline-clean`, ulangi |

---

## 8. Time budget

| Blok | Durasi | Kontrol |
|---|---|---|
| Pre-flight + capture | 25 menit | — |
| Baseline | 20 menit | before |
| Access | 55 menit | A1, A2, A3, A4 |
| Surface | 75 menit | B1, B2, B3, B4 |
| Data/App | 105 menit | C1, C2, C4 (+C3/C5/C6) |
| Verifikasi + bukti | 30 menit | after |
| **Total** | **±5–6 jam** | 10–15 kontrol |

---

## 9. Yang tidak boleh dilakukan

- Menjalankan hardening pada sistem IoT asli/Mitra.
- Menonaktifkan password SSH sebelum key terbukti bekerja.
- Mengaktifkan UFW sebelum aturan SSH masuk.
- Menyimpan password/API key asli di repo, slide, atau screenshot.
- Mengklaim kontrol "selesai" tanpa verifikasi.
- Menjalankan DoS di luar lab atau tanpa persetujuan.
