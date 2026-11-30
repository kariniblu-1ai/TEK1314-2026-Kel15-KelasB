# Logbook PBL — Minggu 1 s.d. 11

**Kelompok:** 5
**Produk IoT:** **KALTA FARM** — autodosing nutrisi AB Mix; ESP32-S3 + sensor PPM/TDS, pH, suhu, level; MQTT → backend/bridge → Firebase → aplikasi mobile
**Repo:** `soc-iot-pbl`
**Aturan:** logbook mencatat **apa yang benar-benar dikerjakan**, bukan rencana. Isi tanggal, aktivitas, bukti (link/screenshot), dan status. Jangan mengklaim aktivitas yang belum dilakukan.

**Legenda:** `[ ] Belum` · `[~] Sebagian` · `[x] Selesai` · `[!] N/A`

**Brief proyek yang sudah dikonfirmasi:**
- **Satu ESP32-S3** dengan sensor **PPM/TDS, pH, suhu DS18B20, dan level**; relay/pompa untuk dosing AB Mix.
- **Owner** memantau dan mengatur setpoint; **petani** memantau (read-only).
- Arsitektur asli: **MQTT** → backend/bridge → **Firebase** → aplikasi mobile.
- Replika target aktual: **Ubuntu Server 24.04.5 LTS (`target-server`) + Mosquitto (MQTTS 8883 / localhost 1883) + Python bridge + Nginx (HTTPS 443) + Flask/Gunicorn + PostgreSQL 16 + web dashboard** (terpasang di `/opt/iot-dashboard`).
- Protokol replika: **MQTT/JSON** (utama, TLS 8883 + ACL) + HTTP REST/JSON fallback (HTTPS 443 + API key); data 100% dummy.
- Lab aktual berjalan: 2 VM aktif di VirtualBox (`KALTA-target` `192.168.50.20` & `KALTA-kali` `192.168.50.10` pada VirtualBox Internal Network `dmz` `192.168.50.0/24`; rancangan awal 3 VM termasuk Security Onion pada `192.168.56.0/24` tetap terdokumentasi di `docs/design/`).
- Limitasi: Firebase diganti PostgreSQL 16, mobile app diganti web dashboard, sensor disimulasikan, dan monitoring saat ini menggunakan log lokal persisten pada Target (UFW, journald/auth, fail2ban, Mosquitto, Nginx, bridge, PostgreSQL) karena VM Security Onion tidak aktif pada host ini.

---

## 0. Rekap status

| Minggu | Fokus | Status | Bukti utama |
|---|---|---|---|
| 1 | Pembentukan tim & tata kelola | 🟡 | Scaffold repo + aturan main; nama/roles belum diisi |
| 2 | CyberOps Workstation / Kali | 🟡 | VM `KALTA-kali` (`192.168.50.10`) aktif & dipakai untuk Nmap/Hydra/MQTT; screenshot versi tool menyusul |
| 3 | Security Onion | ✅ | VM `KALTA-so` (`16.04.6.5`) aktif via `so-import-pcap`: **Kibana + Snort + Zeek** (`377` log Fase 2 + `250` log Tahap 5) di `docs/blueteam/evidence/SO_*` |
| 4 | Topologi & IP plan | ✅ | `docs/design/` (`topology.png`, `ip_plan.md` + rekonsiliasi IP aktual `192.168.50.0/24`) |
| 5 | Baseline & hardening awal | ✅ | Nmap before/after (`00_friend_nmap_*`), baseline snapshot `01-baseline-replica`, hardening A1–A4 & B1–B3 terverifikasi |
| 6 | Hardening lanjutan | ✅ | **14/15 kontrol selesai** (8/8 inti + B4 + C4 + A3/C3/C5/C6; A5 N/A) + bukti before/after lengkap di `docs/blueteam/evidence/` |
| 7 | UTS Praktikum | ⬜ | Tidak ada artefak lab di repo |
| 8 | UTS (tanpa lab) | ⬜ | Tidak ada artefak lab di repo |
| 9 | Checkpoint Fase 1 → 2 | 🟡 | Dokumen, deklarasi tech stack, 14/15 hardening + bukti VM selesai; ekspor `slides.pdf` dilewati atas keputusan tim |
| 10–11 | Purple Team Loop & VA Report | ✅ | **RT-01, RT-02, RT-03 Tahap 1–5 Selesai Penuh** (`docs/purple-team-log.md`), terverifikasi langsung dari Kali Linux + PCAP di Kibana `KALTA-so` |

