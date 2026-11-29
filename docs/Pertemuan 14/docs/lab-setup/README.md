# Panduan Konfigurasi 3 VM — KALTA FARM

**PBL Keamanan Siber TEK1314 · Minggu 9 · Checkpoint Fase 1 → Fase 2**
**Target:** replika backend KALTA FARM di lab terisolasi `192.168.56.0/24`

Panduan ini adalah langkah operasional dari kondisi **3 VM kosong/setengah jadi** sampai:
1. Target Node menjalankan replika backend (MQTT + bridge + database + dashboard),
2. Attacker Node punya baseline ping/nmap,
3. Security Onion terbukti melihat traffic lab,
4. hardening dijalankan dan bukti before/after tersimpan.

> **Baca dulu — perubahan asumsi dari scaffold awal.**
> Laporan baru KALTA FARM mendeskripsikan **satu ESP32-S3** dengan sensor **PPM/TDS, pH, suhu, dan level**, data dikirim lewat **MQTT** ke backend/bridge lalu **Firebase**, dan aplikasi **mobile** untuk owner/petani. Scaffold awal memakai 3 node ESP32 + HTTP/PostgreSQL.
>
> Replika yang dipakai di panduan ini:
> - **satu device** `kaltafarm-01` dengan **empat metrik sensor logis** (PPM, suhu, pH, level) dan status pompa,
> - **MQTT** sebagai protokol utama (sesuai proyek asli),
> - **PostgreSQL** sebagai pengganti Firebase (limitasi yang harus disebut di slide),
> - **web dashboard** sebagai pengganti aplikasi mobile yang belum dibuat,
> - role **owner/petani** tetap direplikasi.
>
> Jika kelompok tetap memakai 3 node fisik terpisah, tambahkan `device_id` lain dan ACL per device; struktur lab tidak berubah.

> **Pindah ke PC kedua?** Laptop utama maksimal 8 GB RAM, jadi lab 3-VM live dipindahkan ke host lain. Lihat [`portable-host-2.md`](portable-host-2.md) untuk spesifikasi, transfer OVA, dan skrip VirtualBox.

---

## 0. Ringkasan yang harus jadi

| VM | Hostname | IP lab | Peran | Service utama |
|---|---|---|---|---|
| VM 1 | `kali-attacker` | `192.168.56.10` | Attacker Node | Nmap, Hydra, Burp/ZAP, mosquitto clients, Wireshark |
| VM 2 | `iot-target` | `192.168.56.20` | Target Node | Mosquitto, bridge, PostgreSQL, Flask/Gunicorn, Nginx |
| VM 3 | `soc-monitor` | `192.168.56.30` | Monitoring Node | Security Onion (Zeek, Suricata, Elastic/Hunt) |

**Jaringan:** host-only `192.168.56.0/24`, tanpa gateway ke internet.
**NAT:** adapter kedua hanya untuk install/update, dilepas setelah selesai.
**Data:** 100% dummy.

### Alur data

```
mqtt_simulator.py (ESP32-S3)
        │  publish JSON
        ▼
Mosquitto :1883 (baseline, anonim)
        │  subscribe kaltafarm/+/telemetry
        ▼
mqtt_bridge.py ──► PostgreSQL (iotdb) ──► Flask/Gunicorn :8080 ──► Nginx :80/:443
        ▲                                                               │
        └──────────── setpoint ◄── tabel setpoints ◄── dashboard owner ┘
```

### Topik MQTT

| Topic | Arah | Isi |
|---|---|---|
| `kaltafarm/kaltafarm-01/telemetry` | device → broker → bridge | `ppm`, `ph`, `suhu`, `level`, `pump_status`, `ts` |
| `kaltafarm/kaltafarm-01/setpoint` | bridge → broker → device | `ppm_target`, `ph_target`, `ts` |
| `kaltafarm/kaltafarm-01/status` | device → broker | status koneksi/pompa (opsional) |
| `kaltafarm/kaltafarm-01/log` | device → broker | log perangkat (opsional) |

---

## 1. Prasyarat VM

| VM | vCPU | RAM | Disk | Catatan |
|---|---:|---:|---:|---|
| Kali | 2 | 4 GB | 40 GB | GUI membantu untuk Burp/Wireshark |
| Ubuntu target | 2 | 4 GB | 40 GB | Ubuntu Server 22.04 LTS |
| Security Onion | 4 | 16 GB | 200 GB | Butuh 2 NIC; jika RAM host terbatas, gunakan PCAP import |

> **Total host:** 32 GB RAM direkomendasikan (24 GB kondisional), 6 core/12 thread, dan 300–400 GB disk bebas. Host 16 GB hanya layak jika SO dari OVA lama memakai ≤ 6 GB dan target/Kali diturunkan; SO 2.4 resmi 16 GB tidak muat. Lihat [`portable-host-2.md`](portable-host-2.md) §9 dan jalankan `scripts/vbox/Get-KaltaInventory.ps1`.

