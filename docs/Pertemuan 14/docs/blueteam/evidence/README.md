# Bukti Hardening — Blue Team

Folder ini menyimpan bukti **before/after** untuk setiap kontrol di `../hardening_checklist.md`.

**Aturan:** tanpa bukti, kontrol dianggap **belum selesai** pada rubrik Minggu 9 (30%).

---

## 1. Naming convention

```
<ID>_<before|after>_<artifact>_<YYYYMMDD>.<ext>
```

Contoh:
```
A1_before_sshd_config_20261030.png
A1_after_sshd_config_20261030.png
B1_after_ufw_status_20261030.txt
B1_after_nmap_20261030.png
C2_after_sqli_denied_20261030.png
```

Gunakan tanggal yang sama dengan tanggal eksekusi. Untuk output terminal, simpan `.txt`; untuk layar, `.png`.

---

## 2. Bukti minimum (10 kontrol target: 8 inti + B4 + C4)

| ID | Kontrol | Before | After | Verifikasi tambahan |
|---|---|---|---|---|
| **A1** | Root login off | `PermitRootLogin yes/prohibit-password` | `no` | `ssh root@...` ditolak |
| **A2** | SSH key-only | `PasswordAuthentication yes` | `no` + key login | login password ditolak |
| **A4** | fail2ban | belum terpasang | `fail2ban-client status sshd` | IP attacker banned |
| **B1** | UFW | `ufw status` inactive | `ufw status numbered` | nmap after: SSH (22/2222) + 80/443 + 1883 sementara; 8883 setelah C6 |
| **B2** | Disable service | `ss` banyak listener | `ss` bersih | daftar service enabled |
| **B3** | Patch | `apt list --upgradable` | kosong / versi baru | `unattended-upgrade --dry-run` |
| **B4** | Default creds | login `admin123` berhasil | login default gagal | API key lama 401; key baru 201 |
| **C1** | Secrets | secret di kode | `/etc/iot-dashboard.env` + `.gitignore` | `git check-ignore replica/.env`; grep bersih |
| **C2** | Validasi/otorisasi + MQTT ACL | MQTT anonim; input tanpa validasi | auth/ACL + validasi | MQTT anon ditolak; SQLi gagal, XSS ter-escape, telemetry 401/201, petani 403 |
| **C4** | Least privilege DB | role owner/superuser | role `iot_app` terbatas | `DROP TABLE` gagal |

**Stretch:** A3, A5, C3, C5, C6 — lihat checklist.

---

## 3. Matriks bukti lengkap

> **Metode capture autentik (30 PNG):** 28 screenshot terminal diambil **langsung dari konsol Ubuntu Server VM `KALTA-target`** melalui `VBoxManage controlvm "KALTA-target" screenshotpng` (12 BEFORE pada snapshot `01-baseline-replica`, 13 AFTER pada snapshot `02-hardened-complete`, dan 3 log deteksi historis RT-01/RT-02/RT-03) + 2 screenshot browser Chrome langsung terhadap layanan HTTPS `:443`.

