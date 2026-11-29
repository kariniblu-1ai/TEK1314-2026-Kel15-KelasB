# Purple Team Log — 5 Tahap per Skenario

**Tujuan:** membuktikan siklus tertutup **Serang → Deteksi → Analisis → Respons → Verifikasi** untuk setiap skenario di `docs/redteam/attack_plan.md`.
**Periode:** Minggu 10 (eksekusi) → Minggu 11 (laporan Vulnerability Assessment)
**Pemilik:** Red Team + Blue Team
**Status:** **SELESAI PENUH TAHAP 1–5 (Diperbarui 2026-11-29)** — **RT-01, RT-02, RT-03** telah melewati siklus tertutup lengkap 5 tahap (`Serang → Deteksi → Analisis → Respons → Verifikasi` manual dari Kali Linux `192.168.50.10`), diverifikasi silang dengan log target dan **Security Onion (`KALTA-so` / Kibana)** (`377` event Fase 2 + `250` event Tahap 5).

> **Aturan:** setiap serangan yang **berhasil** di Tahap 1 harus **gagal atau terdeteksi** di Tahap 5. Jika belum, tulis sebagai **residual risk** dan rencanakan kontrol lanjutan. Jangan memalsukan hasil.

---

## 1. Ringkasan status

| Skenario | T1 Serang | T2 Deteksi | T3 Analisis | T4 Respons | T5 Verifikasi | Status akhir |
|---|---|---|---|---|---|---|
| RT-01 Recon (Nmap) | ✅ | ✅ | ✅ | ✅ | ✅ *(verifikasi Kali 2026-11-29)* | **Selesai Penuh (5/5 Tahap)** |
| RT-02 Brute-force (Hydra SSH + Web) | ✅ | ✅ | ✅ | ✅ | ✅ *(verifikasi Kali 2026-11-29)* | **Selesai Penuh (5/5 Tahap)** |
| RT-03 Web/API/MQTT (Spoofing/ACL/SQLi/XSS/IDOR) | ✅ | ✅ | ✅ | ✅ | ✅ *(verifikasi Kali 2026-11-29)* | **Selesai Penuh (5/5 Tahap)** |
| RT-04 ARP spoof | ⬜ | ⬜ | ⬜ | ✅ *(C6 TLS preventif)* | ⬜ | Open (opsional lanjutan) |
| RT-05 SYN flood *(cadangan)* | ⬜ | ⬜ | ⬜ | 🟡 *(C3 rate limit)* | ⬜ | Open (cadangan) |

**Legenda:** ⬜ belum · 🟡 sebagian · ✅ selesai · ❌ gagal/tidak terdeteksi
**Catatan jaringan aktual & monitoring lab:** 3 VM lab terkonfigurasi pada VirtualBox Internal Network `dmz` (`192.168.50.0/24`): Attacker `KALTA-kali` (`192.168.50.10`), Target `KALTA-target` (`192.168.50.20`, Ubuntu 24.04.5 LTS), dan Monitoring `KALTA-so` (Security Onion `16.04.6.5` Evaluation Mode). Mengingat batas RAM host (`7,7 GB`), `KALTA-kali` ↔ `KALTA-target` dijalankan bersama perekam `tcpdump`, lalu `.pcap` diimpor ke `KALTA-so` melalui `so-import-pcap` (memproses `capture_fase2.pcap` `377` event & `kalta_tahap5_20261129.pcap` `250` event ke Elasticsearch, Kibana, Snort, dan Zeek) berdampingan dengan log lokal persisten target.

---

## 2. Cara mengisi

Untuk setiap skenario, isi field berikut:
- **Timestamp** sinkron dengan Security Onion (gunakan UTC atau WIB konsisten).
- **Command** yang benar-benar dijalankan (bukan ringkasan).
- **Hasil** sebelum/sesudah mitigasi.
- **Screenshot** dengan path relatif ke repo.
- **Analisis** menjelaskan *mengapa* berhasil/gagal, bukan hanya *apa* yang terjadi.
- **Respons** menyebut kontrol yang ditambahkan + diff config.
- **Verifikasi** menjalankan **command yang sama** seperti Tahap 1.

---

## 3. RT-01 — Reconnaissance

### Metadata
| Field | Isi |
|---|---|
| Tanggal/jam | Baseline: 2026-10-25 10:26 WIB & 2026-11-13 08:15–08:17 WIB · Mitigasi lengkap: 2026-11-29 09:50–10:00 WIB |
| Operator Red | Red Team Kelompok 5 (Kali `192.168.50.10`) |
| Operator Blue | Blue Team Kelompok 5 (`target-server` `192.168.50.20`) |
| Target | `192.168.50.20` (internal network `dmz`) |
| Kondisi awal | Baseline awal: SSH port `22`, Apache `2.4.58` port `80`, UFW over-permissive (`Anywhere ALLOW IN 192.168.50.0/24`), Mosquitto plaintext `1883` terbuka, `mysql` aktif, 15 paket OS belum di-patch |
| Snapshot | `pre-audit-friend` → `01-baseline-replica` → `02-hardened-complete` |