Di VirtualBox/VMware:
- **Adapter 1:** Host-only / Internal network → `192.168.56.0/24`.
- **Adapter 2:** NAT (untuk `apt`, `pip`, dsb). **Matikan setelah instalasi** agar lab benar-benar terisolasi.
- Security Onion: adapter monitoring tanpa IP + adapter management `192.168.56.30`.

**Snapshot sebelum mulai:** `00-clean-install`.
**Snapshot setelah replika jalan:** `01-baseline-replica`.
**Snapshot setelah hardening:** `02-hardened`.

> Jangan taruh snapshot di disk yang sama jika host hampir penuh. Hapus snapshot lama setelah presentasi.

---

## 2. Konfigurasi IP

### 2.1 Ubuntu Target (`192.168.56.20`)

Cek nama interface:

```bash
ip -br addr
```

Buat netplan (ganti `enp0s8` sesuai hasil `ip -br addr`):

```bash
sudo tee /etc/netplan/01-lab.yaml >/dev/null <<'EOF'
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses: [192.168.56.20/24]
      optional: true
EOF
sudo chmod 600 /etc/netplan/01-lab.yaml
sudo netplan apply
ip -br addr
```

Tidak ada `gateway4`/default route di NIC lab. Cek:

```bash
ip route
```

### 2.2 Kali Attacker (`192.168.56.10`)

Cari nama koneksi:

```bash
nmcli connection show
```

Set manual (ganti `"Wired connection 1"`):

```bash
sudo nmcli connection modify "Wired connection 1" \
  ipv4.method manual \
  ipv4.addresses 192.168.56.10/24 \
  ipv4.gateway "" \
  ipv4.dns ""
sudo nmcli connection up "Wired connection 1"
ip -br addr
```

### 2.3 Security Onion (`192.168.56.30`)

Gunakan `nmtui` atau installer SO:

```bash
sudo nmtui
```

- Management interface: `192.168.56.30/24`, tanpa gateway.
- Monitoring interface: **tanpa IP**, promiscuous.
- Jangan mengubah konfigurasi SO yang sudah berjalan tanpa snapshot.

### 2.4 Uji konektivitas

Dari Kali:

```bash
ping -c 4 192.168.56.20
ping -c 4 192.168.56.30
```

Dari Target:

```bash
ping -c 4 192.168.56.10
ping -c 4 192.168.56.30
```

Jika ping gagal:
- cek adapter VM berada di jaringan host-only yang sama,
- cek firewall (UFW/Windows Defender) di host,
- cek IP di kedua VM,
- jangan pakai NAT sebagai NIC lab.

---

## 3. Target Node — base setup

### 3.1 Update, user admin, timezone

```bash
sudo hostnamectl set-hostname iot-target
sudo timedatectl set-timezone Asia/Jakarta
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y \
  python3 python3-venv python3-pip \
  nginx postgresql postgresql-contrib \
  mosquitto mosquitto-clients \
  ufw fail2ban git curl openssl \
  rsyslog
```

Buat user sudo non-root (jangan pakai `root` untuk login harian):

```bash
sudo adduser blueadmin
sudo usermod -aG sudo blueadmin
```

Di sesi `blueadmin`, pastikan `sudo whoami` → `root`.

### 3.2 SSH key dari Kali/analyst

Di Kali:

```bash
ssh-keygen -t ed25519 -a 100 -f ~/.ssh/kalta_lab -C "blue-team@lab"
ssh-copy-id -i ~/.ssh/kalta_lab.pub blueadmin@192.168.56.20
ssh -i ~/.ssh/kalta_lab blueadmin@192.168.56.20
```

> A2 (key-only) **belum** diaktifkan sekarang. Baseline harus tetap punya password auth agar before/after terlihat.

### 3.3 Salin aplikasi ke Target

Dari host (bukan dari VM), masuk ke folder repo lalu:

```bash
# Ganti user/IP sesuai lab
scp -r replica blueadmin@192.168.56.20:/tmp/kalta-replica
```

Di Target:

```bash
sudo mkdir -p /opt/iot-dashboard
sudo cp -r /tmp/kalta-replica/. /opt/iot-dashboard/
sudo chown -R blueadmin:blueadmin /opt/iot-dashboard
```

Alternatif: `git clone <repo-url>` lalu `cp -r soc-iot-pbl/replica/. /opt/iot-dashboard/`.

---

## 4. Target Node — PostgreSQL + aplikasi

### 4.1 Buat database owner