| ID | Screenshot BEFORE (`.png`) | Screenshot AFTER / Verifikasi (`.png`) | File mentah before / after (`.txt`) | Status |
|---|---|---|---|---|
| A1 | [`A1_A2_before_sshd_20261129.png`](A1_A2_before_sshd_20261129.png) | [`A1_A2_A3_after_sshd_20261129.png`](A1_A2_A3_after_sshd_20261129.png) | [`A1_A2_before_sshd_config_20261129.txt`](A1_A2_before_sshd_config_20261129.txt) · [`A1_A2_A3_after_sshd_config_20261129.txt`](A1_A2_A3_after_sshd_config_20261129.txt), [`A1_after_root_denied_20261129.txt`](A1_after_root_denied_20261129.txt) | ✅ |
| A2 | [`A1_A2_before_sshd_20261129.png`](A1_A2_before_sshd_20261129.png) | [`A1_A2_A3_after_sshd_20261129.png`](A1_A2_A3_after_sshd_20261129.png) | [`A1_A2_before_sshd_config_20261129.txt`](A1_A2_before_sshd_config_20261129.txt) · [`A2_after_key_vs_password_20261129.txt`](A2_after_key_vs_password_20261129.txt) | ✅ |
| A3 | *(Nmap port 22 pada `.txt` rekan)* | [`A1_A2_A3_after_sshd_20261129.png`](A1_A2_A3_after_sshd_20261129.png) | [`00_friend_nmap_before_20261025.txt`](00_friend_nmap_before_20261025.txt) · [`00_friend_nmap_after_20261025.txt`](00_friend_nmap_after_20261025.txt) | ✅ |
| A4 | [`A4_before_fail2ban_20261129.png`](A4_before_fail2ban_20261129.png) | [`A4_after_fail2ban_20261129.png`](A4_after_fail2ban_20261129.png), [`RT02_deteksi_ssh_fail2ban_20261113.png`](RT02_deteksi_ssh_fail2ban_20261113.png) | [`A4_before_fail2ban_20261129.txt`](A4_before_fail2ban_20261129.txt) · [`A4_after_fail2ban_20261129.txt`](A4_after_fail2ban_20261129.txt), [`RT02_deteksi_ssh_fail2ban_20261113.txt`](RT02_deteksi_ssh_fail2ban_20261113.txt) | ✅ |
| A5 | *(N/A — TOTP belum diimplementasikan)* | *(mitigasi berlapis: B4 + CSRF + C3 + C6)* | — | N/A |
| B1 | [`B1_before_ufw_20261129.png`](B1_before_ufw_20261129.png) | [`B1_after_ufw_20261129.png`](B1_after_ufw_20261129.png), [`RT01_deteksi_ufw_log_20261113.png`](RT01_deteksi_ufw_log_20261113.png) | [`B1_before_ufw_20261129.txt`](B1_before_ufw_20261129.txt) · [`B1_after_ufw_status_20261129.txt`](B1_after_ufw_status_20261129.txt), [`RT01_deteksi_ufw_log_20261113.txt`](RT01_deteksi_ufw_log_20261113.txt) | ✅ |
| B2 | [`B2_before_services_ss_20261129.png`](B2_before_services_ss_20261129.png) | [`B2_after_services_ss_20261129.png`](B2_after_services_ss_20261129.png) | [`B2_before_ss_services_20261129.txt`](B2_before_ss_services_20261129.txt) · [`B2_after_ss_services_20261129.txt`](B2_after_ss_services_20261129.txt) | ✅ |
| B3 | [`B3_before_apt_20261129.png`](B3_before_apt_20261129.png) | [`B3_after_apt_patch_20261129.png`](B3_after_apt_patch_20261129.png) | [`B3_before_apt_20261129.txt`](B3_before_apt_20261129.txt) · [`B3_after_apt_20261129.txt`](B3_after_apt_20261129.txt) | ✅ |
| B4 | [`B4_before_default_login_20261129.png`](B4_before_default_login_20261129.png) | [`B4_after_default_denied_20261129.png`](B4_after_default_denied_20261129.png), [`B4_after_web_login_denied_20261129.png`](B4_after_web_login_denied_20261129.png) | [`B4_before_default_creds_20261129.txt`](B4_before_default_creds_20261129.txt) · [`B4_after_default_denied_20261129.txt`](B4_after_default_denied_20261129.txt) | ✅ |
| C1 | [`C1_before_secrets_perms_20261129.png`](C1_before_secrets_perms_20261129.png) | [`C1_after_secrets_perms_20261129.png`](C1_after_secrets_perms_20261129.png) | [`C1_before_secrets_perms_20261129.txt`](C1_before_secrets_perms_20261129.txt) · [`C1_after_secrets_perms_20261129.txt`](C1_after_secrets_perms_20261129.txt), [`C1_after_repo_gitignore_20261129.txt`](C1_after_repo_gitignore_20261129.txt) | ✅ |
| C2 | [`C2_before_mqtt_anon_20261129.png`](C2_before_mqtt_anon_20261129.png) | [`C2_after_mqtt_acl_20261129.png`](C2_after_mqtt_acl_20261129.png), [`C2_after_web_api_validation_20261129.png`](C2_after_web_api_validation_20261129.png), [`RT03_deteksi_mosquitto_log_20261114.png`](RT03_deteksi_mosquitto_log_20261114.png) | [`C2_before_mqtt_anon_20261129.txt`](C2_before_mqtt_anon_20261129.txt) · [`C2_after_validation_acl_20261129.txt`](C2_after_validation_acl_20261129.txt), [`RT03_deteksi_mosquitto_log_20261114.txt`](RT03_deteksi_mosquitto_log_20261114.txt) | ✅ |
| C3 | [`C3_before_no_ratelimit_20261129.png`](C3_before_no_ratelimit_20261129.png) | [`C3_after_ratelimit_429_20261129.png`](C3_after_ratelimit_429_20261129.png) | [`C3_before_no_ratelimit_20261129.txt`](C3_before_no_ratelimit_20261129.txt) · [`C3_after_nginx_ratelimit_429_20261129.txt`](C3_after_nginx_ratelimit_429_20261129.txt) | ✅ |
| C4 | [`C4_before_db_roles_20261129.png`](C4_before_db_roles_20261129.png) | [`C4_after_db_least_privilege_20261129.png`](C4_after_db_least_privilege_20261129.png) | [`C4_before_db_roles_20261129.txt`](C4_before_db_roles_20261129.txt) · [`C4_after_db_least_privilege_20261129.txt`](C4_after_db_least_privilege_20261129.txt) | ✅ |
| C5 | [`C5_before_logging_20261129.png`](C5_before_logging_20261129.png) | [`C5_after_logging_20261129.png`](C5_after_logging_20261129.png) | [`C5_before_logging_20261129.txt`](C5_before_logging_20261129.txt) · [`C5_after_logging_20261129.txt`](C5_after_logging_20261129.txt) | ✅ |
| C6 | [`C6_before_plaintext_20261129.png`](C6_before_plaintext_20261129.png) | [`C6_after_tls_https_mqtts_20261129.png`](C6_after_tls_https_mqtts_20261129.png), [`C6_after_dashboard_https_live_20261129.png`](C6_after_dashboard_https_live_20261129.png) | [`C6_before_plaintext_20261129.txt`](C6_before_plaintext_20261129.txt) · [`C6_after_tls_https_mqtts_20261129.txt`](C6_after_tls_https_mqtts_20261129.txt) | ✅ |

