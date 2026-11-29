# Bukti Eksekusi — Red Team

Folder ini diisi **bertahap mulai Minggu 10**. Pada Minggu 9, folder boleh kosong — yang dinilai adalah rencana di `../attack_plan.md`.

---

## 1. Naming convention

```
RT<ID>_<step>_<tool>_<YYYYMMDD>.<ext>
```

Contoh:
```
RT01_scan_nmap_20261102.png
RT01_scan_nmap_20261102.nmap
RT02_bruteforce_hydra_20261103.png
RT03_telemetry_spoof_curl_20261104.png
RT03_telemetry_denied_20261105.txt
RT04_sniff_ettercap_20261106.pcap
```

Gunakan timestamp yang sama dengan log Security Onion. Sertakan zona waktu (WIB/UTC) di catatan.

---

## 2. Bukti per skenario

| ID | Bukti minimal | Bukti deteksi (dari Blue) | Status |
|---|---|---|---|
| **RT-01** | [`00_friend_recon_fase2_20261113.txt`](00_friend_recon_fase2_20261113.txt), [`00_friend_recon_full_20261113.txt`](00_friend_recon_full_20261113.txt), [`RT01_after_nmap_20261129.txt`](RT01_after_nmap_20261129.txt), [`RT01_after_nmap_20261129.png`](RT01_after_nmap_20261129.png) | [`RT01_deteksi_ufw_log_20261113.txt`](../../blueteam/evidence/RT01_deteksi_ufw_log_20261113.txt), [`RT01_after_ufw_log_20261129.txt`](../../blueteam/evidence/RT01_after_ufw_log_20261129.txt), [`SO_kibana_tahap5_snort_20261129.png`](../../blueteam/evidence/SO_kibana_tahap5_snort_20261129.png), [`B1_after_ufw_status_20261129.txt`](../../blueteam/evidence/B1_after_ufw_status_20261129.txt) | ✅ Selesai |
| **RT-02** | Brute-force SSH + default web creds ([`B4_before_default_creds_20261129.txt`](../../blueteam/evidence/B4_before_default_creds_20261129.txt)), [`RT02_after_hydra_20261129.txt`](RT02_after_hydra_20261129.txt), [`RT02_after_3a_default_login_20261129.png`](RT02_after_3a_default_login_20261129.png), [`RT02_after_3b_ratelimit_429_20261129.png`](RT02_after_3b_ratelimit_429_20261129.png), [`RT02_after_3c_hydra_ssh_20261129.png`](RT02_after_3c_hydra_ssh_20261129.png) | [`RT02_deteksi_ssh_fail2ban_20261113.txt`](../../blueteam/evidence/RT02_deteksi_ssh_fail2ban_20261113.txt), [`RT02_after_target_logs_20261129.txt`](../../blueteam/evidence/RT02_after_target_logs_20261129.txt), [`SO_kibana_tahap5_discover_20261129.png`](../../blueteam/evidence/SO_kibana_tahap5_discover_20261129.png), [`A2_after_key_vs_password_20261129.txt`](../../blueteam/evidence/A2_after_key_vs_password_20261129.txt), [`C3_after_nginx_ratelimit_429_20261129.txt`](../../blueteam/evidence/C3_after_nginx_ratelimit_429_20261129.txt) | ✅ Selesai |
| **RT-03** | MQTT spoof baseline ([`C2_before_mqtt_anon_20261129.txt`](../../blueteam/evidence/C2_before_mqtt_anon_20261129.txt)), [`RT03_after_mqtt_web_20261129.txt`](RT03_after_mqtt_web_20261129.txt), [`RT03_after_2a_mqtt1883_20261129.png`](RT03_after_2a_mqtt1883_20261129.png), [`RT03_after_2b_mqtts8883_20261129.png`](RT03_after_2b_mqtts8883_20261129.png), [`RT03_after_2c1_api_nokey_20261129.png`](RT03_after_2c1_api_nokey_20261129.png), [`RT03_after_2c2_api_oldkey_20261129.png`](RT03_after_2c2_api_oldkey_20261129.png), [`RT03_after_2d1_sqli_20261129.png`](RT03_after_2d1_sqli_20261129.png), [`RT03_after_2d2_xss_20261129.png`](RT03_after_2d2_xss_20261129.png), [`RT03_after_2e_idor_20261129.png`](RT03_after_2e_idor_20261129.png) | [`RT03_deteksi_mosquitto_log_20261114.txt`](../../blueteam/evidence/RT03_deteksi_mosquitto_log_20261114.txt), [`RT03_after_target_logs_20261129.txt`](../../blueteam/evidence/RT03_after_target_logs_20261129.txt), [`SO_kibana_tahap5_dashboard_20261129.png`](../../blueteam/evidence/SO_kibana_tahap5_dashboard_20261129.png), [`C2_after_validation_acl_20261129.txt`](../../blueteam/evidence/C2_after_validation_acl_20261129.txt), [`C4_after_db_least_privilege_20261129.txt`](../../blueteam/evidence/C4_after_db_least_privilege_20261129.txt) | ✅ Selesai |
| **RT-04** | PCAP, screenshot ARP table, bukti plaintext (opsional lanjutan) | Mitigasi preventif TLSv1.3 aktif ([`C6_after_tls_https_mqtts_20261129.txt`](../../blueteam/evidence/C6_after_tls_https_mqtts_20261129.txt)) | ⬜ Opsional |
| **RT-05** | `hping3` screenshot, grafik latensi (cadangan) | Rate limit Nginx C3 aktif | ⬜ Cadangan |

**Untuk setiap skenario, dokumentasikan 5 tahap** di `docs/purple-team-log.md`:
1. Serang (baseline)
2. Deteksi
3. Analisis
4. Respons (mitigasi)
5. Verifikasi (serangan sama diulang)

---

## 3. Aturan capture

- **Sinkronkan waktu** antara Attacker, Target, dan SO (NTP).
- Catat **command lengkap** di log, bukan hanya screenshot.
- Simpan **output mentah** (`.txt`, `.nmap`, `.pcap`) selain screenshot.
- Untuk kredensial yang tertangkap, **sensor** sebelum commit: `admin:••••••`.
- Jangan menyimpan password asli di repo, meskipun lab.
- Jika PCAP > 50 MB, simpan di release/link dan cantumkan URL.

---

## 4. Checklist sebelum commit

- [ ] Setiap skenario punya minimal 1 bukti serangan + 1 bukti deteksi.
- [ ] Timestamp konsisten dengan SO.
- [ ] Tidak ada data nyata/PII.
- [ ] Kredensial disensor.
- [ ] File besar tidak di-commit.
- [ ] Link bukti dimasukkan ke `docs/purple-team-log.md`.
- [ ] `docs/redteam/attack_plan.md` diperbarui jika ada perubahan tools/target.

---

## 5. Etika

Semua bukti harus berasal dari lab `192.168.56.0/24`. Jika ada bukti yang menunjukkan akses ke sistem di luar lab, **hentikan** dan laporkan ke dosen. Jangan menyebarkan PCAP yang memuat data sensitif.
