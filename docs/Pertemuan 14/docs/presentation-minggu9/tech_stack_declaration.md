# Deklarasi Tech Stack — KALTA FARM → Target Node Replika

**Kelompok:** 5
**Produk IoT:** **KALTA FARM** — sistem autodosing nutrisi AB Mix untuk budidaya melon di greenhouse
**Sumber acuan:** `Laporan Kemajuan IoT_Kelompok 5_KALTA FARM_Revisi-signed.pdf`
**Status:** **TERVERIFIKASI PADA VM REPLIKA (v4 — 2026-11-29)** — stack replika telah di-deploy dan di-hardening (14/15 kontrol) pada `KALTA-target` (Ubuntu 24.04.5 LTS, `192.168.50.20`)
**Tanggal:** 29 November 2026
**Disetujui oleh:** Lead «...», Red Team «...», Blue Team «...»

> **Prinsip:** Target Node bukan sistem produksi. Ia mereplikasi **pola teknologi** (Linux, MQTT, backend/bridge, database, dashboard login, role owner/petani) dan diisi **data dummy** di jaringan terisolasi. Tujuannya agar kerentanan dan teknik bertahan relevan dengan sistem asli, tanpa risiko ke Mitra.

---

## 1. Tabel deklarasi

| Komponen | Teknologi pada Proyek IoT Asli | Direplikasi sebagai (Target Node) | Justifikasi parity | Status |
|---|---|---|---|---|
| **Sistem operasi backend** | «konfirmasi: Linux VPS/cloud; laporan belum menyebut distro» | Ubuntu Server 22.04 LTS (VM) | Kernel, package manager, SSH, systemd, dan model service sama → hardening & CVE relevan | Asumsi terkontrol |
| **Broker / protokol komunikasi** | **MQTT** (ESP32-S3 → backend/bridge) | **Eclipse Mosquitto** `1883` baseline, `8883` TLS setelah hardening | Protokol, topic, publish/subscribe, QoS, dan ACL sama; ini komponen paling penting untuk parity | **Terkonfirmasi dari laporan** |
| **Backend/bridge** | Layanan backend/bridge yang menerima MQTT lalu menulis ke Firebase | Python 3.10 + `paho-mqtt` (`mqtt_bridge.py`) | Pola subscribe → validasi → simpan → publish setpoint sama | **Replika fungsional** |
| **Database/penyimpanan** | **Firebase** (managed; Auth + penyimpanan data) | **PostgreSQL 14/15** (SQLite untuk quick start) | Database tetap punya user/role, query, dan least-privilege; **bukan Firestore** | **Limitasi utama** — Firebase managed tidak direplikasi penuh |
| **Web server / reverse proxy** | «konfirmasi: Nginx/Apache/platform cloud» | Nginx 1.18+ | TLS, header, access log, rate limit | Asumsi |
| **Aplikasi dashboard** | **Aplikasi mobile** owner/petani (belum diimplementasikan; laporan menyebut rencana) | **Web dashboard** Flask/Jinja + SVG sparkline | Login, session, role owner/petani, monitoring historis, setpoint; bentuk web karena mobile app belum ada | **Pengganti fungsional** |
| **Autentikasi dashboard** | «konfirmasi: Firebase Auth?» | Session cookie + password hash (Werkzeug scrypt) + role | Pola login, session, otorisasi role, brute-force, session theft | Asumsi |
| **Autentikasi device/MQTT** | «konfirmasi: username/password, token, atau certificate» | MQTT username/password + ACL per device setelah hardening; API key untuk fallback HTTP | Pola kredensial device dan pembatasan topic dapat diuji | Asumsi |
| **Data sensor** | ESP32-S3: PPM/TDS, pH, suhu DS18B20, level, status pompa | `mqtt_simulator.py`: `ppm`, `ph`, `suhu`, `level`, `pump_status`; bridge menyimpan 4 reading + `device_state` | Metrik dan rentang nilai sama; status pompa disimpan sebagai state aktuator; data dummy | **Terkonfirmasi struktur; nilai dummy** |
| **Jumlah device** | **Satu ESP32-S3** dengan beberapa sensor | Satu device `kaltafarm-01` dengan **4 metrik logis** (`node-ppm`, `node-suhu`, `node-ph`, `node-level`) | Menghindari klaim node fisik yang tidak ada di laporan | **Disesuaikan** |
| **Deployment** | «konfirmasi: VPS/cloud/Firebase hosting» | Native systemd + Nginx + PostgreSQL di VM | Service, user, permission, dan log sama | Asumsi |
| **Dashboard/monitoring** | Mobile app owner/petani | Web dashboard (owner bisa setpoint; petani read-only) | Fungsi dan pembagian role sama | **Pengganti fungsional** |
| **Data** | Data operasional Mitra | Data dummy/sintetis 24 jam | Privasi & keamanan | **Terkonfirmasi** |

**Catatan penting:** laporan KALTA FARM menyebut integrasi MQTT/Firebase dan aplikasi mobile **belum diimplementasikan** (progress pengembangan masih tahap perangkat/backend). Karena itu replika ini adalah **latihan SOC**, bukan klaim bahwa sistem asli sudah berjalan atau sudah aman.

---

## 2. Yang direplikasi vs disimulasikan