**File audit, log deteksi historis & Security Onion (`KALTA-so`) tambahan:**
- [`00_friend_target_audit_20261129.txt`](00_friend_target_audit_20261129.txt) — audit awal VM Target sebelum hardening ulang.
- [`RT01_deteksi_ufw_log_20261113.png`](RT01_deteksi_ufw_log_20261113.png) / [`.txt`](RT01_deteksi_ufw_log_20261113.txt) — log `[UFW BLOCK]` dari IP attacker `192.168.50.10`.
- [`RT02_deteksi_ssh_fail2ban_20261113.png`](RT02_deteksi_ssh_fail2ban_20261113.png) / [`.txt`](RT02_deteksi_ssh_fail2ban_20261113.txt) — log `Failed password` & `NOTICE [sshd] Ban 192.168.50.10`.
- [`RT03_deteksi_mosquitto_log_20261114.png`](RT03_deteksi_mosquitto_log_20261114.png) / [`.txt`](RT03_deteksi_mosquitto_log_20261114.txt) — log Mosquitto saat publish anonim vs `not authorised`.
- [`SO_fase2_status_alerts_20261129.png`](SO_fase2_status_alerts_20261129.png) / [`SO_fase2_alerts_20261129.txt`](SO_fase2_alerts_20261129.txt) — `so-status` Security Onion `16.04.6.5` & hasil `so-import-pcap capture_fase2.pcap` (`377` dokumen terindeks di Elasticsearch).
- [`SO_kibana_fase2_dashboard_20261129.png`](SO_kibana_fase2_dashboard_20261129.png), [`SO_kibana_fase2_discover_20261129.png`](SO_kibana_fase2_discover_20261129.png), [`SO_kibana_fase2_snort_20261129.png`](SO_kibana_fase2_snort_20261129.png) — tangkapan langsung Kibana Fase 2 (Overview `377` log, Discover `192.168.50.20` `363 hits`, & Snort `102 hits` `ET SCAN Nmap`).
- [`SO_tahap5_status_alerts_20261129.png`](SO_tahap5_status_alerts_20261129.png) / [`SO_tahap5_alerts_20261129.txt`](SO_tahap5_alerts_20261129.txt) — hasil `so-import-pcap kalta_tahap5_20261129.pcap` (`250` dokumen di Elasticsearch: `bro_conn 135`, `bro_ssl 26`, `snort 13`, `bro_ssh 1`, `bro_http 9`).
- [`SO_kibana_tahap5_dashboard_20261129.png`](SO_kibana_tahap5_dashboard_20261129.png), [`SO_kibana_tahap5_discover_20261129.png`](SO_kibana_tahap5_discover_20261129.png), [`SO_kibana_tahap5_snort_20261129.png`](SO_kibana_tahap5_snort_20261129.png) — tangkapan langsung Kibana Verifikasi Tahap 5 (`250` log, `119 hits` `192.168.50.20` `bro_ssh :2222`/`bro_ssl :443`, & `13 hits` Snort Nmap/PostgreSQL/MySQL/curl).
- [`RT01_after_ufw_log_20261129.txt`](RT01_after_ufw_log_20261129.txt), [`RT02_after_target_logs_20261129.txt`](RT02_after_target_logs_20261129.txt), [`RT03_after_target_logs_20261129.txt`](RT03_after_target_logs_20261129.txt) — log deteksi langsung di `KALTA-target` saat pengujian Tahap 5 (`[UFW BLOCK]`, Nginx `limiting requests`, `sshd [preauth]`, dan `401`).
- [`../../demo_kalta_farm_20261129.mp4`](../../demo_kalta_farm_20261129.mp4) — **video demo live ber-caption (1280x800, silent)** berisi verifikasi konfigurasi `KALTA-target` (SSH `:2222`, UFW, Fail2ban, Mosquitto TLS `:8883`, PostgreSQL RBAC, log blokir), uji browser Chrome HTTPS `:443` KALTA FARM, serta monitoring `so-status` + Kibana `KALTA-so`.

