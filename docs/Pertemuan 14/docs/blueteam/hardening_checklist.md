# Hardening Checklist — Target Node Replika

**Target:** `target-server` (`192.168.50.20` pada internal network `dmz` / desain awal `192.168.56.20`)
**OS:** Ubuntu Server 24.04.5 LTS (Noble Numbat)
**Aplikasi:** Mosquitto (MQTT/MQTTS) + Python bridge + Nginx + Flask/Gunicorn + PostgreSQL 16 + dashboard KALTA FARM (PPM/TDS, suhu, pH, level, status pompa)
**Status saat ini:** **14/15 selesai (8/8 Inti · 2/2 Tambahan Risiko · 4/5 Defence in Depth · 1 N/A: A5 MFA)** — terverifikasi pada VM Target; menunggu verifikasi ulang Nmap/Hydra/MQTT Tahap 5 dari Kali Linux (`192.168.50.10`)
**Terakhir diperbarui:** 2026-11-29
**Pemilik:** Blue Team (Defender/Network)

> **Aturan bukti:** setiap kontrol wajib punya bukti **before/after** di `docs/blueteam/evidence/`. Klaim tanpa bukti tidak dihitung pada rubrik (30%).
> **Dasar pemilihan kontrol:** lihat [`control_selection.md`](control_selection.md) — metodologi NIST/CIS/OWASP + risk assessment, bukan daftar acak.

---

## 0. Rencana bertingkat

| Tingkat | Kontrol | Jumlah | Fungsi |
|---|---|---|---|
| **Inti (wajib)** | A1, A2, A4, B1, B2, B3, C1, C2 | **8** (3/3/2) | Memenuhi standar minimum panduan |
| **Tambahan risiko** | B4, C4 | **2** | Ditambahkan karena likelihood × impact tinggi |
| **Defence in depth** | A3, A5, C3, C5, C6 | **5** | Diambil jika waktu memungkinkan |
| **Total checklist** | | **15** | |

**Target eksekusi yang disarankan: 10 kontrol** = 8 inti + B4 + C4. Jika waktu sangat terbatas, selesaikan 8 inti terlebih dahulu, lalu B4 (default credential) karena itu jalan masuk paling mudah.

**Legenda status:**
- `[ ] Belum`
- `[~] Sebagian` — config berubah, bukti/verifikasi belum lengkap
- `[x] Selesai` — config + verifikasi + bukti before/after
- `[!] N/A` — tidak berlaku, wajib disertai alasan

---

## 1. Ringkasan status

| Kategori | Jumlah | Selesai | Sebagian | Belum | N/A |
|---|---:|---:|---:|---:|---:|
| A. Access & Authentication | 5 | 4 | 0 | 0 | 1 (A5) |
| B. Service & Attack Surface | 4 | 4 | 0 | 0 | 0 |
| C. Data & Application | 6 | 6 | 0 | 0 | 0 |
| **Total** | **15** | **14** | **0** | **0** | **1** |
| **Inti 8 (wajib panduan)** | **8** | **8** | **0** | **0** | **0** |
| **Tambahan risiko (B4, C4)** | **2** | **2** | **0** | **0** | **0** |

---

## 2. Kategori A — Access & Authentication

### A1 — Nonaktifkan login root langsung
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | Brute-force langsung ke `root`; tidak ada audit per-user |
| **Referensi** | CIS Ubuntu 5.2.x; NIST AC-6 |
| **Implementasi** | `PermitRootLogin no`, `PermitEmptyPasswords no`, `MaxAuthTries 4`, `X11Forwarding no` di `/etc/ssh/sshd_config.d/00-kalta-hardening.conf` & `/etc/ssh/sshd_config` |
| **Verifikasi** | `sshd -T \| grep permitrootlogin` → `no`; `ssh root@...` → `Permission denied (publickey)` (exit 255) |
| **Bukti** | 🖼️ [`A1_A2_before_sshd_20261129.png`](evidence/A1_A2_before_sshd_20261129.png) → [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) · [`A1_A2_before_sshd_config_20261129.txt`](evidence/A1_A2_before_sshd_config_20261129.txt), [`A1_A2_A3_after_sshd_config_20261129.txt`](evidence/A1_A2_A3_after_sshd_config_20261129.txt), [`A1_after_root_denied_20261129.txt`](evidence/A1_after_root_denied_20261129.txt) |

```bash
sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak.$(date +%F)
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
grep -qi '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin no' | sudo tee -a /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl restart ssh
sudo sshd -T | grep -i permitrootlogin
```

> Pastikan sudah ada user sudo non-root dan akses SSH-nya diuji **sebelum** menutup sesi.

---

### A2 — SSH key-based authentication (disable password)
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | Brute-force password (RT-02) |
| **Referensi** | CIS Ubuntu 5.2.x; NIST IA-5 |
| **Implementasi** | Kunci Ed25519 dipasang pada `/home/adminlab/.ssh/authorized_keys`; `PasswordAuthentication no`, `PubkeyAuthentication yes`, `KbdInteractiveAuthentication no` pada `00-kalta-hardening.conf`, `50-cloud-init.conf`, dan `sshd_config` |
| **Verifikasi** | Login kunci Ed25519 berhasil (`KEY_LOGIN_OK`, exit 0); login password-only ditolak (`Permission denied (publickey)`, exit 255) |
| **Bukti** | 🖼️ [`A1_A2_before_sshd_20261129.png`](evidence/A1_A2_before_sshd_20261129.png) → [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) · [`A1_A2_before_sshd_config_20261129.txt`](evidence/A1_A2_before_sshd_config_20261129.txt), [`A1_A2_A3_after_sshd_config_20261129.txt`](evidence/A1_A2_A3_after_sshd_config_20261129.txt), [`A2_after_key_vs_password_20261129.txt`](evidence/A2_after_key_vs_password_20261129.txt) |

```bash
# Dari workstation admin — buat key khusus lab
ssh-keygen -t ed25519 -a 100 -f ~/.ssh/iot_lab -C "blue-team@lab"
ssh-copy-id -i ~/.ssh/iot_lab.pub blueadmin@192.168.56.20

# Di target
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?KbdInteractiveAuthentication.*/KbdInteractiveAuthentication no/' /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl reload ssh

# Uji dari sesi BARU
ssh -i ~/.ssh/iot_lab blueadmin@192.168.56.20
ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no blueadmin@192.168.56.20
```

> Jangan menonaktifkan password sebelum key terbukti bisa login. Siapkan konsol hypervisor sebagai jalan darurat.

---