---

## 1. Cara merekonstruksi logbook (jika catatan lama tidak lengkap)

Untuk setiap minggu, jawab 5 pertanyaan ini:
1. Apa yang **selesai** dikerjakan? (bukan rencana)
2. Siapa yang mengerjakan?
3. Di mana buktinya? (screenshot, command output, commit)
4. Apa yang **tidak** selesai dan mengapa?
5. Apa keputusan/next step?

Jika bukti hilang, tulis `[~] Sebagian` dan jelaskan. Kejujuran lebih penting daripada logbook yang terlihat sempurna.

---

## 2. Minggu 1 — Pembentukan Tim & Tata Kelola

**Tanggal:** «...»
**Fokus:** struktur tim, roles, aturan main, repo.

**Rencana:**
- Bentuk tim: Lead, Red Team, Blue Team.
- Sepakati Rules of Engagement dan jam kerja lab.
- Buat repo GitHub + struktur folder.

**Realisasi:**
- Struktur repo dan scaffold dokumen dibuat (`docs/`, `replica/`, `scripts/`).
- Pembagian peran di dokumen: Lead, Red Team, Blue Team; nama anggota dan tanggal kontrak belum diisi.
- Aturan emas dan scope lab (hanya replika, data dummy, host-only) ditulis di `README.md`.

**Bukti:** `README.md`, struktur repo, `docs/presentation-minggu9/slides-outline.md`
**Status:** `[~]` — scaffold ada; kontrak tim/nama belum.
**Blocker:** nama anggota, tanggal, dan link repo final belum tersedia.
**Next:** isi nama/roles dan kontrak tim.

---

## 3. Minggu 2 — Instalasi CyberOps Workstation

**Tanggal:** «...»
**Fokus:** menyiapkan workstation analis/attacker.

**Rencana:**
- Install VM CyberOps Workstation (atau Kali Linux setara).
- Verifikasi tool: Wireshark, Nmap, tcpdump, Burp/ZAP, Hydra.
- Update paket dasar.

**Realisasi:**
- Tidak ada screenshot instalasi, `uname -a`, atau versi tool di repo.
- Panduan Kali/attacker dan daftar tool ada di `docs/lab-setup/README.md`; belum diverifikasi pada VM.

**Bukti:** belum ada — perlu screenshot dari VM.
**Status:** `[ ]`
**Blocker:** bukti instalasi dan versi tool belum dikumpulkan.
**Next:** jalankan `uname -a`, `nmap --version`, `wireshark --version`, `hydra -h` di Kali dan simpan screenshot.

---

## 4. Minggu 3 — Instalasi & Konfigurasi Security Onion

**Tanggal:** «...»
**Fokus:** monitoring node.

**Rencana:**
- Install Security Onion 2.4.x.
- Konfigurasi NIC monitoring (promiscuous/SPAN).
- Verifikasi Zeek/Suricata/Elastic berjalan.

**Realisasi:**
- Tidak ada screenshot/`so-status` Security Onion di repo.
- Metode yang direncanakan: promiscuous mode pada NIC lab; fallback SPAN/OVS mirror atau PCAP import (`docs/design/ip_plan.md §8`).
- Panduan verifikasi sudah ditulis, termasuk `tcpdump -i <iface> -nn icmp`.

**Bukti:** belum ada — perlu screenshot SO + `ip a` + `tcpdump`.
**Status:** `[ ]`
**Blocker:** versi SO, nama interface, dan visibilitas traffic belum dikonfirmasi.
**Next:** nyalakan SO, verifikasi Zeek/Suricata, ping dari Kali, simpan screenshot Hunt/`tcpdump`.

---

## 5. Minggu 4 — Topologi, IP Plan & Struktur Repo

**Tanggal:** «...»
**Fokus:** arsitektur lab + dokumentasi.

**Rencana:**
- Gambar topologi Attacker–Target–Monitoring.
- Tentukan skema IP dan port.
- Buat `docs/design/topology.png` + `ip_plan.md`.