```bash
sudo -u postgres psql <<'SQL'
CREATE ROLE iot_owner LOGIN PASSWORD 'GANTI-PASSWORD-OWNER';
CREATE DATABASE iotdb OWNER iot_owner;
SQL
```

Gunakan password kuat, simpan di password manager tim. Jangan commit.

### 4.2 Virtualenv + dependency

```bash
cd /opt/iot-dashboard
python3 -m venv venv
. venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
```

### 4.3 Konfigurasi `.env`

```bash
cp .env.example .env
nano .env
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

### 4.4 Seed database

```bash
cd /opt/iot-dashboard
. venv/bin/activate
set -a; . .env; set +a
python seed.py
```

Cek:

```bash
psql "postgresql://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1/iotdb" -c '\dt'
psql "postgresql://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1/iotdb" -c 'SELECT * FROM setpoints;'
```

### 4.5 User runtime least privilege (C4 nanti; boleh disiapkan sekarang)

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

Ubah `DATABASE_URL` di `/etc/iot-dashboard.env` (dan `.env` jika masih menjalankan Gunicorn manual) menjadi `iot_app` **saat C4**. Untuk baseline, memakai `iot_owner` adalah kondisi sengaja (C4 belum dijalankan).

### 4.6 Jalankan dashboard (baseline HTTP)

Sebelum Nginx TLS, gunakan Nginx HTTP sederhana agar dashboard bisa diakses dari Kali:

```bash
sudo tee /etc/nginx/sites-available/iot-dashboard >/dev/null <<'EOF'
server {
    listen 80;
    server_name _;
    server_tokens off;

    access_log /var/log/nginx/iot_access.log;
    error_log  /var/log/nginx/iot_error.log;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_read_timeout 30s;
    }
}
EOF
sudo ln -sf /etc/nginx/sites-available/iot-dashboard /etc/nginx/sites-enabled/iot-dashboard
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
```

Jalankan Gunicorn sementara (nanti dibuat service):

```bash
cd /opt/iot-dashboard
. venv/bin/activate
set -a; . .env; set +a
gunicorn --workers 2 --bind 127.0.0.1:8080 app:app
```

Dari Kali:

```bash
curl -I http://192.168.56.20/
```

Buka `http://192.168.56.20/` di browser → login `admin` / password lab.

---

## 5. Target Node — MQTT broker + bridge + simulator

### 5.1 Baseline Mosquitto (sengaja lemah)

```bash
sudo cp /opt/iot-dashboard/mosquitto/kalta-baseline.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl enable --now mosquitto
sudo systemctl restart mosquitto
sudo ss -tulpn | grep 1883
```

Pastikan konfigurasi default Debian tidak konflik. Jika ada `listener` lain, nonaktifkan file default atau gunakan satu file konfigurasi saja.

Tes dari Target:

```bash
mosquitto_sub -h 127.0.0.1 -t 'kaltafarm/#' -v
```

Tes dari Kali (harus berhasil di baseline):

```bash
mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v
```

### 5.2 Bridge MQTT → database

Di Target, terminal baru:

```bash
cd /opt/iot-dashboard
. venv/bin/activate
set -a; . .env; set +a
python mqtt_bridge.py
```

Log yang diharapkan:

```text
connected to MQTT broker 127.0.0.1:1883
subscribed to kaltafarm/+/telemetry
```

### 5.3 Simulator ESP32-S3

Jalankan dari Kali (meniru device eksternal) atau Target:

```bash
cd /path/ke/replica
python3 mqtt_simulator.py --host 192.168.56.20 --interval 5
```

Log:

```text
telemetry {"device_id": "kaltafarm-01", "ppm": ..., "ph": ..., "suhu": ..., "level": ..., "pump_status": ...}
```

Cek dashboard: empat kartu metrik + status pompa harus bertambah. Cek database:

```bash
psql "postgresql://iot_owner:...@127.0.0.1/iotdb" \
  -c "SELECT n.code, r.value, r.created_at FROM readings r JOIN nodes n ON n.id=r.node_id ORDER BY r.created_at DESC LIMIT 8;"
```

### 5.4 Setpoint owner/petani

- Login `admin` (owner) → panel **Setpoint Nutrisi** → ubah target → simpan.
- Login `petani` (read-only) → form tidak muncul; POST langsung harus `403`.
- Bridge akan publish ke `kaltafarm/kaltafarm-01/setpoint` setiap 5 detik jika berubah.
- Simulator akan menerima dan mencetak setpoint baru.

Ini bukti otorisasi role untuk C2.

### 5.5 Systemd (agar tahan logout/reboot)

> Hentikan Gunicorn manual dari §4.6 **dan** bridge manual dari §5.2 (`Ctrl+C`) sebelum menyalakan service, agar port 8080 tidak bentrok dan tidak ada dua bridge yang menulis data ganda.