### A3 — Ganti port default SSH + batasi source
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P2 — defence in depth |
| **Ancaman** | Noise scan/brute-force ke port 22 |
| **Referensi** | CIS Ubuntu 5.2.x; NIST AC-17 |
| **Implementasi** | `Port 2222`; UFW whitelist `2222/tcp` hanya dari `192.168.50.0/24` (dmz) dan `10.0.4.2` (NAT mgmt) |
| **Verifikasi** | `ss -tulpn \| grep sshd` → `:2222`; Nmap before (22 terbuka) vs after (22 tertutup, 2222 terbuka) |
| **Bukti** | 🖼️ [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) · [`00_friend_nmap_before_20261025.txt`](evidence/00_friend_nmap_before_20261025.txt), [`00_friend_nmap_after_20261025.txt`](evidence/00_friend_nmap_after_20261025.txt), [`A1_A2_A3_after_sshd_config_20261129.txt`](evidence/A1_A2_A3_after_sshd_config_20261129.txt) |

```bash
sudo sed -i 's/^#\?Port .*/Port 2222/' /etc/ssh/sshd_config
grep -qi '^Port ' /etc/ssh/sshd_config || echo 'Port 2222' | sudo tee -a /etc/ssh/sshd_config
sudo sshd -t && sudo systemctl restart ssh
sudo ss -tulpn | grep sshd
# Update UFW & fail2ban ke port 2222
```

> Ganti port **bukan** kontrol kriptografis. Jelaskan bahwa ini hanya mengurangi noise; kontrol utama tetap A2 + A4 + B1.

---

### A4 — fail2ban untuk SSH
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | Brute-force berulang tidak diblokir otomatis |
| **Referensi** | NIST AC-7; CIS Ubuntu |
| **Implementasi** | `/etc/fail2ban/jail.local` untuk `sshd`, `port = 2222`, `mode = aggressive`, `journalmatch = _SYSTEMD_UNIT=ssh.service + _COMM=sshd`, `maxretry = 3`, `findtime = 300`, `bantime = 600`, `banaction = nftables` |
| **Verifikasi** | `fail2ban-client status sshd` aktif; log historis menunjukkan IP attacker `192.168.50.10` diblokir otomatis (`NOTICE [sshd] Ban 192.168.50.10`); siap verifikasi ulang Tahap 5 |
| **Bukti** | 🖼️ [`A4_before_fail2ban_20261129.png`](evidence/A4_before_fail2ban_20261129.png) → [`A4_after_fail2ban_20261129.png`](evidence/A4_after_fail2ban_20261129.png), [`RT02_deteksi_ssh_fail2ban_20261113.png`](evidence/RT02_deteksi_ssh_fail2ban_20261113.png) · [`A4_before_fail2ban_20261129.txt`](evidence/A4_before_fail2ban_20261129.txt), [`A4_after_fail2ban_20261129.txt`](evidence/A4_after_fail2ban_20261129.txt), [`RT02_deteksi_ssh_fail2ban_20261113.txt`](evidence/RT02_deteksi_ssh_fail2ban_20261113.txt) |

```bash
sudo apt update && sudo apt install -y fail2ban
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

> A3 opsional: jika SSH sudah dipindah ke 2222, ganti `port = 22` menjadi `port = 2222`.

Uji dari Attacker:
```bash
for i in $(seq 1 6); do
  ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no \
      wrong@192.168.56.20 -p 22
done
sudo fail2ban-client status sshd   # di target: lihat Banned IP list
```

---

### A5 — MFA / lapisan auth tambahan pada dashboard
| Field | Isi |
|---|---|
| **Status** | `[!] N/A` — MFA/TOTP belum diimplementasikan pada tahap ini; mitigasi berlapis aktif = password acak kuat (B4) + CSRF token + rate limit HTTP 429 (C3) + cookie `Secure`/`HttpOnly`/`SameSite=Lax` + HTTPS TLS 1.2/1.3 (C6) |
| **Prioritas** | P2 — defence in depth |
| **Ancaman** | Session theft / password bocor (RT-02/RT-04) |
| **Referensi** | NIST IA-2; OWASP ASVS V2 |
| **Implementasi** | TOTP (`pyotp`) pada login Flask **atau** OAuth/SSO; jika tidak, IP allowlist + password kuat |
| **Verifikasi** | Login tanpa kode TOTP ditolak |
| **Bukti** | `A5_totp_config.png`, `A5_login_without_otp_denied.png` |

Karena dashboard adalah aplikasi Flask sendiri, MFA bisa ditambahkan:

```bash
pip install pyotp
```

```python
# contoh kerangka — jangan commit secret TOTP ke repo
import pyotp

totp = pyotp.TOTP(user.totp_secret)
if not totp.verify(request.form["otp"], valid_window=1):
    abort(401)
```

Jika belum sempat: tandai `[!] N/A` dengan alasan "MFA belum diimplementasikan; mitigasi sementara = password kuat + rate limit + session cookie Secure/HttpOnly". Jangan klaim MFA jika hanya mengganti password.

---

## 3. Kategori B — Service & Attack Surface

### B1 — Firewall UFW: default deny + whitelist port
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | Port DB/API/dashboard/MQTT terekspos; lateral movement |
| **Referensi** | NIST SC-7; CIS Ubuntu |
| **Implementasi** | Default deny incoming & routed, allow outgoing; whitelist pada `enp0s3` (`192.168.50.0/24`) hanya `2222/tcp`, `80/tcp`, `443/tcp`, `8883/tcp` (+ `2222/tcp` pada `enp0s9` dari `10.0.4.2` untuk NAT mgmt); `1883`, `3306`, `5432`, `8080`, `22` tertutup |
| **Verifikasi** | `ufw status verbose/numbered` aktif; aturan over-permissive lama (`Anywhere ALLOW IN 192.168.50.0/24` dan `1883/tcp`) telah dihapus; verifikasi Nmap ulang Tahap 5 dari Kali disiapkan |
| **Bukti** | 🖼️ [`B1_before_ufw_20261129.png`](evidence/B1_before_ufw_20261129.png) → [`B1_after_ufw_20261129.png`](evidence/B1_after_ufw_20261129.png), [`RT01_deteksi_ufw_log_20261113.png`](evidence/RT01_deteksi_ufw_log_20261113.png) · [`B1_before_ufw_20261129.txt`](evidence/B1_before_ufw_20261129.txt), [`B1_after_ufw_status_20261129.txt`](evidence/B1_after_ufw_status_20261129.txt), [`00_friend_target_audit_20261129.txt`](evidence/00_friend_target_audit_20261129.txt) |

```bash
sudo apt install -y ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw default deny routed