---

## 3B. Galeri Preview Screenshot Autentik (30 `.png`)

> Seluruh tangkapan terminal di bawah ini adalah **screenshot asli dari konsol Ubuntu VM `KALTA-target`** (`VBoxManage controlvm "KALTA-target" screenshotpng`, resolusi natif `1280x800`), bukan gambar hasil generate sintetis.

### Browser Live HTTPS (`KALTA-target` `:443`)

**Dashboard KALTA FARM live melalui HTTPS TLSv1.3 (role `owner`, DB runtime `iot_app`, MQTTS `8883` + ACL):**
![Dashboard HTTPS Live](C6_after_dashboard_https_live_20261129.png)

**Penolakan login kredensial default `admin/admin123` setelah rotasi (B4):**
![B4 Default Login Denied Web](B4_after_web_login_denied_20261129.png)

### Kategori A — Access & Authentication (Terminal Ubuntu BEFORE vs AFTER)

**A1, A2, A3 — SSH (`PasswordAuthentication yes/Pubkey no` → `PermitRootLogin no`, `PasswordAuthentication no`, `PubkeyAuthentication yes`, `Port 2222`):**
![A1 A2 BEFORE SSH](A1_A2_before_sshd_20261129.png)
![A1 A2 A3 AFTER SSH](A1_A2_A3_after_sshd_20261129.png)

**A4 — `fail2ban` SSH port `2222` (`mode=aggressive`, `nftables`, `maxretry=3`):**
![A4 BEFORE fail2ban](A4_before_fail2ban_20261129.png)
![A4 AFTER fail2ban](A4_after_fail2ban_20261129.png)

### Kategori B — Service & Attack Surface (Terminal Ubuntu BEFORE vs AFTER)

**B1 — UFW Firewall (`inactive` → `default deny incoming/routed`, whitelist `2222, 80, 443, 8883`):**
![B1 BEFORE UFW](B1_before_ufw_20261129.png)
![B1 AFTER UFW](B1_after_ufw_20261129.png)

**B2 — Disable Service Tidak Terpakai (`apache2` & `mysql` active → disabled, `nginx` aktif):**
![B2 BEFORE Services](B2_before_services_ss_20261129.png)
![B2 AFTER Services](B2_after_services_ss_20261129.png)

**B3 — OS Patching (`15 upgradable` → `0 upgradable` + `unattended-upgrades`):**
![B3 BEFORE APT](B3_before_apt_20261129.png)
![B3 AFTER APT](B3_after_apt_patch_20261129.png)

**B4 — Rotasi Kredensial Default (`admin123/petani123` 302 OK → ditolak, API key lama 401):**
![B4 BEFORE Default Login](B4_before_default_login_20261129.png)
![B4 AFTER Default Denied](B4_after_default_denied_20261129.png)

### Kategori C — Data & Application (Terminal Ubuntu BEFORE vs AFTER)