```bash
sudo useradd --system --home /opt/iot-dashboard --shell /usr/sbin/nologin iotapp 2>/dev/null || true
sudo chown -R iotapp:iotapp /opt/iot-dashboard
sudo mkdir -p /opt/iot-dashboard/instance
sudo chown iotapp:iotapp /opt/iot-dashboard/instance

sudo cp /opt/iot-dashboard/deploy/iot-dashboard.service /etc/systemd/system/
sudo cp /opt/iot-dashboard/deploy/kalta-mqtt-bridge.service /etc/systemd/system/
sudo cp /opt/iot-dashboard/deploy/iot-dashboard.env.example /etc/iot-dashboard.env
sudo chmod 640 /etc/iot-dashboard.env
sudo chown root:iotapp /etc/iot-dashboard.env
sudo nano /etc/iot-dashboard.env   # isi nilai yang sama dengan .env

sudo systemctl daemon-reload
sudo systemctl enable --now iot-dashboard kalta-mqtt-bridge
sudo systemctl status iot-dashboard kalta-mqtt-bridge --no-pager
curl -s http://127.0.0.1:8080/health
```

> Service `iot-dashboard` memakai user `iotapp`; pastikan `/opt/iot-dashboard` dan `instance/` bisa dibaca/ditulis sesuai kebutuhan. Jangan jalankan Gunicorn sebagai root.

---

## 6. Attacker Node — tools & baseline

### 6.1 Install tools

```bash
sudo apt update
sudo apt install -y nmap hydra mosquitto-clients wireshark tcpdump \
  arping ettercap-text-only bettercap sqlmap curl whatweb
```

Burp Suite dan OWASP ZAP biasanya sudah ada di Kali; jika tidak, install dari repo Kali/unduh resmi.

### 6.2 Baseline ping + nmap (WAJIB screenshot)

```bash
mkdir -p ~/kalta-evidence
ping -c 4 192.168.56.20 | tee ~/kalta-evidence/ping_before.txt
nmap -sS -sV -p 22,2222,80,443,1883,8883,8080,5432 \
  -oA ~/kalta-evidence/nmap_before 192.168.56.20
```

Full scan (boleh setelah quick scan; bisa 5–15 menit):

```bash
sudo nmap -sS -sV -O -p- --min-rate 1000 \
  -oA ~/kalta-evidence/nmap_before_full 192.168.56.20
```

Screenshot terminal yang menunjukkan:
- `ping` 4/4 received,
- port `22`, `80`, `1883` terbuka,
- `8080`, `5432` tidak terbuka dari attacker (jika bind localhost),
- service/version banner.

Simpan juga:

```bash
cp ~/kalta-evidence/nmap_before.* /path/ke/repo/docs/blueteam/evidence/
```

### 6.3 Baseline MQTT (bukti kelemahan)

```bash
# Tanpa kredensial: baseline harus berhasil
timeout 6 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v

# Publish data palsu: baseline harus diterima
mosquitto_pub -h 192.168.56.20 \
  -t kaltafarm/kaltafarm-01/telemetry \
  -m '{"device_id":"kaltafarm-01","ppm":9999,"ph":14,"suhu":99,"ts":"2026-10-25T10:00:00Z"}'
```

Cek:
- subscriber melihat pesan,
- bridge mencatat `rejected` untuk nilai di luar range (validasi C2),
- dashboard tidak menampilkan nilai mustahil jika validasi bridge aktif.

> Baseline yang baik justru menunjukkan **apa yang gagal**: anonim subscribe berhasil, tetapi nilai di luar range ditolak bridge. Catat keduanya.

### 6.4 Simpan bukti sebelum hardening

Struktur yang disarankan:

```text
docs/blueteam/evidence/
├── 00-baseline/
│   ├── ping_before.txt
│   ├── nmap_before.nmap/.gnmap/.xml
│   ├── nmap_before.png
│   ├── mqtt_anon_sub.png
│   ├── dashboard_before.png
│   └── ufw_inactive.png
```

---

## 7. Monitoring Node — Security Onion

### 7.1 Cek service

```bash
sudo so-status
```

Pastikan Elasticsearch, Logstash, Kibana, Zeek, Suricata, dan Hunt berjalan.

### 7.2 Pastikan traffic terlihat

Cek interface:

```bash
ip -br addr
sudo tcpdump -i <iface-lab> -nn -c 20
```

Dari Kali:

```bash
ping -c 10 192.168.56.20
```

Jika `tcpdump` menangkap ICMP → monitoring siap. Jika tidak:
- VirtualBox: **Settings → Network → Advanced → Promiscuous Mode: Allow All**.
- VMware: port group → **Security → Promiscuous Mode: Accept**.
- Jika virtual switch tetap tidak meneruskan unicast: gunakan **SPAN/mirror** atau **PCAP import** (lihat `docs/design/ip_plan.md` §8).