# PENTING: izinkan SSH SEBELUM enable.
# Jika A3 belum dikerjakan, port 22 masih dipakai. Jangan hanya membuka 2222.
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
# Jika A3 sudah dikerjakan, buka 2222 dan tutup 22:
# sudo ufw allow from 192.168.56.0/24 to any port 2222 proto tcp
# sudo ufw delete allow from 192.168.56.0/24 to any port 22 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 80 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 443 proto tcp
# 1883 masih plaintext untuk baseline/C2; hapus setelah C6 (TLS 8883)
sudo ufw allow from 192.168.56.0/24 to any port 1883 proto tcp
sudo ufw allow from 192.168.56.0/24 to any port 8883 proto tcp
# 1883 hanya untuk baseline; setelah TLS, jangan buka ke lab.

sudo ufw --force enable
sudo ufw status numbered
```

Pastikan service internal bind ke localhost:
```bash
sudo ss -tulpn
# Flask/Gunicorn : 127.0.0.1:8080 (bukan 0.0.0.0)
# PostgreSQL    : listen_addresses = 'localhost' (postgresql.conf)
# Mosquitto     : 1883 hanya 127.0.0.1 setelah hardened; 8883 untuk lab
# Nginx         : 0.0.0.0:80, 0.0.0.0:443
```

**Yang tidak boleh terbuka dari attacker:** `1883` (MQTT plaintext), `8080` (Flask), `5432` (PostgreSQL). Tidak ada aturan UFW untuk ketiganya setelah hardening.

---

### B2 — Nonaktifkan service/port yang tidak dipakai
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P1 — inti |
| **Ancaman** | Permukaan serang melebar (web server ganda, DB engine tak terpakai, discovery) |
| **Referensi** | CIS Ubuntu 2.x |
| **Implementasi** | Menonaktifkan `apache2` (yang sebelumnya memblokir port 80 dari Nginx), `mysql` (menghapus listener `127.0.0.1:3306` & `33060`), serta `ModemManager`; `avahi-daemon`, `cups`, `bluetooth`, `rpcbind` tidak terpasang |
| **Verifikasi** | `ss -tulpn` sebelum vs sesudah: `apache2` dan `mysqld` hilang, `nginx` aktif; hanya service replika yang berjalan (`ssh`, `nginx`, `postgresql`, `mosquitto`, `iot-dashboard`, `kalta-mqtt-bridge`, `fail2ban`, `rsyslog`) |
| **Bukti** | 🖼️ [`B2_before_services_ss_20261129.png`](evidence/B2_before_services_ss_20261129.png) → [`B2_after_services_ss_20261129.png`](evidence/B2_after_services_ss_20261129.png) · [`B2_before_ss_services_20261129.txt`](evidence/B2_before_ss_services_20261129.txt), [`B2_after_ss_services_20261129.txt`](evidence/B2_after_ss_services_20261129.txt) |

```bash
sudo systemctl disable --now avahi-daemon cups cups-browsed bluetooth rpcbind 2>/dev/null || true
sudo ss -tulpn
sudo systemctl list-unit-files --state=enabled
```

> Jangan mematikan: `ssh`, `nginx`, `postgresql`, `mosquitto`, `iot-dashboard`, `kalta-mqtt-bridge`. Catat service yang tersisa dan alasannya.

---

### B3 — Patch OS & paket + unattended-upgrades
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | CVE known pada Nginx/OpenSSH/PostgreSQL/Python/systemd |
| **Referensi** | NIST SI-2; CIS Ubuntu 1.x |
| **Implementasi** | `apt full-upgrade` memutakhirkan 15 paket tertunda (`systemd`, `libsqlite3-0`, `snapd`, `udev`, `distro-info`, dll.) pada Ubuntu 24.04.5 LTS (`6.8.0-151-generic`); `unattended-upgrades` & `/etc/apt/apt.conf.d/20auto-upgrades` aktif |
| **Verifikasi** | `apt list --upgradable` kosong (0 paket); `unattended-upgrade --dry-run -d` mengembalikan 0 pending upgrades |
| **Bukti** | 🖼️ [`B3_before_apt_20261129.png`](evidence/B3_before_apt_20261129.png) → [`B3_after_apt_patch_20261129.png`](evidence/B3_after_apt_patch_20261129.png) · [`B3_before_apt_20261129.txt`](evidence/B3_before_apt_20261129.txt), [`B3_after_apt_20261129.txt`](evidence/B3_after_apt_20261129.txt) |

```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
sudo unattended-upgrade --dry-run -d
sudo reboot
```

Catat versi sebelum/sesudah:
```bash
uname -a
dpkg -l | grep -E 'openssh-server|nginx|postgresql|python3' | awk '{print $2, $3}'
```

---

### B4 — Hapus kredensial default
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — **tambahan risiko** (tidak masuk 8 inti, tetapi wajib diprioritaskan) |
| **Ancaman** | `admin/admin123`, `petani/petani123`, `postgres/postgres`, API key `change-me` → akses langsung; MQTT anonim ditangani di C2 |
| **Referensi** | NIST AC-2; OWASP A05/A07 |
| **Implementasi** | Password `admin` & `petani` dirotasi ke hex acak kuat via `flask set-password`; password PostgreSQL `iot_owner` & `iot_app` dirotasi; `DEVICE_API_KEY` & `SECRET_KEY` dirotasi; password plaintext dihapus dari `/etc/iot-dashboard.env` dan disimpan khusus di `/root/kalta-secrets.env` (`chmod 600`) |
| **Verifikasi** | Login `admin/admin123` & `petani/petani123` gagal (`Username atau password salah.`); login baru berhasil (`302 /dashboard`); API key lama → `401 UNAUTHORIZED`; API key baru → `201 CREATED`; `pg_hba.conf` memakai `scram-sha-256`/`peer` |
| **Bukti** | 🖼️ [`B4_before_default_login_20261129.png`](evidence/B4_before_default_login_20261129.png) → [`B4_after_default_denied_20261129.png`](evidence/B4_after_default_denied_20261129.png) & [`B4_after_web_login_denied_20261129.png`](evidence/B4_after_web_login_denied_20261129.png) · [`B4_before_default_creds_20261129.txt`](evidence/B4_before_default_creds_20261129.txt), [`B4_after_default_denied_20261129.txt`](evidence/B4_after_default_denied_20261129.txt) |

**Dashboard:**
```bash
# /etc/iot-dashboard.env hanya bisa dibaca root:iotapp.
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password admin'
sudo bash -c 'cd /opt/iot-dashboard && set -a && . /etc/iot-dashboard.env && set +a && ./venv/bin/flask --app app set-password petani'
# masukkan password baru saat diminta
```

> Jalankan B4 **sebelum C4**. Jika C4 sudah aktif dan `.env` memakai `iot_app`, `set-password` tidak punya izin `UPDATE users`; sementara gunakan `DATABASE_URL` `iot_owner` untuk langkah ini, lalu kembalikan ke `iot_app`.

**MQTT anonim (bukti C2, bukan B4):**

```bash
# Baseline: allow_anonymous true -> setelah C2: false + password_file + ACL
grep -R "allow_anonymous" /etc/mosquitto/conf.d/
sudo systemctl restart mosquitto
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v   # harus ditolak
```

**PostgreSQL:**
```bash
sudo -u postgres psql -c "ALTER ROLE iot_owner WITH PASSWORD 'GANTI-PASSWORD-OWNER';"
# Jika role iot_app belum dibuat, lewati baris ini.
sudo -u postgres psql -c "ALTER ROLE iot_app WITH PASSWORD 'GANTI-PASSWORD-APP';"
sudo grep -vE '^\s*#|^\s*$' /etc/postgresql/*/main/pg_hba.conf
# pastikan metode scram-sha-256, bukan trust

# Samakan URL runtime dengan password baru (baseline = iot_owner).
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_owner:GANTI-PASSWORD-OWNER@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge
```

> Jika C4 sudah aktif, gunakan URL `iot_app` dengan password barunya; jika manual, ubah juga `.env`.

**API key device:**
```bash
NEW_KEY=$(openssl rand -hex 24)
sudo sed -i "s/^DEVICE_API_KEY=.*/DEVICE_API_KEY=$NEW_KEY/" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard
# update simulator / .env attacker dengan key baru
```

**Hapus akun default yang tidak dipakai:**
```bash
sudo -u postgres psql -c "\du"
# drop role yang tidak perlu, setelah yakin tidak dipakai
```

---

## 4. Kategori C — Data & Application

### C1 — Secrets tidak hardcoded (env var)
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | Kredensial bocor lewat repo/log; sulit dirotasi |
| **Referensi** | OWASP ASVS V6; NIST SC-12 |
| **Implementasi** | `/etc/iot-dashboard.env` (`640 root:iotapp`, tanpa password dashboard plaintext), `/root/kalta-secrets.env` (`600 root:root`), `/opt/iot-dashboard` diperketat dari `777/666` menjadi `750/640 root:iotapp`, `.gitignore` mengabaikan `replica/.env` |
| **Verifikasi** | `git check-ignore -v replica/.env` → diabaikan `.gitignore`; scan hardcoded secret di `/opt/iot-dashboard/*.py` & `replica/*.py` bersih; tidak ada live `.env` ter-track di git |
| **Bukti** | 🖼️ [`C1_before_secrets_perms_20261129.png`](evidence/C1_before_secrets_perms_20261129.png) → [`C1_after_secrets_perms_20261129.png`](evidence/C1_after_secrets_perms_20261129.png) · [`C1_before_secrets_perms_20261129.txt`](evidence/C1_before_secrets_perms_20261129.txt), [`C1_after_secrets_perms_20261129.txt`](evidence/C1_after_secrets_perms_20261129.txt), [`C1_after_repo_gitignore_20261129.txt`](evidence/C1_after_repo_gitignore_20261129.txt) |

```bash
# Runtime memakai /etc, jangan menimpa .env dengan hanya dua variabel.
sudo chmod 640 /etc/iot-dashboard.env
sudo chown root:iotapp /etc/iot-dashboard.env
sudo sed -i "s#^SECRET_KEY=.*#SECRET_KEY=$(openssl rand -hex 32)#" /etc/iot-dashboard.env
sudo sed -i "s#^DEVICE_API_KEY=.*#DEVICE_API_KEY=$(openssl rand -hex 24)#" /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard

# Di root repo aplikasi
git check-ignore -v replica/.env || true
grep -RInE "(password|secret|token|api_key)[[:space:]]*=[[:space:]]*[\"']" --include='*.py' --include='*.js' replica \
  | grep -v '.env' | grep -v node_modules | grep -v venv || true
```

> Jika secret pernah ter-commit, **rotasi** secret dan bersihkan history (BFG/filter-repo). Menghapus file saja tidak cukup.

---

### C2 — Validasi input, otorisasi API/dashboard, dan MQTT ACL
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — inti |
| **Ancaman** | SQLi, XSS, IDOR/BOLA, MQTT topic hijack, telemetry spoofing (RT-03) |
| **Referensi** | OWASP ASVS V4/V5; NIST SI-10; NIST AC-3 |
| **Implementasi** | SQLAlchemy ORM; validasi schema & range di `app.py` & `mqtt_bridge.py`; cek role owner/petani; Jinja autoescape; Mosquitto `allow_anonymous false` + `/etc/mosquitto/passwd` (3 user terpisah: `kalta-bridge`, `kalta-device-01`, `kalta-dashboard`) + `/etc/mosquitto/aclfile` per-device |
| **Verifikasi** | MQTT anonim ditolak (`not authorised`, exit 5); `kalta-device-01` bisa publish topic sendiri (ingested=4) namun ditolak ACL pada `kaltafarm/kaltafarm-02/telemetry` (`Denied PUBLISH`); nilai ekstrem (`ppm=9999/ph=99/suhu=99/level=999`) ditolak bridge (`inserted=0`); SQLi gagal; XSS tidak terefleksi; API tanpa key `401`; out-of-range `422`; petani setpoint `403` |
| **Bukti** | 🖼️ [`C2_before_mqtt_anon_20261129.png`](evidence/C2_before_mqtt_anon_20261129.png) → [`C2_after_mqtt_acl_20261129.png`](evidence/C2_after_mqtt_acl_20261129.png) & [`C2_after_web_api_validation_20261129.png`](evidence/C2_after_web_api_validation_20261129.png), [`RT03_deteksi_mosquitto_log_20261114.png`](evidence/RT03_deteksi_mosquitto_log_20261114.png) · [`C2_before_mqtt_anon_20261129.txt`](evidence/C2_before_mqtt_anon_20261129.txt), [`C2_after_validation_acl_20261129.txt`](evidence/C2_after_validation_acl_20261129.txt), [`RT03_deteksi_mosquitto_log_20261114.txt`](evidence/RT03_deteksi_mosquitto_log_20261114.txt) |

**Validasi telemetry HTTP fallback (sudah ada di `replica/app.py`):**
```python
node = Node.query.filter_by(code=node_code).first()
if not node:
    return jsonify({"error": "unknown_node"}), 404

value = float(payload.get("value"))
low, high = TELEMETRY_RANGES[node.metric]
if not (low <= value <= high):
    return jsonify({"error": "value_out_of_range"}), 422
```

**Validasi MQTT (sudah ada di `replica/mqtt_bridge.py`):**
```python
device_id = str(payload.get("device_id", DEVICE_ID)).strip()
if device_id != DEVICE_ID:
    LOG.warning("rejected unknown device_id=%r", device_id)
    return

for metric, node_code in METRIC_TO_NODE.items():
    value = float(payload[metric])
    low, high = TELEMETRY_RANGES[metric]
    if not (low <= value <= high):
        rejected.append(f"{metric}={value:g}_out_of_range")
        continue
```

**MQTT ACL (setelah C2, sebelum TLS):**
```bash
sudo mosquitto_passwd -c /etc/mosquitto/passwd kalta-bridge
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-device-01
sudo mosquitto_passwd /etc/mosquitto/passwd kalta-dashboard
sudo cp replica/mosquitto/aclfile.example /etc/mosquitto/aclfile
sudo cp replica/mosquitto/kalta-auth.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
```

Beri kredensial bridge lalu restart:
```bash
sudo sed -i 's/^MQTT_USERNAME=.*/MQTT_USERNAME=kalta-bridge/' /etc/iot-dashboard.env
sudo sed -i 's/^MQTT_PASSWORD=.*/MQTT_PASSWORD=GANTI-PASSWORD-BRIDGE/' /etc/iot-dashboard.env
sudo systemctl restart kalta-mqtt-bridge
```
> C6 nanti mengganti `kalta-auth.conf` dengan `kalta-hardened.conf` (8883/TLS).

**Aturan:**
- Gunakan ORM/parameterized query. Jangan pernah:
  ```python
  # SALAH
  db.session.execute(f"SELECT * FROM readings WHERE node='{node_code}'")
  ```
- Validasi tipe, panjang, dan range; tolak field tak dikenal.
- Jinja autoescape aktif; jangan memakai `|safe` untuk input pengguna.
- Endpoint dashboard wajib session login; endpoint device (fallback HTTP) wajib API key.
- MQTT: `allow_anonymous false`, password_file, ACL per user/device; device hanya publish topic miliknya.
- Untuk produksi: API key/token **per device**, bukan satu key global; rotasi berkala.
- Tambahkan role check: hanya `owner` yang boleh mengubah setpoint; `petani` read-only.

**Catatan:** pada urutan ini C6 (TLS) belum dijalankan, jadi gunakan `http://192.168.56.20`. Setelah C6, ulangi uji yang sama dengan `https://` untuk membuktikan kontrol tetap bekerja.