### Tahap 1 — Serang (baseline)
| Item | Isi |
|---|---|
| Command | `nmap -sV -A -oN before_hardening.txt 192.168.50.20` (2026-10-25) dan `nmap -sV -sC -A -T4 -p- -oN recon_full_20261113.txt 192.168.50.20` (2026-11-13) |
| Hasil | 2026-10-25: port `22/tcp` (OpenSSH 9.6p1) & `80/tcp` (Apache httpd 2.4.58, banner versi terekspos) terbuka; 2026-11-13: `80/tcp` & `2222/tcp` terbuka (namun pada snapshot `pre-audit-friend` UFW masih mengizinkan `Anywhere` dari `192.168.50.0/24` dan `1883/tcp` dari `Anywhere`) |
| Terdeteksi? | Ya (log kernel UFW `[UFW BLOCK]` pada probe port/OS fingerprint) |
| Bukti | [`docs/blueteam/evidence/00_friend_nmap_before_20261025.txt`](blueteam/evidence/00_friend_nmap_before_20261025.txt), [`docs/redteam/evidence/00_friend_recon_fase2_20261113.txt`](redteam/evidence/00_friend_recon_fase2_20261113.txt), [`docs/redteam/evidence/00_friend_recon_full_20261113.txt`](redteam/evidence/00_friend_recon_full_20261113.txt) |

### Tahap 2 — Deteksi
| Item | Isi |
|---|---|
| Alert/log | `/var/log/ufw.log.1` mencatat banyak entri `[UFW BLOCK] IN=enp0s3 SRC=192.168.50.10 DST=192.168.50.20` dengan flag TCP abnormal (OS fingerprinting & port probing Nmap) pada 2026-10-25, 2026-11-13, dan 2026-11-15 |
| Query SO / Log lokal | `grep 'SRC=192.168.50.10' /var/log/ufw.log.1` *(Security Onion tidak aktif pada host 2-VM ini; deteksi diverifikasi via UFW + journald)* |
| Timestamp alert | `2026-10-25T14:26:58Z`, `2026-11-13T13:15:41Z`, `2026-11-13T13:17:24Z`, `2026-11-15T06:19:11Z` |
| Bukti | 🖼️ [`RT01_deteksi_ufw_log_20261113.png`](blueteam/evidence/RT01_deteksi_ufw_log_20261113.png), [`SO_kibana_fase2_dashboard_20261129.png`](blueteam/evidence/SO_kibana_fase2_dashboard_20261129.png), [`SO_kibana_fase2_snort_20261129.png`](blueteam/evidence/SO_kibana_fase2_snort_20261129.png), [`SO_fase2_status_alerts_20261129.png`](blueteam/evidence/SO_fase2_status_alerts_20261129.png) · [`RT01_deteksi_ufw_log_20261113.txt`](blueteam/evidence/RT01_deteksi_ufw_log_20261113.txt), [`SO_fase2_alerts_20261129.txt`](blueteam/evidence/SO_fase2_alerts_20261129.txt) |

### Tahap 3 — Analisis
| Item | Isi |
|---|---|
| Teknik | Active Scanning (MITRE ATT&CK T1595) & Network Service Discovery (T1046) |
| Root cause | Aturan UFW rekan sebelumnya memuat `Anywhere ALLOW IN 192.168.50.0/24` dan `1883/tcp ALLOW IN Anywhere`; `apache2` masih aktif menggantikan Nginx serta membocorkan versi `Apache/2.4.58`; `mysql` tidak terpakai masih listening; 15 paket OS tertinggal |
| Kontrol kurang | B1 (UFW whitelist ketat), B2 (disable `apache2`/`mysql`), B3 (patch 15 paket), C6 (`server_tokens off`, tutup plaintext `1883` dari jaringan) |
| Dampak | Attacker dapat memetakan versi web server, menemukan port SSH/MQTT plaintext, dan memanfaatkan informasi tersebut untuk RT-02 & RT-03 |