### 7.3 Query baseline di Hunt

```text
event.dataset: zeek.conn and source.ip: 192.168.56.10
event.dataset: zeek.mqtt
event.dataset: zeek.http and destination.ip: 192.168.56.20
```

Catat timestamp dan screenshot. Untuk laporan, simpan juga PCAP:

```bash
# Di Target, selama ping/nmap dari Kali
sudo tcpdump -i any -nn -w /tmp/kalta-baseline.pcap
```

Upload ke SO jika live capture tidak memungkinkan.

---

## 8. Urutan hardening yang aman

**Status awal jujur: 0/15 kontrol, 0/8 inti.** Jangan menandai `[x]` sebelum ada bukti.

Target eksekusi: **10 kontrol** = 8 inti (A1, A2, A4, B1, B2, B3, C1, C2) + B4 + C4. Tambahkan C6 (TLS) karena MQTT plaintext adalah risiko utama.

### 8.1 Snapshot & catat baseline

```bash
# Di hypervisor
# Snapshot: 01-baseline-replica

# Di Target
sudo ufw status verbose > ~/evidence/ufw_before.txt
sudo ss -tulpn > ~/evidence/ss_before.txt
sudo sshd -T > ~/evidence/sshd_before.txt
sudo systemctl list-unit-files --state=enabled > ~/evidence/services_before.txt
```

### 8.2 A2 — SSH key-only (kerjakan paling awal)

Dari Kali:

```bash
ssh-keygen -t ed25519 -a 100 -f ~/.ssh/kalta_lab -C "blue-team@lab"
ssh-copy-id -i ~/.ssh/kalta_lab.pub blueadmin@192.168.56.20
ssh -i ~/.ssh/kalta_lab blueadmin@192.168.56.20 'echo key-ok'
```

Di Target:

```bash
sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak.$(date +%F)
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?KbdInteractiveAuthentication.*/KbdInteractiveAuthentication no/' /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl reload ssh
sudo sshd -T | grep -Ei 'passwordauthentication|pubkeyauthentication|kbdinteractive'
```

Uji dari sesi baru:

```bash
ssh -i ~/.ssh/kalta_lab blueadmin@192.168.56.20
ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no blueadmin@192.168.56.20
# harus ditolak
```

Bukti: config before/after, login key berhasil, login password gagal.

### 8.3 A1 — root login off

```bash
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
grep -qi '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin no' | sudo tee -a /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl reload ssh
sudo sshd -T | grep -i permitrootlogin
```

Uji `ssh root@192.168.56.20` → ditolak.

### 8.4 A4 — fail2ban

```bash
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

Uji 6 login gagal dari Kali, lalu:

```bash
sudo fail2ban-client status sshd
```

### 8.5 B1 — UFW (setelah A2/A4)

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw default deny routed

# SSH untuk admin lab
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
# Dashboard baseline HTTP; nanti 443 setelah C6
sudo ufw allow from 192.168.56.0/24 to any port 80 proto tcp
# MQTT baseline; nanti tutup 1883 dan buka 8883
sudo ufw allow from 192.168.56.0/24 to any port 1883 proto tcp

sudo ufw --force enable
sudo ufw status numbered
```

**Jangan** membuka `8080`, `5432`, `9099`, atau port database ke lab.

### 8.6 B2 — matikan service tidak perlu

```bash
sudo systemctl disable --now avahi-daemon cups cups-browsed bluetooth rpcbind 2>/dev/null || true
sudo ss -tulpn
sudo systemctl list-unit-files --state=enabled
```

Jangan matikan: `ssh`, `nginx`, `postgresql`, `mosquitto`, `iot-dashboard`, `kalta-mqtt-bridge`.

### 8.7 B3 — patch

```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
sudo unattended-upgrade --dry-run -d
sudo reboot
```

Catat versi sebelum/sesudah.

### 8.8 B4 — hapus kredensial default

**Dashboard:**

```bash
# /etc/iot-dashboard.env hanya bisa dibaca root:iotapp, jadi jalankan sebagai root.
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password admin'
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password petani'
```

**PostgreSQL:**

```bash
sudo -u postgres psql -c "ALTER ROLE iot_owner WITH PASSWORD 'GANTI-PASSWORD-OWNER';"
# Jika role iot_app belum dibuat (4.5 dilewati), lewati baris ini.
sudo -u postgres psql -c "ALTER ROLE iot_app WITH PASSWORD 'GANTI-PASSWORD-APP';"

# Samakan URL runtime dengan password baru (baseline memakai iot_owner).
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge
```