**C1 — Secrets Env & Hardening Izin File (`/opt/iot-dashboard` `777/666` → `750/640`, `/etc/iot-dashboard.env` `640` tanpa password dashboard plaintext):**
![C1 BEFORE Secrets Perms](C1_before_secrets_perms_20261129.png)
![C1 AFTER Secrets Perms](C1_after_secrets_perms_20261129.png)

**C2 — MQTT Auth, Per-Device ACL, Bridge Range Validation & Web/API Authorization:**
![C2 BEFORE MQTT Anon](C2_before_mqtt_anon_20261129.png)
![C2 AFTER MQTT ACL](C2_after_mqtt_acl_20261129.png)
![C2 AFTER Web API Validation](C2_after_web_api_validation_20261129.png)

**C3 — Nginx Login Rate Limit (8x `HTTP 200` → `HTTP 429 Too Many Requests`):**
![C3 BEFORE No Ratelimit](C3_before_no_ratelimit_20261129.png)
![C3 AFTER Ratelimit 429](C3_after_ratelimit_429_20261129.png)

**C4 — PostgreSQL Least Privilege (`iot_owner` → `iot_app` + `dashboard_ro`, `DROP TABLE` & `UPDATE users` ditolak):**
![C4 BEFORE DB Roles](C4_before_db_roles_20261129.png)
![C4 AFTER DB Least Privilege](C4_after_db_least_privilege_20261129.png)

**C5 — Logging Persisten (`journald Storage=persistent`, PostgreSQL `log_connections/disconnections/min_duration`, Nginx/Mosquitto/bridge):**
![C5 BEFORE Logging](C5_before_logging_20261129.png)
![C5 AFTER Logging](C5_after_logging_20261129.png)

**C6 — TLSv1.3 HTTPS `:443`, `:80 → 301`, `COOKIE_SECURE=1`, & MQTTS `:8883` (`:1883` dikunci `127.0.0.1`):**
![C6 BEFORE Plaintext](C6_before_plaintext_20261129.png)
![C6 AFTER TLS HTTPS MQTTS](C6_after_tls_https_mqtts_20261129.png)

### Deteksi Log Serangan & Security Onion Kibana (Purple Team Loop Tahap 2)

![RT01 Deteksi UFW](RT01_deteksi_ufw_log_20261113.png)
![RT02 Deteksi SSH fail2ban](RT02_deteksi_ssh_fail2ban_20261113.png)
![RT03 Deteksi Mosquitto](RT03_deteksi_mosquitto_log_20261114.png)
![Security Onion Status & ES](SO_fase2_status_alerts_20261129.png)
![Kibana Dashboard Fase 2](SO_kibana_fase2_dashboard_20261129.png)
![Kibana Discover 192.168.50.20](SO_kibana_fase2_discover_20261129.png)
![Kibana Discover Snort Nmap](SO_kibana_fase2_snort_20261129.png)
![Security Onion Tahap 5 Status & ES](SO_tahap5_status_alerts_20261129.png)
![Kibana Dashboard Tahap 5](SO_kibana_tahap5_dashboard_20261129.png)
![Kibana Discover 192.168.50.20 Tahap 5](SO_kibana_tahap5_discover_20261129.png)
![Kibana Discover Snort Tahap 5](SO_kibana_tahap5_snort_20261129.png)

---

## 4. Cara capture

### Screenshot
```bash
# GNOME
gnome-screenshot -f A1_after_sshd_config_$(date +%F).png

# scrot
scrot A1_after_sshd_config_$(date +%F).png

# Windows host
# Win + Shift + S → simpan ke folder evidence
```

### Output terminal (lebih disukai untuk config)
```bash
sudo sshd -T > A1_after_sshd_effective_$(date +%F).txt
sudo ufw status verbose > B1_after_ufw_$(date +%F).txt
sudo ss -tulpn > B2_after_ss_$(date +%F).txt
sudo fail2ban-client status sshd > A4_after_fail2ban_$(date +%F).txt
```

### Nmap
```bash
nmap -sS -sV -p- --min-rate 1000 -oA nmap_before 192.168.56.20
# ... setelah hardening ...
nmap -sS -sV -p- --min-rate 1000 -oA nmap_after 192.168.56.20
```
`-oA` menghasilkan `.nmap`, `.gnmap`, `.xml` — commit semuanya.