### Tahap 4 — Respons (mitigasi)
| Item | Isi |
|---|---|
| Kontrol diterapkan | **A3** (SSH `2222`), **B1** (UFW `default deny incoming/routed`, whitelist khusus `enp0s3` dari `192.168.50.0/24`: `2222, 80, 443, 8883`), **B2** (`apache2` & `mysql` dinonaktifkan, `nginx` aktif), **B3** (`apt full-upgrade` 15 paket → `0 upgradable`), **C6** (`server_tokens off`, HTTPS `443`, MQTTS `8883`, plaintext `1883` dikunci ke `127.0.0.1`) |
| Diff config | UFW `inactive`/over-permissive → `active` whitelist 4 port saja; `apache2`+`mysql` active → disabled; `1883` `0.0.0.0` → `127.0.0.1`; `Server: Apache/2.4.58` → `server: nginx` (tanpa versi) |
| Oleh/timestamp | Blue Team · 2026-11-29 09:50–10:00 WIB |
| Bukti | 🖼️ [`B1_before_ufw_20261129.png`](blueteam/evidence/B1_before_ufw_20261129.png) → [`B1_after_ufw_20261129.png`](blueteam/evidence/B1_after_ufw_20261129.png), [`B2_before_services_ss_20261129.png`](blueteam/evidence/B2_before_services_ss_20261129.png) → [`B2_after_services_ss_20261129.png`](blueteam/evidence/B2_after_services_ss_20261129.png), [`B3_after_apt_patch_20261129.png`](blueteam/evidence/B3_after_apt_patch_20261129.png), [`C6_after_tls_https_mqtts_20261129.png`](blueteam/evidence/C6_after_tls_https_mqtts_20261129.png) · [`B1_after_ufw_status_20261129.txt`](blueteam/evidence/B1_after_ufw_status_20261129.txt), [`B2_after_ss_services_20261129.txt`](blueteam/evidence/B2_after_ss_services_20261129.txt), [`B3_after_apt_20261129.txt`](blueteam/evidence/B3_after_apt_20261129.txt), [`C6_after_tls_https_mqtts_20261129.txt`](blueteam/evidence/C6_after_tls_https_mqtts_20261129.txt) |

### Tahap 5 — Verifikasi
| Item | Isi |
|---|---|
| Command ulang | `sudo nmap -sS -sV -p 22,80,443,1883,2222,3306,5432,8080,8883 --reason 192.168.50.20`, `curl -sI http://192.168.50.20/`, dan `curl -skI https://192.168.50.20/` *(Kali `192.168.50.10`, 2026-11-29 15:00 WIB)* |
| Hasil | **Terverifikasi sukses:** hanya `80/tcp`, `443/tcp`, `2222/tcp`, `8883/tcp` berstatus `open`; port `22`, `1883`, `3306`, `5432`, `8080` semuanya `filtered (no-response)` dan terblokir oleh `[UFW BLOCK]` di `enp0s3`; `:80` mengembalikan `301 → https://192.168.50.20/`; `:443` hanya menampilkan `server: nginx` (tanpa versi) + header CSP/X-Frame-Options/nosniff. |
| Status | ✅ **Selesai — Termitigasi & Terdeteksi** |
| Residual risk | Port layanan sah (`80/443/2222/8883`) tetap terlihat oleh scanner di segmen `dmz` yang sama; dipantau lebih lanjut melalui log UFW & Security Onion (`KALTA-so`). |
| Bukti | 🖼️ [`RT01_after_nmap_20261129.png`](redteam/evidence/RT01_after_nmap_20261129.png), [`SO_kibana_tahap5_snort_20261129.png`](blueteam/evidence/SO_kibana_tahap5_snort_20261129.png), [`SO_kibana_tahap5_dashboard_20261129.png`](blueteam/evidence/SO_kibana_tahap5_dashboard_20261129.png) · [`RT01_after_nmap_20261129.txt`](redteam/evidence/RT01_after_nmap_20261129.txt), [`RT01_after_ufw_log_20261129.txt`](blueteam/evidence/RT01_after_ufw_log_20261129.txt), [`SO_tahap5_alerts_20261129.txt`](blueteam/evidence/SO_tahap5_alerts_20261129.txt), [`00_friend_nmap_after_20261025.txt`](blueteam/evidence/00_friend_nmap_after_20261025.txt) |

**Kesimpulan:** Siklus penuh 5 tahap **RT-01 selesai penuh** — permukaan serang telah dipersempit hanya ke 4 port sah (`80, 443, 2222, 8883`), seluruh port internal/plaintext (`22, 1883, 3306, 5432, 8080`) terbukti `filtered` dari Kali dan tercatat di `/var/log/ufw.log`.

---

## 4. RT-02 — Brute-force kredensial

### Metadata
| Field | Isi |
|---|---|
| Tanggal/jam | Baseline: 2026-10-26, 2026-11-13 20:20 WIB, 2026-11-15 13:22 WIB, & 2026-11-29 09:48 WIB (default web creds) · Mitigasi lengkap: 2026-11-29 09:50–09:57 WIB |
| Operator Red/Blue | Red Team (`192.168.50.10`) + Blue Team (`192.168.50.20`) |
| Target | SSH `192.168.50.20:2222` dan Web Dashboard `https://192.168.50.20/login` |
| Kondisi awal | SSH masih mengizinkan `PasswordAuthentication yes` (karena override `/etc/ssh/sshd_config.d/50-cloud-init.conf` & `PubkeyAuthentication no`); dashboard baseline masih menerima `admin/admin123` & `petani/petani123`; belum ada rate limit `/login` |
| Snapshot | `pre-audit-friend` → `01-baseline-replica` → `02-hardened-complete` |