**Uji SQLi login (harus gagal):**
```bash
CSRF=$(curl -s -c /tmp/c.txt http://192.168.56.20/login | grep -oP 'name="_csrf" value="\K[^"]+')
curl -s -b /tmp/c.txt -c /tmp/c.txt -X POST http://192.168.56.20/login \
  --data-urlencode "username=' OR '1'='1" \
  --data-urlencode "password=x" \
  --data-urlencode "_csrf=$CSRF" -i
```

**Uji XSS (harus ter-escape):**
```bash
curl -s http://192.168.56.20/login --data-urlencode 'username=<script>alert(1)</script>' | grep -F '<script>alert(1)</script>' && echo "RAW XSS!" || echo "escaped/not reflected"
```

**Uji telemetry tanpa API key (harus 401):**
```bash
curl -s -X POST http://192.168.56.20/api/v1/telemetry \
  -H 'Content-Type: application/json' \
  -d '{"node_code":"node-ppm","value":650}'
```

**Uji MQTT anonim (harus ditolak):**
```bash
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v
```

**Uji ACL device (topic sendiri boleh, topic lain ditolak):**
```bash
mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-01/telemetry \
  -m '{"device_id":"kaltafarm-01","ppm":700,"ph":6.5,"suhu":27}'

mosquitto_pub -h 192.168.56.20 -p 1883 \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-02/telemetry -m '{}'
# harus ditolak / tidak terkirim
```