**Realisasi:**
- Topologi 3 VM: Attacker `192.168.56.10`, Target `192.168.56.20`, Monitoring `192.168.56.30`.
- Target menjalankan Mosquitto `:1883` (baseline) / `:8883` (TLS), bridge MQTT, Nginx `:443`, Flask `127.0.0.1:8080`, PostgreSQL `127.0.0.1:5432`; satu device `kaltafarm-01` dengan 4 metrik logis dan status pompa disimulasikan.
- Subnet host-only `192.168.56.0/24`, tanpa route ke produksi.

**Bukti:** `docs/design/topology.png`, `docs/design/ip_plan.md`
**Status:** `[x]` — draft v2 (MQTT 1883/8883, 4 metrik + status pompa); validasi IP/interface lab menyusul.
**Blocker:** nama interface dan subnet host-only aktual belum dikonfirmasi.
**Next:** sesuaikan tabel IP dengan `ip a` ketiga VM.

---

## 6. Minggu 5 — Baseline Traffic & Hardening Awal

**Tanggal:** «...»
**Fokus:** baseline + kontrol dasar.

**Rencana:**
- Capture traffic normal (ping, dashboard, MQTT telemetry/setpoint).
- Nmap baseline Target Node.
- Hardening awal: SSH, UFW, patch.

**Realisasi:**
- Rekan tim telah menjalankan baseline Nmap scan (2026-10-25: port 22 & 80 terbuka; after pindah SSH ke 2222) dan full scan Fase 2 (2026-11-13) terhadap `192.168.50.20`.
- Pada 2026-11-29 replika penuh KALTA FARM dipasang pada VM `KALTA-target` (snapshot `01-baseline-replica`), seluruh bukti **BEFORE** (`A1_A2_before_*`, `B1_before_*`, `B2_before_*`, `B3_before_*`, `B4_before_*`) berhasil ditangkap, lalu kontrol A1–A4 dan B1–B3 diterapkan & diverifikasi.

**Bukti:** `docs/blueteam/evidence/00_friend_nmap_before_20261025.txt`, `00_friend_nmap_after_20261025.txt`, `A1_A2_A3_after_sshd_config_20261129.txt`, `A4_after_fail2ban_20261129.txt`, `B1_after_ufw_status_20261129.txt`, `B2_after_ss_services_20261129.txt`, `B3_after_apt_20261129.txt`
**Status:** `[x] Selesai` — baseline + hardening awal A/B lengkap dengan bukti before/after.
**Blocker:** Tidak ada (verifikasi Nmap ulang Tahap 5 dari Kali menyusul).
**Next:** Jalankan verifikasi ulang Nmap dari Kali untuk menutup RT-01 Tahap 5.

---

## 7. Minggu 6 — Hardening Lanjutan & Dokumentasi

**Tanggal:** 2026-11-14 s.d. 2026-11-29
**Fokus:** aplikasi/data + checklist.

**Rencana:**
- Hardening API/dashboard/DB (validasi input, auth, least privilege).
- Secrets ke env; rate limit login; TLS.
- Lengkapi checklist before/after.

**Realisasi:**
- Pada 2026-11-14 rekan mengaktifkan `allow_anonymous false` parsial pada Mosquitto (user `kaltafarm`, belum ada ACL/TLS).
- Pada 2026-11-29 dilakukan audit menyeluruh atas VM `KALTA-target` dan penyempurnaan seluruh kontrol lanjutan: **B4** (rotasi semua kredensial default), **C1** (secrets env + izin `/opt/iot-dashboard` `750/640`), **C2** (3 user Mosquitto terpisah + ACL per-device + validasi bridge/API + role check), **C3** (Nginx `limit_req` HTTP 429), **C4** (PostgreSQL least privilege `iot_app` + `dashboard_ro`), **C5** (logging persisten `journald` + PostgreSQL + Nginx/Mosquitto/bridge), dan **C6** (TLSv1.3 HTTPS `:443` + MQTTS `:8883` + `COOKIE_SECURE=1` + `:1883` hanya `127.0.0.1`).
- Total kontrol tereksekusi & terverifikasi di VM Target: **14/15 selesai (8/8 inti · 2/2 tambahan risiko B4/C4 · 4/5 defence-in-depth · A5 MFA ditandai `[!] N/A` secara jujur)**. Snapshot `02-hardened-complete` diambil.