> Jika masih memakai Gunicorn/bridge manual, ubah juga `DATABASE_URL` di `/opt/iot-dashboard/.env`. Jika C4 sudah aktif, gunakan URL `iot_app` dengan password barunya.

**API key fallback HTTP:**

```bash
NEW_KEY=$(openssl rand -hex 24)
sudo sed -i "s/^DEVICE_API_KEY=.*/DEVICE_API_KEY=$NEW_KEY/" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard
```

**MQTT:** jangan biarkan `allow_anonymous true`. Lanjut ke C2.

Bukti: login default gagal, API key lama 401. Bukti MQTT anonim ada di C2.

### 8.9 C1 — secrets di env, bukan hardcoded

```bash
sudo chmod 640 /etc/iot-dashboard.env
sudo chown root:iotapp /etc/iot-dashboard.env

# Rotasi tanpa menghapus variabel lain
sudo sed -i "s#^SECRET_KEY=.*#SECRET_KEY=$(openssl rand -hex 32)#" /etc/iot-dashboard.env
sudo sed -i "s#^DEVICE_API_KEY=.*#DEVICE_API_KEY=$(openssl rand -hex 24)#" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard

# Jalankan dari root repo, bukan /opt
cd /path/ke/soc-iot-pbl
git check-ignore -v replica/.env || true
grep -RInE "(password|secret|token|api_key)[[:space:]]*=[[:space:]]*[\"']" --include='*.py' --include='*.js' replica \
  | grep -v '.env' | grep -v venv || true
```

Pastikan `.env` tidak pernah masuk Git. Jika pernah, rotasi semua secret.

### 8.10 C2 — MQTT auth/ACL + validasi input + otorisasi

**MQTT user & ACL:**

```bash
sudo mosquitto_passwd -c /etc/mosquitto/passwd kalta-bridge
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-device-01
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-dashboard

sudo cp /opt/iot-dashboard/mosquitto/aclfile.example /etc/mosquitto/aclfile
sudo chown mosquitto:mosquitto /etc/mosquitto/passwd /etc/mosquitto/aclfile
sudo chmod 640 /etc/mosquitto/passwd /etc/mosquitto/aclfile

sudo cp /opt/iot-dashboard/mosquitto/kalta-auth.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo ss -tulpn | grep -E '1883|8883'
```

> `kalta-auth.conf` masih plaintext (untuk bukti C2), tetapi sudah menolak anonim dan menerapkan ACL. TLS 8883 baru diaktifkan di C6. Jangan langsung memakai `kalta-hardened.conf` di sini karena sertifikat TLS belum dibuat.

**Beri kredensial bridge dan restart:**

```bash
sudo sed -i 's/^MQTT_USERNAME=.*/MQTT_USERNAME=kalta-bridge/' /etc/iot-dashboard.env
sudo sed -i 's/^MQTT_PASSWORD=.*/MQTT_PASSWORD=GANTI-PASSWORD-BRIDGE/' /etc/iot-dashboard.env
sudo systemctl restart kalta-mqtt-bridge
sudo journalctl -u kalta-mqtt-bridge -n 20 --no-pager
```

Simulator dari Kali juga harus memakai kredensial:

```bash
MQTT_USERNAME=kalta-device-01 MQTT_PASSWORD='GANTI-PASSWORD-DEVICE' \
python3 mqtt_simulator.py --host 192.168.56.20 --port 1883 --interval 5
```

Uji:

```bash
# Tanpa kredensial: harus ditolak
mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v

# Dengan kredensial read-only: harus berhasil
mosquitto_sub -h 192.168.56.20 -p 1883 \
  -u kalta-dashboard -P '...' -t 'kaltafarm/#' -v

# Device hanya boleh publish topic miliknya
mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-01/telemetry \
  -m '{"device_id":"kaltafarm-01","ppm":700,"ph":6.5,"suhu":27}'

# Publish ke topic device lain harus ditolak ACL
mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-02/telemetry -m '{}'
```

**Validasi aplikasi:**

- bridge menolak `device_id` asing,
- bridge menolak nilai di luar `TELEMETRY_RANGES`,
- `/api/v1/setpoints` hanya owner,
- form setpoint punya CSRF,
- Jinja autoescape; tidak ada `|safe` untuk input pengguna,
- query memakai SQLAlchemy ORM.

**Uji** (C6 belum jalan, jadi masih `http://`; gunakan cookie hasil login petani/admin):