**Uji role setpoint (petani harus 403):**
```bash
curl -s -b petani-cookies.txt -X POST http://192.168.56.20/api/v1/setpoints \
  -H 'Content-Type: application/json' -d '{"ppm_target":800}'
```

---

### C3 — Rate limit endpoint login
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P1 — defence in depth |
| **Ancaman** | Brute-force dashboard (RT-02) |
| **Referensi** | NIST AC-7; OWASP A07 |
| **Implementasi** | Nginx `limit_req_zone login_limit rate=5r/m` + `burst=3 nodelay` + `limit_req_status 429` pada `/login` (dan `api_limit 30r/s` pada `/api/v1/telemetry`) di `/etc/nginx/sites-available/iot-dashboard` |
| **Verifikasi** | Burst 10 request HTTPS ke `/login` → request 1 `HTTP 200`, request 2–10 `HTTP 429`; tercatat di `/var/log/nginx/iot_error.log` (`limiting requests`) |
| **Bukti** | 🖼️ [`C3_before_no_ratelimit_20261129.png`](evidence/C3_before_no_ratelimit_20261129.png) → [`C3_after_ratelimit_429_20261129.png`](evidence/C3_after_ratelimit_429_20261129.png) · [`C3_before_no_ratelimit_20261129.txt`](evidence/C3_before_no_ratelimit_20261129.txt), [`C3_after_nginx_ratelimit_429_20261129.txt`](evidence/C3_after_nginx_ratelimit_429_20261129.txt) |

```nginx
limit_req_zone $binary_remote_addr zone=login_limit:10m rate=5r/m;

location = /login {
    limit_req zone=login_limit burst=3 nodelay;
    proxy_pass http://127.0.0.1:8080;
}
```

```bash
sudo nginx -t && sudo systemctl reload nginx
for i in $(seq 1 10); do
  curl -sk -o /dev/null -w "%{http_code}\n" https://192.168.56.20/login
done
```

---

### C4 — Least privilege pada user database
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P0 — **tambahan risiko** |
| **Ancaman** | SQLi/credential theft memberi akses penuh (DROP, baca semua tabel) |
| **Referensi** | NIST AC-6; CIS PostgreSQL |
| **Implementasi** | `REVOKE ALL ON DATABASE iotdb FROM PUBLIC` & `REVOKE CREATE ON SCHEMA public FROM PUBLIC`; runtime `DATABASE_URL` dialihkan dari `iot_owner` ke `iot_app` (`SELECT/INSERT readings`, `SELECT nodes/users/setpoints`, `UPDATE setpoints`, `SELECT/INSERT/UPDATE device_state`); role read-only `dashboard_ro` (`SELECT` saja) ditambahkan |
| **Verifikasi** | `DROP TABLE readings` sebagai `iot_app` → `ERROR: must be owner of table readings`; `UPDATE users` → `ERROR: permission denied for table users`; `SELECT count(*)` berhasil (390 baris); `iot-dashboard` & `kalta-mqtt-bridge` tetap aktif (`/health` 200 OK) |
| **Bukti** | 🖼️ [`C4_before_db_roles_20261129.png`](evidence/C4_before_db_roles_20261129.png) → [`C4_after_db_least_privilege_20261129.png`](evidence/C4_after_db_least_privilege_20261129.png) · [`C4_before_db_roles_20261129.txt`](evidence/C4_before_db_roles_20261129.txt), [`C4_after_db_least_privilege_20261129.txt`](evidence/C4_after_db_least_privilege_20261129.txt) |