**Bukti:** `docs/blueteam/hardening_checklist.md`, seluruh file `docs/blueteam/evidence/*_before_*` & `*_after_*`
**Status:** `[x] Selesai` — seluruh kontrol Kategori A/B/C tereksekusi & terverifikasi dengan bukti before/after.
**Blocker:** Security Onion belum aktif pada host 2-VM (dicatat sebagai limitasi di C5).
**Next:** Eksekusi verifikasi ulang Tahap 5 Purple Team Loop dari Kali (`192.168.50.10`).

---

## 8. Minggu 7 — UTS Praktikum

**Tanggal:** «...»
**Fokus:** evaluasi tengah semester.

**Realisasi:**
- Tidak ada artefak lab atau berita acara di repo.
- Tidak diklaim ada aktivitas lab pada minggu ini.

**Bukti:** belum ada.
**Status:** `[!]` — tidak ada catatan yang bisa direkonstruksi.
**Next:** lampirkan berita acara/nilai jika diizinkan; jika tidak, biarkan `[!]`.

---

## 9. Minggu 8 — UTS (Tanpa Lab)

**Tanggal:** «...»
**Fokus:** UTS teori/ujian lain.

**Realisasi:**
- Tidak ada aktivitas lab yang tercatat di repo.
- Perbaikan dokumen/replika dicatat pada Minggu 9.

**Status:** `[!]` — N/A untuk lab; tidak ada bukti UTS.

---

## 10. Minggu 9 — Checkpoint Fase 1 → Fase 2

**Tanggal:** «...»
**Fokus:** presentasi progress + deklarasi tech stack + rencana Fase 2.

**Rencana:**
- Finalkan deklarasi tech stack asli → replika.
- Selesaikan minimal 8 kontrol hardening + bukti.
- Susun attack plan ≥3 skenario (≥2 kategori).
- Desain slide 6–8 halaman, ekspor PDF, upload sebelum sesi.
- Update logbook + repo.

**Realisasi (isi sesuai kondisi aktual):**
- Laporan KALTA FARM dibaca: **satu ESP32-S3**, sensor PPM/TDS, pH, suhu, level; alur **MQTT → backend/bridge → Firebase → mobile app**; role owner/petani.
- Dokumen disesuaikan: `tech_stack_declaration.md`, `hardening_checklist.md`, `control_selection.md`, `attack_plan.md`, `purple-team-log.md`, `slides-outline.md`.
- Panduan konfigurasi 3 VM dibuat: `docs/lab-setup/README.md` (IP, target, Kali, Security Onion, hardening, evidence).
- Audit host VirtualBox: laptop utama **maksimum 8 GB RAM** (1 slot terisi 8 GB), 2 core/4 thread, C: 3,4 GB free. Tiga VM live tidak layak; lab dipindahkan ke PC kedua (opsi 2A). Panduan transfer + skrip: `docs/lab-setup/portable-host-2.md`, `scripts/vbox/`.
- PC kedua terkonfirmasi: **Ryzen 7 8845HS, 16 GB RAM, 512 GB SSD**, VirtualBox terpasang, dan **3 OVA/VM sudah lengkap di laptop kedua**. Alokasi RAM/versi SO belum diketahui; kit inventaris read-only disiapkan (`E:\KALTA-transfer\KALTA-vbox-kit.zip`, `Get-KaltaInventory.ps1`). 16 GB hanya layak jika SO ≤ 6 GB.
- Uji read-only `scripts/vbox/Test-KaltaHost.ps1` di laptop utama: **FAIL** untuk RAM 7,7 GB; belum ada VM target/Kali yang dijalankan. Ini bukan bukti deployment.
- Topologi & IP plan: `docs/design/topology.png`, `docs/design/ip_plan.md` (MQTT 1883/8883).
- Starter replika di `replica/`: Flask + SQLite/PostgreSQL + Mosquitto + `mqtt_bridge.py` + `mqtt_simulator.py` + dashboard setpoint/role + config Nginx/systemd. Diuji lokal dengan SQLite (login owner/petani, dashboard 4 metrik + status pompa, setpoint 403 untuk petani, telemetry HTTP 201/401/422, bridge MQTT → 4 reading + `device_state`).
- Uji integrasi lokal dengan **Mosquitto 2.0.18**: baseline anonim publish/subscribe; bridge menerima 4 metrik; setpoint owner → bridge → MQTT retained → simulator menerima target baru; config auth menolak anonim dan ACL menolak topic device lain; config TLS hardened berhasil dengan CA lab (port uji 8885). Ini **bukan** bukti hardening VM.
- Hardening dieksekusi di VM target (`KALTA-target` Ubuntu 24.04.5 LTS, `192.168.50.20`): **14/15 kontrol selesai (8/8 inti + B4 + C4 + A3/C3/C5/C6; A5 N/A)** pada 2026-11-29.
- Bukti: 30+ file bukti before/after & log deteksi tersimpan di `docs/blueteam/evidence/` dan `docs/redteam/evidence/`, serta terindeks penuh di `docs/blueteam/hardening_checklist.md` & `docs/purple-team-log.md`.
- Slide PDF: **belum** — outline & naskah 8 slide siap (`docs/presentation-minggu9/slides-outline.md`), perlu ekspor ke `docs/presentation-minggu9/slides.pdf` dengan angka aktual 14/15 kontrol.
- Presentasi: «tanggal, pembicara».