### Tahap 1 — Serang
| Item | Isi |
|---|---|
| Command | Brute-force SSH Hydra dari Kali `192.168.50.10` ke `ssh://192.168.50.20:2222` (username `adminlab`, dieksekusi rekan 2026-10-26 & 2026-11-13) + uji login default `admin/admin123` & `petani/petani123` pada baseline replika (2026-11-29) |
| Hasil | Percobaan login password ke SSH terproses oleh `sshd` (karena `PasswordAuthentication yes` masih aktif) hingga diblokir `fail2ban`; pada baseline replika web, `admin/admin123` & `petani/petani123` berhasil masuk (`HTTP 302 → /dashboard`) |
| Terdeteksi? | Ya (`journalctl -u ssh` + `/var/log/fail2ban.log*`) |
| Bukti | [`docs/blueteam/evidence/RT02_deteksi_ssh_fail2ban_20261113.txt`](blueteam/evidence/RT02_deteksi_ssh_fail2ban_20261113.txt), [`docs/blueteam/evidence/B4_before_default_creds_20261129.txt`](blueteam/evidence/B4_before_default_creds_20261129.txt) |

### Tahap 2 — Deteksi
| Item | Isi |
|---|---|
| Alert/log | `journalctl -u ssh`: banyak entri `Failed password for adminlab from 192.168.50.10`; `/var/log/fail2ban.log*`: `INFO [sshd] Found 192.168.50.10` diikuti `NOTICE [sshd] Ban 192.168.50.10` (3x pada 2026-10-26 dan 1x pada 2026-11-13 13:21 UTC / 20:21 WIB) |
| Query SO / Log lokal | `journalctl -u ssh \| grep 192.168.50.10` & `zgrep 'Ban 192.168.50.10' /var/log/fail2ban.log*` |
| Timestamp | `2026-10-26 00:34–01:29`, `2026-11-13 13:20–13:24 UTC` (`20:20–20:24 WIB`), `2026-11-15 06:22 UTC` |
| Bukti | 🖼️ [`RT02_deteksi_ssh_fail2ban_20261113.png`](blueteam/evidence/RT02_deteksi_ssh_fail2ban_20261113.png), [`SO_kibana_fase2_discover_20261129.png`](blueteam/evidence/SO_kibana_fase2_discover_20261129.png) · [`RT02_deteksi_ssh_fail2ban_20261113.txt`](blueteam/evidence/RT02_deteksi_ssh_fail2ban_20261113.txt) |

### Tahap 3 — Analisis
| Item | Isi |
|---|---|
| Teknik | MITRE ATT&CK T1110.001 (Password Guessing) & T1078 (Valid Accounts) |
| Root cause | (1) `PasswordAuthentication yes` belum dinonaktifkan pada `50-cloud-init.conf` & `sshd_config` sehingga SSH tetap rentan brute-force sebelum batas `maxretry` tercapai; (2) `PubkeyAuthentication` dalam kondisi `no`; (3) dashboard masih menggunakan password default `admin123`/`petani123`; (4) Nginx tidak memiliki rate limit pada `/login` |
| Kontrol kurang | A2 (SSH key-only), A4 tuning (`mode = aggressive`, `journalmatch` unit `ssh.service`), B4 (rotasi password default), C3 (Nginx `limit_req` 429) |
| Dampak | Jika password berhasil ditebak, penyerang mendapat akses shell sudo (`adminlab`) atau akses `owner` dashboard untuk memanipulasi setpoint nutrisi |

### Tahap 4 — Respons
| Item | Isi |
|---|---|
| Kontrol | **A1** (`PermitRootLogin no`, `MaxAuthTries 4`), **A2** (`PasswordAuthentication no`, `PubkeyAuthentication yes`, kunci Ed25519 terpasang), **A4** (`fail2ban` port `2222`, `mode = aggressive`, `maxretry = 3`, `findtime = 300`, `bantime = 600`, `nftables`), **B4** (rotasi password `admin`, `petani`, DB, API key), **C3** (Nginx `limit_req zone=login_limit rate=5r/m burst=3 nodelay; limit_req_status 429`) |
| Diff config | `PasswordAuthentication yes → no` (`00-kalta-hardening.conf` & `50-cloud-init.conf`); `PubkeyAuthentication no → yes`; `fail2ban` `mode=aggressive` + `journalmatch=_SYSTEMD_UNIT=ssh.service + _COMM=sshd`; `admin123/petani123` → hex acak 32 karakter; Nginx `/login` → `HTTP 429` |
| Bukti | 🖼️ [`A1_A2_before_sshd_20261129.png`](blueteam/evidence/A1_A2_before_sshd_20261129.png) → [`A1_A2_A3_after_sshd_20261129.png`](blueteam/evidence/A1_A2_A3_after_sshd_20261129.png), [`A4_after_fail2ban_20261129.png`](blueteam/evidence/A4_after_fail2ban_20261129.png), [`B4_after_default_denied_20261129.png`](blueteam/evidence/B4_after_default_denied_20261129.png), [`B4_after_web_login_denied_20261129.png`](blueteam/evidence/B4_after_web_login_denied_20261129.png), [`C3_after_ratelimit_429_20261129.png`](blueteam/evidence/C3_after_ratelimit_429_20261129.png) · [`A1_A2_A3_after_sshd_config_20261129.txt`](blueteam/evidence/A1_A2_A3_after_sshd_config_20261129.txt), [`A2_after_key_vs_password_20261129.txt`](blueteam/evidence/A2_after_key_vs_password_20261129.txt), [`A4_after_fail2ban_20261129.txt`](blueteam/evidence/A4_after_fail2ban_20261129.txt), [`B4_after_default_denied_20261129.txt`](blueteam/evidence/B4_after_default_denied_20261129.txt), [`C3_after_nginx_ratelimit_429_20261129.txt`](blueteam/evidence/C3_after_nginx_ratelimit_429_20261129.txt) |