```bash
# petani POST setpoint -> 403
curl -b petani-cookies.txt -X POST http://192.168.56.20/api/v1/setpoints \
  -H 'Content-Type: application/json' -d '{"ppm_target":800}'

# nilai mustahil -> 422
curl -b admin-cookies.txt -X POST http://192.168.56.20/api/v1/setpoints \
  -H 'Content-Type: application/json' -d '{"ppm_target":9999}'

# telemetry tanpa API key -> 401 (fallback HTTP)
curl -X POST http://192.168.56.20/api/v1/telemetry \
  -H 'Content-Type: application/json' -d '{"node_code":"node-ppm","value":700}'
```

> Setelah C6, ulangi dengan `https://192.168.56.20` (dan `-k` selama memakai self-signed cert) untuk memastikan kontrol tetap bekerja.

### 8.11 C4 — least privilege database

Pastikan role `iot_app` dan grant sudah dibuat (lihat §4.5), lalu ganti URL runtime dari `iot_owner` ke `iot_app`:

```bash
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_app:GANTI-PASSWORD-APP@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge
sudo grep '^DATABASE_URL' /etc/iot-dashboard.env
```

> Ganti `GANTI-PASSWORD-APP` dengan password sebenarnya. Jika masih menjalankan Gunicorn manual, ubah juga `DATABASE_URL` di `/opt/iot-dashboard/.env`; jangan biarkan dua jalur memakai user berbeda tanpa catatan.

Uji:

```bash
psql "postgresql://iot_app:PASSWORD@127.0.0.1/iotdb" -c 'SELECT count(*) FROM readings;'
psql "postgresql://iot_app:PASSWORD@127.0.0.1/iotdb" -c 'DROP TABLE readings;'   # harus gagal
```

Jika app error karena grant kurang, tambahkan grant minimum yang diperlukan dan catat.

### 8.12 C6 — TLS untuk dashboard dan MQTT (sangat disarankan)

**Nginx TLS:**

```bash
sudo mkdir -p /etc/nginx/ssl
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/iot-target.key \
  -out /etc/nginx/ssl/iot-target.crt \
  -subj "/CN=iot-target.lab" \
  -addext "subjectAltName=IP:192.168.56.20,DNS:iot-target.lab"

sudo cp /opt/iot-dashboard/deploy/nginx-iot.conf /etc/nginx/sites-available/iot-dashboard
sudo nginx -t && sudo systemctl reload nginx

sudo sed -i 's/^COOKIE_SECURE=.*/COOKIE_SECURE=1/' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard
```

Uji:

```bash
curl -sI http://192.168.56.20/ | grep -i location
curl -sk -I https://192.168.56.20/health
```

**MQTT TLS:** buat CA + server cert, lalu aktifkan `kalta-hardened.conf`:

```bash
sudo mkdir -p /etc/mosquitto/certs
cd /etc/mosquitto/certs

sudo openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout ca.key -out ca.crt -subj "/CN=KALTA-Lab-CA"
sudo openssl req -newkey rsa:2048 -nodes \
  -keyout server.key -out server.csr -subj "/CN=iot-target.lab"
sudo openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 825 \
  -extfile <(printf "subjectAltName=IP:192.168.56.20,DNS:iot-target.lab")

sudo chown -R mosquitto:mosquitto /etc/mosquitto/certs
sudo chmod 600 /etc/mosquitto/certs/ca.key
sudo chmod 640 /etc/mosquitto/certs/server.key
sudo chmod 644 /etc/mosquitto/certs/ca.crt /etc/mosquitto/certs/server.crt

sudo cp /opt/iot-dashboard/mosquitto/kalta-hardened.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo systemctl restart kalta-mqtt-bridge
sudo ss -tulpn | grep -E '1883|8883'
sudo journalctl -u kalta-mqtt-bridge -n 10 --no-pager
```

Uji dari Kali (salin `ca.crt` dulu):

```bash
mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-dashboard -P '...' -t 'kaltafarm/#' -v
```

Simulator setelah TLS:

```bash
MQTT_USERNAME=kalta-device-01 MQTT_PASSWORD='GANTI-PASSWORD-DEVICE' \
python3 mqtt_simulator.py --host 192.168.56.20 --port 8883 \
  --tls --ca-cert ca.crt --interval 5
```

Setelah TLS jalan, tutup 1883 dari lab (biarkan 80 tetap untuk redirect):

```bash
sudo ufw delete allow from 192.168.56.0/24 to any port 1883 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 8883 proto tcp
sudo ufw status numbered
```

> `kalta-hardened.conf` sudah membatasi 1883 ke `127.0.0.1`. Dari attacker, port 1883 harus tertutup.

### 8.13 C3/C5 (opsional)

**C3 — rate limit login:** gunakan `deploy/nginx-iot.conf` yang sudah punya `limit_req` untuk `/login`, lalu uji 10 request → 429.

**C5 — logging:** journald persistent, Nginx access log, `journalctl -u iot-dashboard`, `journalctl -u kalta-mqtt-bridge`, `journalctl -u mosquitto`, PostgreSQL log. Forward ke SO jika waktu.