**Status:** `[~] Sebagian` — deployment replika, 14/15 kontrol hardening + bukti before/after, dan Tahap 1–4 Purple Team Loop selesai; tersisa eksekusi manual verifikasi ulang Tahap 5 di Kali Linux serta ekspor `slides.pdf`.
**Blocker:** Verifikasi ulang serangan Tahap 5 (Nmap, Hydra, MQTT spoofing) perlu dijalankan manual dari VM Kali Linux (`192.168.50.10`); VM Security Onion belum tersedia pada host 2-VM ini.
**Next (Minggu 10–11):**
- Jalankan perintah verifikasi ulang Tahap 5 (RT-01 Nmap, RT-02 Hydra + curl burst, RT-03 MQTT 1883/8883 + API/SQLi/XSS) secara manual dari Kali (`192.168.50.10`), lalu simpan output ke `docs/redteam/evidence/`.
- Ambil log pasca-verifikasi dari Target (`fail2ban-client status sshd`, `ufw.log`, `mosquitto.log`, `nginx/iot_error.log`) dan tutup status Tahap 5 di `docs/purple-team-log.md`.
- Ekspor slide final ke `docs/presentation-minggu9/slides.pdf` dan susun Vulnerability Assessment Report Minggu 11.

---

## 10B. Minggu 10–11 — Audit Ulang VM, Penyempurnaan Hardening & Purple Team Loop

**Tanggal:** 2026-11-13 s.d. 2026-11-29
**Fokus:** Eksekusi skenario RT-01/RT-02/RT-03, audit defensif menyeluruh VM Target, remediasi celah yang terlewat, dan dokumentasi Purple Team Loop.

**Realisasi:**
- **2026-11-13 – 2026-11-15 (Rekan tim):** Menjalankan Nmap recon (`00_friend_recon_fase2_20261113.txt`, `00_friend_recon_full_20261113.txt`), Hydra brute-force SSH (`RT02_deteksi_ssh_fail2ban_20261113.txt`), dan MQTT spoofing (`RT03_deteksi_mosquitto_log_20261114.txt`), lalu menerapkan mitigasi awal (SSH 2222, fail2ban, Mosquitto `allow_anonymous false`).
- **2026-11-29 (Audit & Hardening Lengkap):**
  - Audit defensif terhadap `KALTA-target` (`00_friend_target_audit_20261129.txt`) menemukan celah yang masih terlewat: `PasswordAuthentication yes` masih override via `50-cloud-init.conf`, `PubkeyAuthentication no`, UFW over-permissive (`Anywhere ALLOW IN 192.168.50.0/24` lalu inactive saat baseline replika), `apache2` memblokir `nginx` di port 80, `mysql` tak terpakai masih aktif, 15 paket OS tertinggal, Mosquitto tanpa ACL & tanpa TLS, runtime DB memakai `iot_owner`, dan `/opt/iot-dashboard` izin `777`.
  - Seluruh bukti BEFORE diambil pada snapshot `01-baseline-replica`, lalu seluruh **14 kontrol (A1–A4, B1–B4, C1–C6)** diterapkan, diverifikasi, dan didokumentasikan otomatis per aktivitas ke `docs/blueteam/evidence/`, `docs/blueteam/hardening_checklist.md`, `docs/purple-team-log.md`, dan `docs/logbook.md`.
  - Snapshot `02-hardened-complete` diambil pada `KALTA-target`.