| Aspek | Direplikasi | Disimulasikan | Alasan |
|---|---|---|---|
| OS & service | Ubuntu, SSH, Nginx, PostgreSQL, Mosquitto | — | Hardening & CVE relevan |
| Protokol | **MQTT/JSON**, topic, QoS, ACL | — | Skenario MQTT hijack/spoofing relevan |
| Backend/bridge | Subscribe, validasi, simpan, publish setpoint | Firebase SDK | Firebase managed tidak tersedia di lab |
| Database | User/role, least privilege, query | Firestore | Limitasi yang dijelaskan |
| Dashboard | Login, session, role owner/petani, data historis, setpoint | Tampilan mobile-native | Mobile app belum dibuat; web cukup untuk uji auth |
| Sensor | Metrik & range | Simulator Python, bukan ESP32 fisik | Fokus backend, tanpa hardware |
| Data | Skema & volume kecil | Dummy 24 jam | Privasi |
| Skala | 1 VM | Beban rendah | Cukup untuk logika & deteksi |
| TLS | HTTPS + MQTT TLS | Self-signed CA | Lab terisolasi |

---

## 3. Checklist validasi replika


- [x] Protokol MQTT sama: device publish `kaltafarm/kaltafarm-01/telemetry`, bridge subscribe. *(terverifikasi pada VM `KALTA-target`, MQTTS 8883 + ACL per-device)*
- [x] Topic setpoint dan alur owner → bridge → device berjalan. *(terverifikasi di `journalctl -u kalta-mqtt-bridge`)*
- [x] Dashboard punya login, session, role owner/petani, data historis 4 metrik, dan status pompa. *(terverifikasi HTTPS 443, role petani 403 pada setpoint)*
- [x] Database punya user owner (`iot_owner`), user runtime terbatas (`iot_app`), dan read-only (`dashboard_ro`) pada PostgreSQL 16 di VM. *(terverifikasi: `DROP TABLE` & `UPDATE users` ditolak)*
- [x] Log yang relevan dihasilkan secara persisten: `journald` (`Storage=persistent`), PostgreSQL `log_connections`, Nginx `iot_access.log`, `iot-dashboard`, `kalta-mqtt-bridge`, Mosquitto, `ufw.log`, `fail2ban.log`. *(Catatan: VM Security Onion belum dijalankan pada host 2-VM ini — dicatat sebagai limitasi monitoring)*
- [x] Data 100% dummy (390 baris pembacaan sintetis di `iotdb`).
- [x] Target Node tidak punya route ke sistem produksi/Mitra (jaringan internal `dmz` `192.168.50.0/24` terisolasi).
- [x] Snapshot `pre-audit-friend`, `01-baseline-replica`, dan `02-hardened-complete` tersedia di VirtualBox.
- [x] Limitasi Firebase → PostgreSQL dan mobile → web disebut di slide.



---

## 4. Mengapa replika tidak perlu persis


- Linux + SSH + Nginx → kontrol akses, firewall, patch, dan log sama.
- MQTT broker + topic + publish/subscribe → **topic hijack, spoofing, sniffing, ACL** relevan.
- Backend/bridge + database + role → validasi input, otorisasi, least privilege relevan.
- Dashboard login + role owner/petani → brute-force, session theft, IDOR/BOLA relevan.
- Firebase → PostgreSQL adalah kompromi lab yang harus diakui; Firestore rules tidak diuji secara identik.



---

## 5. Limitasi yang harus disebut di slide

| Limitasi | Dampak | Mitigasi presentasi |
|---|---|---|
| Firebase diganti PostgreSQL | Firestore rules/NoSQL tidak diuji identik | Sebut sebagai limitasi; fokus pada auth, least privilege, dan validasi |
| Aplikasi mobile diganti web dashboard | Tidak menguji mobile storage/transport | Fungsi login/monitoring/setpoint/role tetap sama |
| Sensor disimulasikan | Tidak ada risiko hardware | Jelaskan scope = backend, bukan perangkat |
| Satu device, empat metrik logis | Tidak mereplikasi node fisik terpisah | Sesuai laporan: satu ESP32-S3 dengan beberapa sensor |
| TLS self-signed | Client perlu `-k`/trust | Sebutkan di demo |
| API key fallback global | Tidak mereplikasi per-device key | MQTT ACL per device adalah kontrol utama |
| Skala kecil | Load test tidak representatif | DoS hanya skenario terkontrol |

---

## 6. Yang masih perlu dikonfirmasi ke tim IoT

| Pertanyaan | Jawaban |
|---|---|
| OS/VPS/cloud backend asli | «...» |
| Web server/platform asli | «...» |
| Bahasa/framework backend/bridge asli | «...» |
| Firebase Auth/Firestore/Realtime Database? | «...» |
| Mekanisme auth device (username/password, token, certificate) | «...» |
| Dashboard asli (mobile native/Flutter/React Native/Blynk/ThingSpeak) | «...» |
| Struktur topic MQTT asli | «...» |


---

## 7. Tanda tangan persetujuan

| Peran | Nama | Tanggal | Tanda tangan |
|---|---|---|---|
| Lead | «...» | | |
| Red Team | «...» | | |
| Blue Team | «...» | | |
| Dosen/Asisten (jika perlu) | «...» | | |