---

## 9. Nmap after + verifikasi Purple Team

Dari Kali:

```bash
nmap -sS -sV -p 22,2222,80,443,1883,8883,8080,5432 \
  -oA ~/kalta-evidence/nmap_after 192.168.56.20
sudo nmap -sS -sV -p- --min-rate 1000 \
  -oA ~/kalta-evidence/nmap_after_full 192.168.56.20
```

Yang diharapkan setelah hardening:

| Port | Sebelum | Sesudah |
|---|---|---|
| 22 | terbuka | tertutup (jika A3) / key-only |
| 80 | terbuka | redirect ke 443 |
| 443 | tertutup | terbuka TLS |
| 1883 | terbuka anonim | tertutup dari lab |
| 8883 | tertutup | terbuka TLS + auth |
| 8080 | tertutup | tertutup |
| 5432 | tertutup | tertutup |

Uji ulang serangan baseline:

```bash
# MQTT anonim harus gagal
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v

# MQTT TLS tanpa kredensial harus gagal
timeout 5 mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt -t 'kaltafarm/#' -v

# Dashboard HTTP harus redirect
curl -sI http://192.168.56.20/ | head
```

Screenshot dan masukkan ke `docs/blueteam/evidence/`. Update checklist **hanya** untuk kontrol yang benar-benar terverifikasi.

---

## 10. Bukti yang harus dikumpulkan

| Kontrol | Before | After | Verifikasi |
|---|---|---|---|
| A1 | `PermitRootLogin yes` | `no` | login root gagal |
| A2 | password auth aktif | key-only | login password gagal |
| A4 | fail2ban belum ada | jail aktif | IP banned |
| B1 | `ufw inactive` | `ufw active` | nmap after |
| B2 | banyak listener | listener berkurang | `ss -tulpn` |
| B3 | paket outdated | upgrade | `apt list --upgradable` |
| B4 | login default | login default gagal | API key lama 401 |
| C1 | secret hardcoded | `.env` + gitignore | grep bersih |
| C2 | MQTT anonim | auth + ACL + validasi | publish/subscribe ditolak |
| C4 | `iot_owner` | `iot_app` | `DROP` gagal |
| C6 | HTTP/plain MQTT | HTTPS/TLS 8883 | `s_client`/`mosquitto_sub` |

Simpan dengan nama yang konsisten, mis. `A2_before_sshd.png`, `A2_after_key_login.png`, `B1_after_nmap.png`.

---

## 11. Update GitHub dan slide

1. Isi `docs/presentation-minggu9/tech_stack_declaration.md` dengan tabel asli → replika (MQTT, Firebase → PostgreSQL).
2. Update `docs/design/ip_plan.md` + `topology.png` (port 1883/8883, MQTT).
3. Update `docs/blueteam/hardening_checklist.md`: status `Selesai/Sebagian/Belum` + link bukti.
4. Update `docs/redteam/attack_plan.md`: minimal 3 skenario, termasuk MQTT topic hijack/spoofing.
5. Isi `docs/purple-team-log.md` untuk skenario yang sudah diuji.
6. Desain 8 slide dari `slides-outline.md`, ekspor PDF, letakkan di `docs/presentation-minggu9/slides.pdf`.
7. Commit dan push sebelum sesi. Lead memastikan repo publik/dosen diundang.

---

## 12. Troubleshooting cepat

| Gejala | Cek | Solusi |
|---|---|---|
| Dashboard 502 | `systemctl status iot-dashboard`; `ss -tulpn \| grep 8080` | restart service; cek `DATABASE_URL` |
| Bridge tidak menulis | `journalctl -u kalta-mqtt-bridge` | cek Mosquitto, topic, `DEVICE_ID` |
| MQTT connection refused | `ss -tulpn \| grep 1883`; `ufw status` | start Mosquitto; allow port |
| MQTT TLS error | CA/cert path; hostname | gunakan `--cafile` yang benar; SAN harus cocok |
| `psycopg2` error | `.env` URL | encode password; cek role/database |
| Setpoint 403 | role login | login owner |
| SO tidak melihat traffic | promiscuous/SPAN | aktifkan promiscuous atau PCAP import |
| Nmap tidak melihat 443 | Nginx config | `nginx -t`; cek `ss -tulpn \| grep 443` |

---

## 13. Batas etika

- Hanya VM lab `192.168.56.0/24`.
- Jangan scan/exploit sistem IoT asli, jaringan kampus, atau internet.
- DoS maksimal satu skenario, durasi ≤30 detik, dengan persetujuan.
- Data dummy; jangan memasukkan data Mitra.
- Snapshot sebelum perubahan besar; rollback jika target rusak.