### Tahap 5 — Verifikasi
| Item | Isi |
|---|---|
| Command ulang | Uji manual dari Kali (`192.168.50.10`, 2026-11-29 15:36 WIB): `POST /login` (`admin/admin123`), 8x burst `GET /login`, dan `hydra -l adminlab -P /tmp/passlist.txt -t 4 -s 2222 -V ssh://192.168.50.20` |
| Hasil | **Terverifikasi sukses:** login `admin/admin123` ditolak (`Username atau password salah.`); burst `/login` req 1–4 `HTTP 200` lalu req 5–8 ditahan **`HTTP 429`** dan tercatat di Nginx error log (`limiting requests ... client: 192.168.50.10`); Hydra ditolak di level protokol (`[ERROR] target ssh://192.168.50.20:2222/ does not support password authentication (method reply 4)`) dan `sshd` mencatat `[preauth]` disconnect. |
| Status | ✅ **Selesai — Termitigasi & Terdeteksi** |
| Residual risk | MFA/TOTP dashboard (A5) belum diimplementasikan; dicatat jujur sebagai peningkatan lanjutan. |
| Bukti | 🖼️ [`RT02_after_3a_default_login_20261129.png`](redteam/evidence/RT02_after_3a_default_login_20261129.png), [`RT02_after_3b_ratelimit_429_20261129.png`](redteam/evidence/RT02_after_3b_ratelimit_429_20261129.png), [`RT02_after_3c_hydra_ssh_20261129.png`](redteam/evidence/RT02_after_3c_hydra_ssh_20261129.png), [`SO_kibana_tahap5_discover_20261129.png`](blueteam/evidence/SO_kibana_tahap5_discover_20261129.png) · [`RT02_after_hydra_20261129.txt`](redteam/evidence/RT02_after_hydra_20261129.txt), [`RT02_after_target_logs_20261129.txt`](blueteam/evidence/RT02_after_target_logs_20261129.txt), [`A2_after_key_vs_password_20261129.txt`](blueteam/evidence/A2_after_key_vs_password_20261129.txt) |

**Kesimpulan:** Siklus penuh 5 tahap **RT-02 selesai penuh** — default password telah mati, `/login` terlindungi rate-limit `429`, dan brute-force SSH Hydra digagalkan total di level protokol (`PasswordAuthentication no`) + diproteksi `fail2ban` (`mode=aggressive`).

---

## 5. RT-03 — Web/API/MQTT: SQLi, XSS, IDOR, MQTT hijack/spoofing

### Metadata
| Field | Isi |
|---|---|
| Tanggal/jam | Baseline: 2026-11-14 (MQTT spoof rekan) & 2026-11-29 09:48 WIB (baseline replika) · Mitigasi lengkap: 2026-11-29 09:57 WIB |
| Operator | Red Team (`192.168.50.10`) + Blue Team (`192.168.50.20`) |
| Target | `https://192.168.50.20` (`/login`, `/api/v1/telemetry`, `/api/v1/setpoints`); Mosquitto `192.168.50.20:1883` (baseline) → `:8883` TLS (hardened) |
| Kondisi awal | Baseline Mosquitto `0.0.0.0:1883` `allow_anonymous true` tanpa ACL & tanpa TLS (pada snapshot rekan sebelumnya sempat `allow_anonymous false` dengan 1 user `kaltafarm`, tetapi tetap tanpa ACL dan tanpa TLS); DB runtime memakai `iot_owner`; `/opt/iot-dashboard` izin `777` |
| Snapshot | `pre-audit-friend` → `01-baseline-replica` → `02-hardened-complete` |