**Bukti:** `docs/blueteam/evidence/*_20261129.*`, `docs/redteam/evidence/RT0*_after_*`, `docs/blueteam/evidence/SO_kibana_*`, `docs/blueteam/hardening_checklist.md`, `docs/purple-team-log.md`
**Status:** `[x] Selesai` — seluruh siklus **Tahap 1–5 Purple Team Loop (RT-01, RT-02, RT-03)** selesai penuh, terverifikasi manual dari `KALTA-kali`, log target, dan Kibana `KALTA-so`.

---

## 11. Catatan perubahan

| Tanggal | Minggu | Perubahan | Oleh |
|---|---|---|---|
| 2026-10-25 | 4 & 9 | Sinkronisasi KALTA FARM/MQTT, 4 metrik + status pompa, panduan 3 VM, uji lokal Mosquitto auth/TLS | Tim |
| 2026-10-25 | 9 | Audit host 8 GB; kit transfer + inventaris VM PC kedua 16 GB (`portable-host-2.md`, `scripts/vbox/`); belum eksekusi VM | Tim |
| 2026-11-29 | 5, 6, 9–11 | Audit VM `KALTA-target`, capture seluruh bukti BEFORE & log deteksi historis, eksekusi & verifikasi **14/15 kontrol hardening (A1–A4, B1–B4, C1–C6)**, snapshot `02-hardened-complete`, pemutakhiran `hardening_checklist.md`, `purple-team-log.md`, `logbook.md`, dan `evidence/README.md` | Tim |
| 2026-11-29 | 9–11 | Pengambilan **30 screenshot asli `.png`** di `docs/blueteam/evidence/` (28 konsol Ubuntu asli `KALTA-target` via `VBoxManage screenshotpng`: 12 BEFORE + 13 AFTER + 3 deteksi RT01–RT03, ditambah 2 SS Chrome HTTPS live), disematkan ke galeri `evidence/README.md`, `hardening_checklist.md`, serta `purple-team-log.md` | Tim |
| 2026-11-29 | 3, 9–11 | Import OVA **`KALTA-so`** (Security Onion `16.04.6.5`), pemrosesan `so-import-pcap /home/analyst/capture_fase2.pcap` (`377` event Elasticsearch, `102` alert Snort Nmap + `bro_ssh`/`bro_conn` `192.168.50.10 -> 192.168.50.20`), capture screenshot konsol SO + Kibana Dashboard/Discover/Snort, snapshot `01-fase2-imported`, serta aktifkan `tcpdump` pada `KALTA-target` untuk perekaman verifikasi Tahap 5 | Tim |
| 2026-11-29 | 10–11 | Eksekusi & verifikasi ulang **Tahap 5 Purple Team Loop** dari `KALTA-kali` untuk **RT-01, RT-03, dan RT-02** (`11` screenshot + `3` `.txt` Kali di `docs/redteam/evidence/`, plus log Target & impor `kalta_tahap5_20261129.pcap` ke Kibana `KALTA-so` `250` event), menutup seluruh RT-01/RT-02/RT-03 menjadi `✅ Selesai Penuh` | Tim |
| 2026-11-29 | 14 | Perekaman & perakitan video demo live ber-caption [`docs/demo_kalta_farm_20261129.mp4`](demo_kalta_farm_20261129.mp4) (`KALTA-target`, Chrome HTTPS `:443`, `KALTA-so` Kibana) | Tim |
| 2026-11-30 | 12 & 15 | Penyusunan Incident Report sesuai standar NIST SP 800-61r2 [`docs/Incident_Report_KALTA_FARM_Kelompok15.pdf`](Incident_Report_KALTA_FARM_Kelompok15.pdf) (`INC-01` s.d. `INC-03`, Root Cause Analysis, Containment/Eradication/Recovery, & Lessons Learned) | Tim |