### MQTT
```bash
# Baseline: anonim harus berhasil
timeout 8 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v \
  | tee C2_before_mqtt_anon_$(date +%F).txt

# Setelah hardening: anonim harus ditolak
timeout 5 mosquitto_sub -h 192.168.56.20 -p 1883 -t 'kaltafarm/#' -v \
  | tee C2_after_mqtt_anon_denied_$(date +%F).txt

# TLS + ACL: topic sendiri boleh
mosquitto_pub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-01/telemetry \
  -m '{"device_id":"kaltafarm-01","ppm":700,"ph":6.5,"suhu":27}' \
  | tee C2_after_mqtt_acl_allow_$(date +%F).txt

# Topic device lain harus ditolak
mosquitto_pub -h 192.168.56.20 -p 8883 --cafile ca.crt \
  -u kalta-device-01 -P '...' \
  -t kaltafarm/kaltafarm-02/telemetry -m '{}' \
  | tee C2_after_mqtt_acl_deny_$(date +%F).txt
```

### Web/API
> Jika C6/TLS belum dijalankan, gunakan `http://192.168.56.20` dan hapus `-k`/`https`. Untuk bukti final, ulangi dengan HTTPS.
```bash
# Login default harus gagal setelah B4
curl -s -c /tmp/c.txt http://192.168.56.20/login > /tmp/login.html
CSRF=$(grep -oP 'name="_csrf" value="\K[^"]+' /tmp/login.html)
curl -s -b /tmp/c.txt -c /tmp/c.txt -X POST http://192.168.56.20/login \
  --data-urlencode "username=admin" \
  --data-urlencode "password=admin123" \
  --data-urlencode "_csrf=$CSRF" -i | tee B4_after_default_denied_$(date +%F).txt

# Telemetry tanpa key harus 401
curl -s -X POST http://192.168.56.20/api/v1/telemetry \
  -H 'Content-Type: application/json' \
  -d '{"node_code":"node-ppm","value":650}' \
  -i | tee C2_after_telemetry_401_$(date +%F).txt
```

### Log
```bash
sudo grep 'Failed password' /var/log/auth.log | tail -n 20 > A2_after_authlog_$(date +%F).txt
sudo journalctl -u ssh --since '10 min ago' --no-pager > A4_after_journal_$(date +%F).txt
sudo journalctl -u iot-dashboard --since '10 min ago' --no-pager > C5_after_app_log_$(date +%F).txt
sudo journalctl -u mosquitto --since '10 min ago' --no-pager > C5_after_mqtt_log_$(date +%F).txt
sudo journalctl -u kalta-mqtt-bridge --since '10 min ago' --no-pager > C5_after_bridge_log_$(date +%F).txt
```

---

## 5. Sanitasi

Sebelum commit:
- [ ] Blur/ganti password, token, API key, private key.
- [ ] Hapus data pribadi/PII.
- [ ] Jangan tampilkan IP publik atau domain Mitra.
- [ ] Ganti nama user asli jika perlu.
- [ ] Pastikan screenshot tidak memuat notifikasi sensitif.

Gunakan kotak hitam/blur, bukan hanya mengecilkan gambar.

---

## 6. Ukuran & format

- PNG/JPEG wajar (< 2 MB per file).
- Untuk PCAP besar, simpan di release/link dan cantumkan URL di README; jangan commit > 50 MB.
- Jangan commit file VM (`.vdi`, `.vmdk`, `.ova`).

---

## 7. Checklist sebelum presentasi

- [x] Minimal 10 kontrol punya bukti before + after (14/15 selesai: 8/8 inti + B4 + C4 + A3/C3/C5/C6; A5 N/A jujur).
- [x] Nmap before/after tersedia dan bisa dibandingkan (plus verifikasi ulang Nmap Tahap 5 setelah UFW + TLS 443/8883 dari Kali).
- [x] Screenshot SO (alert/conn) ber-timestamp tersedia untuk Fase 2 (`377` event) maupun Verifikasi Tahap 5 (`250` event) di Kibana `KALTA-so`, dilengkapi log persisten target dan video demo [`demo_kalta_farm_20261129.mp4`](../../demo_kalta_farm_20261129.mp4).
- [x] Semua file di folder ini sudah di-commit & push (termasuk ke folder `docs/Pertemuan 14/`).
- [x] Link bukti sudah dimasukkan ke `hardening_checklist.md`.
- [x] Tidak ada secret yang terlihat (session cookie & password sudah disanitasi).