### Tahap 1 — Serang
| Item | Isi |
|---|---|
| Command | MQTT anonymous publish palsu dari Kali `192.168.50.10` ke `192.168.50.20:1883` topic `kaltafarm/sensor/ppm` (2026-11-14) dan uji baseline replika `mosquitto_pub`/`mosquitto_sub` anonim pada `kaltafarm/kaltafarm-01/telemetry` & `kaltafarm/#` (2026-11-29) |
| Hasil | **Berhasil pada baseline:** koneksi anonim dari `192.168.50.10` diterima (`CONNACK (0, 0)`), payload palsu diterima broker & diteruskan ke subscriber; pada baseline replika, publish anonim masuk dan subscribe anonim langsung membaca pesan retained `kaltafarm/kaltafarm-01/setpoint` |
| Terdeteksi? | Ya di `/var/log/mosquitto/mosquitto.log` (namun tanpa pemblokiran pada baseline) |
| Bukti | [`docs/blueteam/evidence/RT03_deteksi_mosquitto_log_20261114.txt`](blueteam/evidence/RT03_deteksi_mosquitto_log_20261114.txt), [`docs/blueteam/evidence/C2_before_mqtt_anon_20261129.txt`](blueteam/evidence/C2_before_mqtt_anon_20261129.txt) |

### Tahap 2 — Deteksi
| Item | Isi |
|---|---|
| Alert/log | `/var/log/mosquitto/mosquitto.log` mencatat `New connection from 192.168.50.10 ... Received PUBLISH ... 'kaltafarm/sensor/ppm'` (baseline) dan `Sending CONNACK ... (0, 5) / disconnected, not authorised` (setelah rekan mengaktifkan auth parsial); setelah hardening penuh, `journalctl -u mosquitto` mencatat `Denied PUBLISH` untuk pelanggaran ACL dan `journalctl -u kalta-mqtt-bridge` mencatat `rejected=ppm=9999_out_of_range,...` |
| Query SO / Log lokal | `grep -E '192\.168\.50\.10|not authorised|Denied' /var/log/mosquitto/mosquitto.log` & `journalctl -u kalta-mqtt-bridge` |
| Timestamp | `2026-11-14` (epoch `1794660949`–`1794723783`) & `2026-11-29T09:57:42+07:00` |
| Bukti | 🖼️ [`RT03_deteksi_mosquitto_log_20261114.png`](blueteam/evidence/RT03_deteksi_mosquitto_log_20261114.png), [`C5_after_logging_20261129.png`](blueteam/evidence/C5_after_logging_20261129.png) · [`RT03_deteksi_mosquitto_log_20261114.txt`](blueteam/evidence/RT03_deteksi_mosquitto_log_20261114.txt), [`C2_after_validation_acl_20261129.txt`](blueteam/evidence/C2_after_validation_acl_20261129.txt), [`C5_after_logging_20261129.txt`](blueteam/evidence/C5_after_logging_20261129.txt) |

### Tahap 3 — Analisis
| Item | Isi |
|---|---|
| Teknik | MITRE ATT&CK T1190 (Exploit Public-Facing App), T1059.007 (JavaScript/XSS), ICS T0836 (Modify Parameter), MQTT Topic Hijack & Telemetry Spoofing |
| Root cause | Broker MQTT baseline mengizinkan koneksi anonim plaintext pada `0.0.0.0:1883` tanpa ACL per-device; pada konfigurasi rekan sebelumnya memang sudah memakai `allow_anonymous false`, namun hanya 1 akun generik (`kaltafarm`) tanpa `acl_file` dan tanpa TLS (`1883` plaintext masih terbuka); DB runtime masih memakai `iot_owner` |
| Kontrol kurang | C1 (secrets & izin file), C2 (MQTT 3 user + per-device ACL + validasi range/schema/role), C4 (least-privilege DB `iot_app`), B4 (rotasi API key & default cred), C6 (TLS MQTTS `8883` & HTTPS `443`, kunci `1883` ke localhost) |
| Dampak | Penyerang dapat menyuntikkan data PPM/pH/suhu/level palsu dan membaca/membajak topic setpoint sehingga pompa dosing nutrisi AB Mix mengambil keputusan salah |