```sql
-- Jalankan sebagai postgres. Jika role sudah dibuat saat deployment (§4.5), lewati CREATE ROLE.
REVOKE ALL ON DATABASE iotdb FROM PUBLIC;

CREATE ROLE iot_app LOGIN PASSWORD 'GANTI-PASSWORD-APP';
GRANT CONNECT ON DATABASE iotdb TO iot_app;
GRANT USAGE ON SCHEMA public TO iot_app;
GRANT SELECT, INSERT ON readings TO iot_app;
GRANT SELECT ON nodes, users, setpoints TO iot_app;
GRANT UPDATE ON setpoints TO iot_app;
GRANT SELECT, INSERT, UPDATE ON device_state TO iot_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO iot_app;

CREATE ROLE dashboard_ro LOGIN PASSWORD 'GANTI-PASSWORD-RO';
GRANT CONNECT ON DATABASE iotdb TO dashboard_ro;
GRANT USAGE ON SCHEMA public TO dashboard_ro;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO dashboard_ro;
```

```bash
# Ganti runtime dari iot_owner ke iot_app (baseline sengaja owner; C4 mempersempit)
sudo sed -i 's#^DATABASE_URL=.*#DATABASE_URL=postgresql+psycopg2://iot_app:GANTI-PASSWORD-APP@127.0.0.1:5432/iotdb#' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard kalta-mqtt-bridge

# Uji
psql "postgresql://iot_app:GANTI-PASSWORD-APP@127.0.0.1/iotdb" -c "DROP TABLE readings;"   # harus gagal
psql "postgresql://iot_app:GANTI-PASSWORD-APP@127.0.0.1/iotdb" -c "SELECT count(*) FROM readings;"
```

> Aplikasi Flask memakai `iot_app` (bukan `iot_owner`) di `/etc/iot-dashboard.env` setelah C4. `iot_owner` hanya dipakai saat seed/migrasi. Jika menjalankan Gunicorn manual, ubah juga `/opt/iot-dashboard/.env`.

---

### C5 — Logging aktivitas mencurigakan
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` *(logging lokal persisten penuh; forwarding syslog ke Security Onion belum dijalankan karena VM SO tidak aktif pada host 2-VM ini — dicatat jujur sebagai limitasi)* |
| **Prioritas** | P1 — defence in depth |
| **Ancaman** | Serangan tidak terlihat; tidak ada bukti forensik |
| **Referensi** | NIST AU-2/AU-12; OWASP A09 |
| **Implementasi** | `Storage=persistent` di `/etc/systemd/journald.conf`; PostgreSQL `log_connections=on`, `log_disconnections=on`, `log_min_duration_statement=500ms`; log Nginx (`iot_access.log`/`iot_error.log`), Gunicorn, `kalta-mqtt-bridge`, Mosquitto (`log_type all`, timestamp ISO), UFW, `fail2ban`, dan `rsyslog` aktif |
| **Verifikasi** | `logger "SOC-TEST-KALTA-..."` tercatat di `journalctl`; request 401/403/422/429 & reject MQTT/bridge tampil di log masing-masing service |
| **Bukti** | 🖼️ [`C5_before_logging_20261129.png`](evidence/C5_before_logging_20261129.png) → [`C5_after_logging_20261129.png`](evidence/C5_after_logging_20261129.png) · [`C5_before_logging_20261129.txt`](evidence/C5_before_logging_20261129.txt), [`C5_after_logging_20261129.txt`](evidence/C5_after_logging_20261129.txt) |

```bash
# journald persistent
sudo sed -i 's/^#\?Storage=.*/Storage=persistent/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald

# PostgreSQL: log koneksi & query lambat
sudo -u postgres psql <<'SQL'
ALTER SYSTEM SET log_connections = on;
ALTER SYSTEM SET log_disconnections = on;
ALTER SYSTEM SET log_min_duration_statement = 500;
SELECT pg_reload_conf();
SQL

# Forward ke Security Onion (sesuaikan input SO)
sudo apt install -y rsyslog
echo '*.* @@192.168.56.30:5514' | sudo tee /etc/rsyslog.d/50-soc.conf
sudo systemctl restart rsyslog

# Tes
logger "SOC-TEST from iot-target $(date -Is)"
journalctl -n 5 --no-pager
```

Log yang harus terlihat:
- `journalctl -u ssh` — login gagal/berhasil.
- `journalctl -u iot-dashboard` — startup, login, setpoint, telemetry HTTP.
- `journalctl -u kalta-mqtt-bridge` — telemetry MQTT, nilai ditolak, setpoint publish.
- `journalctl -u mosquitto` — koneksi, publish/subscribe, auth failure.
- `/var/log/nginx/iot_access.log` — request `/login`, `/api/v1/*`, status 401/429.
- PostgreSQL log — koneksi gagal, query lambat.

---

### C6 — TLS untuk dashboard/API dan MQTT
| Field | Isi |
|---|---|
| **Status** | `[x] Selesai` |
| **Prioritas** | P2 — defence in depth (mitigasi RT-04) |
| **Ancaman** | Sniffing HTTP/MQTT menangkap session cookie, kredensial, dan payload sensor |
| **Referensi** | NIST SC-8; OWASP ASVS V9 |
| **Implementasi** | Lab CA (`KALTA FARM Lab CA`) + sertifikat SAN (`192.168.50.20`, `192.168.56.20`, `127.0.0.1`, `iot-target.lab`, `target-server`); Nginx HTTPS `:443` (TLSv1.2/1.3, `server_tokens off`, security headers) + redirect `:80 → 301 https://`; `COOKIE_SECURE=1`; Mosquitto `:8883` TLS (`0.0.0.0`) & `:1883` plaintext dikunci ke `127.0.0.1` |
| **Verifikasi** | `openssl s_client` port `443` & `8883` → `TLSv1.3`, `Verify return code: 0 (ok)`; HTTP `:80` → `301 Moved Permanently`; `ss -lntp` membuktikan `1883` hanya `127.0.0.1`, `8883` & `443` di `0.0.0.0`; cookie memakai flag `Secure; HttpOnly; SameSite=Lax` |
| **Bukti** | 🖼️ [`C6_before_plaintext_20261129.png`](evidence/C6_before_plaintext_20261129.png) → [`C6_after_tls_https_mqtts_20261129.png`](evidence/C6_after_tls_https_mqtts_20261129.png) & [`C6_after_dashboard_https_live_20261129.png`](evidence/C6_after_dashboard_https_live_20261129.png) · [`C6_before_plaintext_20261129.txt`](evidence/C6_before_plaintext_20261129.txt), [`C6_after_tls_https_mqtts_20261129.txt`](evidence/C6_after_tls_https_mqtts_20261129.txt) |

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

# Set COOKIE_SECURE=1 di /etc/iot-dashboard.env, restart service
sudo sed -i 's/^COOKIE_SECURE=.*/COOKIE_SECURE=1/' /etc/iot-dashboard.env
sudo systemctl restart iot-dashboard