### Tahap 4 — Respons
| Item | Isi |
|---|---|
| Kontrol | **B4** (rotasi seluruh default credential & API key), **C1** (izin `/opt/iot-dashboard` `750/640`, `/etc/iot-dashboard.env` `640`), **C2** (`allow_anonymous false`, 3 user terpisah `kalta-bridge`/`kalta-device-01`/`kalta-dashboard`, `/etc/mosquitto/aclfile` per-device, validasi range di `mqtt_bridge.py` & `app.py`, role check `owner`/`petani`, ORM/autoescape), **C4** (runtime PostgreSQL dialihkan ke `iot_app` + `dashboard_ro`), **C5** (logging persisten), **C6** (MQTTS `:8883` TLSv1.3, HTTPS `:443` TLSv1.3, `:1883` dikunci `127.0.0.1` & ditutup di UFW) |
| Diff config | `listener 1883 0.0.0.0` + `allow_anonymous true` → `listener 1883 127.0.0.1` + `listener 8883 0.0.0.0` (TLSv1.2+) + `allow_anonymous false` + `password_file` + `acl_file`; `DATABASE_URL` `iot_owner` → `iot_app`; HTTP `:80` → `301 HTTPS :443` + `COOKIE_SECURE=1` |
| Bukti | 🖼️ [`C1_after_secrets_perms_20261129.png`](blueteam/evidence/C1_after_secrets_perms_20261129.png), [`C2_before_mqtt_anon_20261129.png`](blueteam/evidence/C2_before_mqtt_anon_20261129.png) → [`C2_after_mqtt_acl_20261129.png`](blueteam/evidence/C2_after_mqtt_acl_20261129.png) & [`C2_after_web_api_validation_20261129.png`](blueteam/evidence/C2_after_web_api_validation_20261129.png), [`C4_after_db_least_privilege_20261129.png`](blueteam/evidence/C4_after_db_least_privilege_20261129.png), [`C6_after_tls_https_mqtts_20261129.png`](blueteam/evidence/C6_after_tls_https_mqtts_20261129.png), [`C6_after_dashboard_https_live_20261129.png`](blueteam/evidence/C6_after_dashboard_https_live_20261129.png) · [`C1_after_secrets_perms_20261129.txt`](blueteam/evidence/C1_after_secrets_perms_20261129.txt), [`C2_after_validation_acl_20261129.txt`](blueteam/evidence/C2_after_validation_acl_20261129.txt), [`C4_after_db_least_privilege_20261129.txt`](blueteam/evidence/C4_after_db_least_privilege_20261129.txt), [`C6_after_tls_https_mqtts_20261129.txt`](blueteam/evidence/C6_after_tls_https_mqtts_20261129.txt) |

### Tahap 5 — Verifikasi
| Item | Isi |
|---|---|
| Command ulang | Uji manual dari Kali (`192.168.50.10`, 2026-11-29 15:29–15:32 WIB): `mosquitto_pub :1883` & `:8883` anonim (`ppm=9999`), `POST /api/v1/telemetry` tanpa key & `X-API-Key: change-me`, SQLi `' OR '1'='1' -- `, XSS `<script>alert(1)</script>`, serta `GET /api/v1/readings?node=node-ppm` tanpa sesi |
| Hasil | **Terverifikasi sukses:** port `1883` timeout (`exit 124`, diblokir `[UFW BLOCK]` + hanya bind `127.0.0.1`); port `8883` gagal handshake/auth tanpa cert CA & kredensial (`certificate verify failed`); API tanpa key maupun `change-me` mengembalikan **`HTTP/2 401`**; SQLi gagal (`Username atau password salah.`); XSS tidak terefleksi (`XSS_SAFE_ESCAPED`); IDOR `/api/v1/readings` tanpa sesi mengembalikan **`HTTP/2 401`**. Ditambah uji ACL/range/role di Target (`Denied PUBLISH`, bridge `inserted=0`, petani `403`, DB `DROP TABLE` ditolak `iot_app`). |
| Status | ✅ **Selesai — Termitigasi & Terdeteksi** |
| Residual risk | Fallback HTTP masih menggunakan 1 `DEVICE_API_KEY` (jalur utama memakai MQTTS `:8883` TLS + ACL per-device); untuk produksi direkomendasikan mTLS client certificate per-ESP32. |
| Bukti | 🖼️ [`RT03_after_2a_mqtt1883_20261129.png`](redteam/evidence/RT03_after_2a_mqtt1883_20261129.png), [`RT03_after_2b_mqtts8883_20261129.png`](redteam/evidence/RT03_after_2b_mqtts8883_20261129.png), [`RT03_after_2c1_api_nokey_20261129.png`](redteam/evidence/RT03_after_2c1_api_nokey_20261129.png), [`RT03_after_2c2_api_oldkey_20261129.png`](redteam/evidence/RT03_after_2c2_api_oldkey_20261129.png), [`RT03_after_2d1_sqli_20261129.png`](redteam/evidence/RT03_after_2d1_sqli_20261129.png), [`RT03_after_2d2_xss_20261129.png`](redteam/evidence/RT03_after_2d2_xss_20261129.png), [`RT03_after_2e_idor_20261129.png`](redteam/evidence/RT03_after_2e_idor_20261129.png), [`SO_kibana_tahap5_dashboard_20261129.png`](blueteam/evidence/SO_kibana_tahap5_dashboard_20261129.png) · [`RT03_after_mqtt_web_20261129.txt`](redteam/evidence/RT03_after_mqtt_web_20261129.txt), [`RT03_after_target_logs_20261129.txt`](blueteam/evidence/RT03_after_target_logs_20261129.txt), [`C2_after_validation_acl_20261129.txt`](blueteam/evidence/C2_after_validation_acl_20261129.txt), [`C4_after_db_least_privilege_20261129.txt`](blueteam/evidence/C4_after_db_least_privilege_20261129.txt) |

**Kesimpulan:** Siklus penuh 5 tahap **RT-03 selesai penuh** — seluruh celah MQTT spoofing, topic hijack, API tanpa otorisasi, SQLi, XSS, IDOR, dan privilege escalation DB telah tertutup & terverifikasi dari Kali maupun Target.

---

## 6. RT-04 — ARP spoofing

### Metadata
| Field | Isi |
|---|---|
| Tanggal/jam | «...» |
| Operator | «...» |
| Target | LAN lab, korban `.20` |
| Kondisi awal | «HTTP 80 / MQTT 1883 plaintext? HTTPS 443 / MQTT 8883 TLS?» |
| Snapshot | `pre-RT04` |

### Tahap 1 — Serang
| Item | Isi |
|---|---|
| Command | `arpspoof`/`bettercap` + `tcpdump` |
| Hasil | «ARP poison berhasil? kredensial terlihat?» |
| Terdeteksi? | «...» |
| Bukti | `docs/redteam/evidence/RT04_sniff.pcap`, `RT04_arp_poison.png` |

### Tahap 2 — Deteksi
| Item | Isi |
|---|---|
| Alert/log | Zeek `arp.log`, arpwatch, Suricata |
| Query SO | `event.dataset: zeek.arp` |
| Timestamp | «...» |
| Bukti | `docs/blueteam/evidence/RT04_zeek_arp.png` |

### Tahap 3 — Analisis
| Item | Isi |
|---|---|
| Teknik | T1557.002 ARP Cache Poisoning, T1040 Sniffing |
| Root cause | «traffic plaintext; tidak ada deteksi ARP» |
| Kontrol kurang | «C6 TLS, segmentasi, monitoring ARP» |
| Dampak | «pencurian kredensial/session, manipulasi data in-transit» |

### Tahap 4 — Respons
| Item | Isi |
|---|---|
| Kontrol | «TLS 443 + MQTT 8883, cookie Secure, proteksi kredensial MQTT, arpwatch/Zeek alert» |
| Diff config | «...» |
| Bukti | `docs/blueteam/evidence/RT04_mitigation.png` |

### Tahap 5 — Verifikasi
| Item | Isi |
|---|---|
| Command ulang | «sama» |
| Hasil | «ARP mungkin masih berhasil, tetapi data terenkripsi; alert muncul» |
| Status | «Terdeteksi / Risiko residual» |
| Residual risk | «DAI/port security tidak tersedia di hypervisor → dokumentasikan» |
| Bukti | `docs/redteam/evidence/RT04_after.png` |

**Kesimpulan:** «...»

---

## 7. RT-05 — SYN flood (cadangan)

### Metadata
| Field | Isi |
|---|---|
| Tanggal/jam | «...» |
| Operator | «...» |
| Target | `192.168.56.20:443` |
| Durasi | ≤30 detik |
| Persetujuan | «nama dosen/Blue» |

### Tahap 1 — Serang
| Item | Isi |
|---|---|
| Command | `sudo timeout 30s hping3 -S --flood -p 443 192.168.56.20` |
| Hasil | «latensi/timeout? CPU?» |
| Terdeteksi? | «...» |
| Bukti | `docs/redteam/evidence/RT05_hping3.png` |

### Tahap 2 — Deteksi
| Item | Isi |
|---|---|
| Alert/log | Suricata flood, Zeek conn spike, Nginx 503 |
| Query SO | «...» |
| Bukti | `docs/blueteam/evidence/RT05_suricata.png` |

### Tahap 3 — Analisis
| Item | Isi |
|---|---|
| Teknik | T1498.001 Direct Network Flood |
| Root cause | «tidak ada rate limit/SYN cookies» |
| Dampak | «layanan tidak tersedia sementara» |

### Tahap 4 — Respons
| Item | Isi |
|---|---|
| Kontrol | «SYN cookies, Nginx limit_conn/limit_req, fail2ban» |
| Diff config | «...» |
| Bukti | `docs/blueteam/evidence/RT05_mitigation.png` |

### Tahap 5 — Verifikasi
| Item | Isi |
|---|---|
| Command ulang | «sama, durasi sama» |
| Hasil | «layanan tetap merespons; alert muncul» |
| Status | «Terdeteksi / Termitigasi sebagian» |
| Residual risk | «...» |
| Bukti | `docs/redteam/evidence/RT05_after.png` |

**Kesimpulan:** «...»

---

## 8. Pemetaan NIST SP 800-61r2

| Tahap Purple Loop | Fase NIST | Fokus |
|---|---|---|
| 1. Serang (baseline) | Preparation | Kondisi awal, snapshot, monitoring siap |
| 2. Deteksi | Detection & Analysis | Alert/log, validasi, timestamp |
| 3. Analisis | Detection & Analysis | Root cause, scope, dampak |
| 4. Respons | Containment, Eradication & Recovery | Tutup celah, patch, rule baru |
| 5. Verifikasi | Post-Incident Activity | Uji ulang, dokumentasi, lesson learned |

---

## 9. Sign-off

| Peran | Nama | Tanggal | Tanda tangan |
|---|---|---|---|
| Lead | «...» | | |
| Red Team | «...» | | |
| Blue Team | «...» | | |
| Dosen/Asisten | «...» | | |