openssl s_client -connect 192.168.56.20:443 -servername iot-target.lab </dev/null
curl -sk -I https://192.168.56.20/health
curl -sI http://192.168.56.20/ | grep -i location
```

**MQTT TLS 8883:**

```bash
# Buat CA + server cert (lihat docs/lab-setup/README.md §8.12)
sudo cp /opt/iot-dashboard/mosquitto/kalta-hardened.conf /etc/mosquitto/conf.d/kalta.conf
sudo systemctl restart mosquitto
sudo systemctl restart kalta-mqtt-bridge

# Dari attacker, salin ca.crt lalu uji
mosquitto_sub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-dashboard -P '...' -t 'kaltafarm/#' -v

# Port plaintext harus tertutup dari attacker
sudo ufw delete allow from 192.168.56.0/24 to any port 1883 proto tcp || true
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v
```

> TLS melindungi kerahasiaan data, tetapi ARP spoofing tetap mungkin terjadi. Untuk Layer 2, jelaskan opsi DAI/port security (tidak selalu tersedia di hypervisor) dan deteksi via Zeek/arpwatch.

---

## 5. Urutan eksekusi yang aman

| Urutan | Aksi | Kontrol | Cegah lockout |
|---|---|---|---|
| 0 | Snapshot VM `baseline-clean` | — | ✅ |
| 1 | Buat user sudo non-root + SSH key, uji login | A2 (persiapan) | ✅ |
| 2 | Nonaktifkan root login | A1 | |
| 3 | Ganti port SSH (opsional) | A3 | Uji sesi baru |
| 4 | Nonaktifkan password auth | A2 | Sesi lama tetap terbuka |
| 5 | fail2ban | A4 | |
| 6 | Aktifkan UFW (allow SSH dulu) | B1 | ✅ |
| 7 | Patch + reboot | B3 | Snapshot |
| 8 | Disable service tidak perlu | B2 | |
| 9 | Ganti password default + API key | B4 | Catat password baru |
| 10 | Secrets ke env | C1 | |
| 11 | Validasi input & otorisasi | C2 | Uji app |
| 12 | Least privilege DB | C4 | Uji user app |
| 13 | Rate limit login | C3 | |
| 14 | Logging + forward | C5 | |
| 15 | TLS + cookie Secure | C6 | Uji client |

**Estimasi:** 5–7 jam jika replika sudah berjalan; 1–2 hari jika membangun replika dari nol.

---

## 6. Matriks bukti

> Lihat galeri preview visual seluruh **30 screenshot autentik `.png`** (28 konsol Ubuntu asli via `VBoxManage screenshotpng` + 2 browser Chrome HTTPS live) pada [`docs/blueteam/evidence/README.md`](evidence/README.md).

| ID | Screenshot BEFORE (`.png`) | Screenshot AFTER / Deteksi (`.png`) | Bukti mentah before / after (`.txt`) | Status |
|---|---|---|---|---|
| A1 | [`A1_A2_before_sshd_20261129.png`](evidence/A1_A2_before_sshd_20261129.png) | [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) | [`A1_A2_before_sshd_config_20261129.txt`](evidence/A1_A2_before_sshd_config_20261129.txt) · [`A1_A2_A3_after_sshd_config_20261129.txt`](evidence/A1_A2_A3_after_sshd_config_20261129.txt), [`A1_after_root_denied_20261129.txt`](evidence/A1_after_root_denied_20261129.txt) | ✅ |
| A2 | [`A1_A2_before_sshd_20261129.png`](evidence/A1_A2_before_sshd_20261129.png) | [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) | [`A1_A2_before_sshd_config_20261129.txt`](evidence/A1_A2_before_sshd_config_20261129.txt) · [`A2_after_key_vs_password_20261129.txt`](evidence/A2_after_key_vs_password_20261129.txt) | ✅ |
| A3 | *(Nmap port 22 pada `.txt`)* | [`A1_A2_A3_after_sshd_20261129.png`](evidence/A1_A2_A3_after_sshd_20261129.png) | [`00_friend_nmap_before_20261025.txt`](evidence/00_friend_nmap_before_20261025.txt) · [`00_friend_nmap_after_20261025.txt`](evidence/00_friend_nmap_after_20261025.txt) | ✅ |
| A4 | [`A4_before_fail2ban_20261129.png`](evidence/A4_before_fail2ban_20261129.png) | [`A4_after_fail2ban_20261129.png`](evidence/A4_after_fail2ban_20261129.png), [`RT02_deteksi_ssh_fail2ban_20261113.png`](evidence/RT02_deteksi_ssh_fail2ban_20261113.png) | [`A4_before_fail2ban_20261129.txt`](evidence/A4_before_fail2ban_20261129.txt) · [`A4_after_fail2ban_20261129.txt`](evidence/A4_after_fail2ban_20261129.txt), [`RT02_deteksi_ssh_fail2ban_20261113.txt`](evidence/RT02_deteksi_ssh_fail2ban_20261113.txt) | ✅ |
| A5 | *(N/A — TOTP belum diimplementasikan)* | — | Mitigasi berlapis: B4 + CSRF + C3 (`429`) + C6 (`TLS`/`Secure`) | N/A |
| B1 | [`B1_before_ufw_20261129.png`](evidence/B1_before_ufw_20261129.png) | [`B1_after_ufw_20261129.png`](evidence/B1_after_ufw_20261129.png), [`RT01_deteksi_ufw_log_20261113.png`](evidence/RT01_deteksi_ufw_log_20261113.png) | [`B1_before_ufw_20261129.txt`](evidence/B1_before_ufw_20261129.txt) · [`B1_after_ufw_status_20261129.txt`](evidence/B1_after_ufw_status_20261129.txt), [`RT01_deteksi_ufw_log_20261113.txt`](evidence/RT01_deteksi_ufw_log_20261113.txt) | ✅ |
| B2 | [`B2_before_services_ss_20261129.png`](evidence/B2_before_services_ss_20261129.png) | [`B2_after_services_ss_20261129.png`](evidence/B2_after_services_ss_20261129.png) | [`B2_before_ss_services_20261129.txt`](evidence/B2_before_ss_services_20261129.txt) · [`B2_after_ss_services_20261129.txt`](evidence/B2_after_ss_services_20261129.txt) | ✅ |
| B3 | [`B3_before_apt_20261129.png`](evidence/B3_before_apt_20261129.png) | [`B3_after_apt_patch_20261129.png`](evidence/B3_after_apt_patch_20261129.png) | [`B3_before_apt_20261129.txt`](evidence/B3_before_apt_20261129.txt) · [`B3_after_apt_20261129.txt`](evidence/B3_after_apt_20261129.txt) | ✅ |
| B4 | [`B4_before_default_login_20261129.png`](evidence/B4_before_default_login_20261129.png) | [`B4_after_default_denied_20261129.png`](evidence/B4_after_default_denied_20261129.png), [`B4_after_web_login_denied_20261129.png`](evidence/B4_after_web_login_denied_20261129.png) | [`B4_before_default_creds_20261129.txt`](evidence/B4_before_default_creds_20261129.txt) · [`B4_after_default_denied_20261129.txt`](evidence/B4_after_default_denied_20261129.txt) | ✅ |
| C1 | [`C1_before_secrets_perms_20261129.png`](evidence/C1_before_secrets_perms_20261129.png) | [`C1_after_secrets_perms_20261129.png`](evidence/C1_after_secrets_perms_20261129.png) | [`C1_before_secrets_perms_20261129.txt`](evidence/C1_before_secrets_perms_20261129.txt) · [`C1_after_secrets_perms_20261129.txt`](evidence/C1_after_secrets_perms_20261129.txt), [`C1_after_repo_gitignore_20261129.txt`](evidence/C1_after_repo_gitignore_20261129.txt) | ✅ |
| C2 | [`C2_before_mqtt_anon_20261129.png`](evidence/C2_before_mqtt_anon_20261129.png) | [`C2_after_mqtt_acl_20261129.png`](evidence/C2_after_mqtt_acl_20261129.png), [`C2_after_web_api_validation_20261129.png`](evidence/C2_after_web_api_validation_20261129.png), [`RT03_deteksi_mosquitto_log_20261114.png`](evidence/RT03_deteksi_mosquitto_log_20261114.png) | [`C2_before_mqtt_anon_20261129.txt`](evidence/C2_before_mqtt_anon_20261129.txt) · [`C2_after_validation_acl_20261129.txt`](evidence/C2_after_validation_acl_20261129.txt), [`RT03_deteksi_mosquitto_log_20261114.txt`](evidence/RT03_deteksi_mosquitto_log_20261114.txt) | ✅ |
| C3 | [`C3_before_no_ratelimit_20261129.png`](evidence/C3_before_no_ratelimit_20261129.png) | [`C3_after_ratelimit_429_20261129.png`](evidence/C3_after_ratelimit_429_20261129.png) | [`C3_before_no_ratelimit_20261129.txt`](evidence/C3_before_no_ratelimit_20261129.txt) · [`C3_after_nginx_ratelimit_429_20261129.txt`](evidence/C3_after_nginx_ratelimit_429_20261129.txt) | ✅ |
| C4 | [`C4_before_db_roles_20261129.png`](evidence/C4_before_db_roles_20261129.png) | [`C4_after_db_least_privilege_20261129.png`](evidence/C4_after_db_least_privilege_20261129.png) | [`C4_before_db_roles_20261129.txt`](evidence/C4_before_db_roles_20261129.txt) · [`C4_after_db_least_privilege_20261129.txt`](evidence/C4_after_db_least_privilege_20261129.txt) | ✅ |
| C5 | [`C5_before_logging_20261129.png`](evidence/C5_before_logging_20261129.png) | [`C5_after_logging_20261129.png`](evidence/C5_after_logging_20261129.png) | [`C5_before_logging_20261129.txt`](evidence/C5_before_logging_20261129.txt) · [`C5_after_logging_20261129.txt`](evidence/C5_after_logging_20261129.txt) | ✅ |
| C6 | [`C6_before_plaintext_20261129.png`](evidence/C6_before_plaintext_20261129.png) | [`C6_after_tls_https_mqtts_20261129.png`](evidence/C6_after_tls_https_mqtts_20261129.png), [`C6_after_dashboard_https_live_20261129.png`](evidence/C6_after_dashboard_https_live_20261129.png) | [`C6_before_plaintext_20261129.txt`](evidence/C6_before_plaintext_20261129.txt) · [`C6_after_tls_https_mqtts_20261129.txt`](evidence/C6_after_tls_https_mqtts_20261129.txt) | ✅ |

---

## 7. Catatan perubahan

| Tanggal | Kontrol | Perubahan | Oleh | Rollback |
|---|---|---|---|---|
| 2026-10-25 | A1, A3, A4 | Rekan tim menerapkan `PermitRootLogin no`, pindah SSH port `22 → 2222`, pasang `fail2ban` | Blue Team | Snapshot `pre-audit-friend` |
| 2026-11-14 | C2 (parsial) | Rekan tim memasang `allow_anonymous false` + user `kaltafarm` di Mosquitto (tanpa ACL & tanpa TLS) | Blue Team | Snapshot `pre-audit-friend` |
| 2026-11-29 | Baseline replika | Deployment replika KALTA FARM lengkap (Flask/Gunicorn, PostgreSQL 16, Mosquitto, bridge) pada `KALTA-target` | Blue Team | Snapshot `01-baseline-replica` |
| 2026-11-29 | A1–A4 | Hardening SSH `00-kalta-hardening.conf` (`PasswordAuthentication no`, kunci Ed25519, `MaxAuthTries 4`, `X11Forwarding no`) + `fail2ban` port 2222 `mode=aggressive` + bukti before/after | Blue Team | Snapshot `01-baseline-replica` / `sshd_config.bak.20261129` |
| 2026-11-29 | B1–B4 | UFW default deny + whitelist ketat (`2222/80/443/8883` pada `192.168.50.0/24`), disable `apache2` & `mysql`, `apt full-upgrade` 15 paket (`0 upgradable`), rotasi seluruh kredensial default (admin/petani/DB/API key/SECRET_KEY) | Blue Team | Snapshot `01-baseline-replica` |
| 2026-11-29 | C1–C6 | Ketatkan izin `/opt/iot-dashboard` (`750/640`), MQTT 3 user + ACL per-device + validasi bridge/API/role, Nginx rate limit `429`, PostgreSQL least-privilege `iot_app` + `dashboard_ro`, persistent logging (`journald` + PG), TLSv1.3 HTTPS `:443` & MQTTS `:8883` + `COOKIE_SECURE=1` + `1883` localhost-only | Blue Team | Snapshot `02-hardened-complete` / `01-baseline-replica` |
