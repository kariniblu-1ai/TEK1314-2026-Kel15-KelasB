# TEK1314-2026-Kel15-KelasB
Hello, Welcome to "Kelompok 15"

# Dokumentasi Pertemuan 14 — Kelompok 15 (Produk IoT KALTA FARM)

> **Catatan Kelompok:** Folder ini memuat proyek akhir simulasi SOC (**Simulated SOC Engagement — KALTA FARM**, ESP32-S3 autodosing nutrisi AB Mix) untuk **Kelompok 15 Kelas B** pada mata kuliah TEK1314 Keamanan Siber, melanjutkan implementasi penuh replika VM Target (192.168.50.20), Attacker Kali (192.168.50.10), dan Security Onion Kibana (KALTA-so).
> *(Catatan: beberapa dokumen referensi awal mencantumkan label "Kelompok 5" sesuai nama tim pemilik produk IoT KALTA FARM asli.)*

## Tautan Cepat Deliverable Pertemuan 14

- **Incident Report PDF (NIST SP 800-61r2):** [docs/Incident_Report_KALTA_FARM_Kelompok15.pdf](docs/Incident_Report_KALTA_FARM_Kelompok15.pdf)
- **Video Demo Live Ber-Caption (1280x800 MP4):** [docs/demo_kalta_farm_20261129.mp4](docs/demo_kalta_farm_20261129.mp4)
- **Hardening Checklist (14/15 Selesai):** [docs/blueteam/hardening_checklist.md](docs/blueteam/hardening_checklist.md)
- **Purple Team Loop 5 Tahap (RT-01, RT-02, RT-03 ✅):** [docs/purple-team-log.md](docs/purple-team-log.md)
- **Galeri Bukti Blue Team & Kibana SO (38 PNG + log):** [docs/blueteam/evidence/README.md](docs/blueteam/evidence/README.md)
- **Bukti Verifikasi Red Team Kali (11 PNG + 3 .txt):** [docs/redteam/evidence/README.md](docs/redteam/evidence/README.md)
- **Logbook Mingguan & Changelog:** [docs/logbook.md](docs/logbook.md)
- **Kode Replika & Konfigurasi Hardening:** [replica/](replica/)

---
# TEK1314 — Simulated SOC Engagement
## Mengamankan Backend IoT KALTA FARM (Nutrisi AB Mix)

**Kelompok:** 5 — «nama anggota»
**Produk IoT:** **KALTA FARM** — sistem autodosing nutrisi AB Mix melon; **ESP32-S3 + sensor PPM/TDS, pH, suhu, level**; data **MQTT** → backend/bridge → Firebase → aplikasi mobile owner/petani
**Repo GitHub:** «ISI: URL repo»
**Fase:** Checkpoint Fase 1 → Fase 2 (Minggu ke-9)
**Status dokumen:** replika teruji lokal; deployment 3 VM dipindahkan ke PC kedua (lihat [`docs/lab-setup/portable-host-2.md`](docs/lab-setup/portable-host-2.md)); eksekusi hardening di VM & slide PDF belum

> **Aturan emas:** seluruh scanning, eksploitasi, dan pengujian hanya dilakukan pada **Target Node replika** di lab terisolasi. Dilarang memindai atau mengeksploitasi sistem IoT asli milik Mitra/pengguna akhir.

---

## 1. Apa yang dinilai Minggu 9

| Kriteria (bobot) | Bukti yang harus ada | Lokasi |
|---|---|---|
| Pemetaan Tech Stack asli → replika (20%) | Tabel 5+ komponen dengan justifikasi parity | `docs/presentation-minggu9/tech_stack_declaration.md` |
| Ketepatan arsitektur simulasi (20%) | Diagram Attacker–Target–Monitoring + skema IP | `docs/design/topology.png`, `docs/design/ip_plan.md` |
| Progres hardening nyata (30%) | ≥8 kontrol, min. 2 per kategori A/B/C, bukti before/after | `docs/blueteam/hardening_checklist.md` + `evidence/` |
| Rencana Attack Plan Fase 2 (20%) | ≥3 skenario, ≥2 kategori, tools eksplisit, target jelas | `docs/redteam/attack_plan.md` |
| Kerja sama & pembagian peran (10%) | Pembagian pembicara + transisi rapi | `docs/presentation-minggu9/slides-outline.md` |

**Penting:** yang dinilai adalah **kejelasan rencana + bukti progres**, bukan eksekusi penuh. Eksekusi lengkap Purple Team Loop baru menjadi Vulnerability Assessment Report pada Minggu ke-11.

---

## 2. Status deliverable

| # | Deliverable | File | Status |
|---|---|---|---|
| 1 | Slide presentasi (PDF, 6–8 halaman) | `docs/presentation-minggu9/slides.pdf` | **Belum** — outline & naskah 8 slide sudah siap |
| 2 | Deklarasi Tech Stack | `docs/presentation-minggu9/tech_stack_declaration.md` | **Draft v3** — disesuaikan dengan laporan KALTA FARM; beberapa kolom «konfirmasi» |
| 3 | Hardening checklist + bukti | `docs/blueteam/hardening_checklist.md` | **Rencana selesai** — 0/15 dieksekusi |
| 4 | Dasar pemilihan kontrol | `docs/blueteam/control_selection.md` | **Selesai** — metodologi NIST/CIS/OWASP + risk scoring |
| 5 | Attack plan Fase 2 | `docs/redteam/attack_plan.md` | **Rencana selesai** — 4 skenario + 1 cadangan |
| 6 | Starter replika target | `replica/` | **Selesai & teruji lokal (SQLite + Mosquitto 2.0.18, baseline/auth/TLS + bridge)** — belum dipasang di VM |
| 7 | Panduan konfigurasi 3 VM | `docs/lab-setup/README.md` | **Selesai** — langkah target/Kali/SO + hardening |
| 8 | Logbook Minggu 1–9 | `docs/logbook.md` | **Sebagian** — minggu tanpa bukti ditandai jujur; nama/tanggal perlu diisi |
| 9 | Topologi + IP plan | `docs/design/topology.png`, `docs/design/ip_plan.md` | **Draft v2** — MQTT 1883/8883; sesuaikan dengan lab aktual |
| 10 | Purple Team Log | `docs/purple-team-log.md` | **Template siap** — diisi mulai Minggu 10 |
| 11 | Bukti hardening & serangan | `docs/blueteam/evidence/`, `docs/redteam/evidence/` | **Kosong** — ikuti protokol capture |

---

## 3. Struktur repo

```
soc-iot-pbl/
├── README.md
├── docs/
│   ├── logbook.md
│   ├── purple-team-log.md
│   ├── design/
│   │   ├── topology.png
│   │   └── ip_plan.md
│   ├── lab-setup/
│   │   ├── README.md                ← langkah konfigurasi 3 VM
│   │   └── portable-host-2.md       ← transfer/inventaris lab PC kedua
│   ├── presentation-minggu9/
│   │   ├── slides.pdf                  ← upload sebelum sesi (belum dibuat)
│   │   ├── slides-outline.md
│   │   └── tech_stack_declaration.md
│   ├── blueteam/
│   │   ├── hardening_checklist.md
│   │   ├── hardening_runbook.md
│   │   ├── control_selection.md
│   │   └── evidence/
│   │       └── README.md
│   └── redteam/
│       ├── attack_plan.md
│       └── evidence/
│           └── README.md
├── replica/                            ← starter backend IoT
│   ├── app.py
│   ├── seed.py
│   ├── mqtt_bridge.py                  ← MQTT → database + setpoint
│   ├── mqtt_simulator.py               ← simulator ESP32-S3
│   ├── simulator.py                    ← fallback HTTP
│   ├── mosquitto/                      ← baseline + hardened config/ACL
│   ├── templates/
│   ├── static/
│   └── deploy/
└── scripts/
    ├── make_topology.py
    ├── baseline_nmap.sh
    └── vbox/                          ← kit transfer PC kedua
        ├── README.md
        ├── Test-KaltaHost.ps1
        ├── Get-KaltaInventory.ps1
        ├── New-KaltaLab.ps1
        └── Export-KaltaSoc.ps1
```

---

## 4. Ringkasan keputusan teknis

| Komponen | Target Node replika |
|---|---|
| OS | Ubuntu Server 22.04 LTS |
| Broker MQTT | Eclipse Mosquitto 2.x (`1883` baseline, `8883` TLS) |
| Backend/bridge | Python 3.10 + `paho-mqtt` (`mqtt_bridge.py`) |
| Web server | Nginx (TLS, rate limit, log) |
| Aplikasi | Python 3.10 + Flask + Gunicorn |
| Database | PostgreSQL 14/15 (SQLite untuk quick start) |
| Dashboard | Flask/Jinja + SVG sparkline, login session, role owner/petani |
| Protokol sensor | **MQTT/JSON** (utama) + HTTP REST/JSON fallback |
| Device | Satu `kaltafarm-01` dengan 4 metrik logis: PPM/TDS, suhu, pH, level; status pompa |
| Data | Dummy 24 jam, interval 15 menit |
| Auth dashboard | Session + password hash, role owner/petani |
| Auth device | MQTT username/password + ACL setelah hardening; API key untuk fallback HTTP |

**Data flow:** ESP32-S3/simulator → MQTT → `mqtt_bridge.py` → PostgreSQL → web dashboard. Setpoint dari dashboard → PostgreSQL → bridge → topic MQTT `setpoint`.

---

## 5. Rencana hardening — 8 inti + 2 risiko

| Kategori | Kontrol inti | Jumlah |
|---|---|---|
| **A. Access & Authentication** | A1 root off · A2 key-only SSH · A4 fail2ban | 3 |
| **B. Service & Attack Surface** | B1 UFW · B2 disable service · B3 patch | 3 |
| **C. Data & Application** | C1 secrets env · C2 MQTT ACL + validasi input & otorisasi | 2 |
| **Tambahan risiko** | B4 hapus default credential · C4 least-privilege DB | 2 |
| **Total target** | | **10** |

**Kenapa 8 + 2?** 8 inti memenuhi minimum 3/3/2 dari panduan. B4 dan C4 ditambahkan berdasarkan **risk assessment** (likelihood × impact) dan attack plan — bukan daftar acak. Metodologi lengkap: [`docs/blueteam/control_selection.md`](docs/blueteam/control_selection.md).

Kontrol defence-in-depth opsional: A3 (port SSH), A5 (MFA), C3 (rate limit), C5 (logging), C6 (TLS). **C6 sangat disarankan** karena MQTT baseline plaintext; total checklist 15.

---

## 6. Urutan kerja menuju Minggu 9

### Step 0 — Konfirmasi brief & stack asli (30 menit)
Isi kolom «konfirmasi» di `tech_stack_declaration.md`: OS backend, web server, framework, database, auth device, dan dashboard asli. Jika berbeda, ganti komponen replika yang setara.

### Step 1 — Bangun 3 VM di host yang memadai (1–2 hari)
- **Host total:** 32 GB RAM direkomendasikan (24 GB kondisional), 6 core/12 thread, 300–400 GB disk bebas.
- **Host 16 GB:** hanya untuk SO dari OVA lama ≤ 6 GB + target 3 GB + Kali 2 GB; SO 2.4 resmi 16 GB tidak muat. Cek dulu dengan `scripts/vbox/Get-KaltaInventory.ps1`.
- **Target:** Ubuntu Server 22.04, 2 vCPU, 4 GB RAM, disk 40 GB.
- **Attacker:** Kali Linux, 2 vCPU, 4 GB RAM, disk 40 GB.
- **Monitoring:** Security Onion 2.4.x, 4 vCPU, 16 GB RAM (ideal), 2 NIC, disk 200 GB.
- Jaringan host-only `192.168.56.0/24`, tanpa route ke produksi.
- Snapshot `baseline-clean` sebelum hardening.
- Laptop utama maksimal 8 GB RAM: ikuti [`docs/lab-setup/portable-host-2.md`](docs/lab-setup/portable-host-2.md) untuk memindahkan lab ke PC kedua.

### Step 2 — Jalankan replika di Target (2–3 jam)
Ikuti panduan langkah-per-langkah: **[`docs/lab-setup/README.md`](docs/lab-setup/README.md)**.

Ringkasnya:
```bash
cd replica
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# ganti SECRET_KEY, DEVICE_API_KEY, ADMIN_PASSWORD, PETANI_PASSWORD
python seed.py

# terminal 1 — dashboard
flask --app app run --host 127.0.0.1 --port 8080

# terminal 2 — bridge MQTT
python mqtt_bridge.py

# terminal 3 — simulator (dari Kali, ganti host ke 192.168.56.20)
python mqtt_simulator.py --host 127.0.0.1 --interval 5
```
Login dengan `ADMIN_USER`/`ADMIN_PASSWORD` dari `.env` (default `admin`/`admin123`) atau `PETANI_USER`/`PETANI_PASSWORD` (default `petani`/`petani123`). Jika password diganti, pakai password baru.

Untuk PostgreSQL + Mosquitto + Nginx + systemd, ikuti `replica/README.md` bagian 3–5 dan `docs/lab-setup/README.md`.

### Step 3 — Baseline ping & nmap dari Attacker (30 menit)
Ini bukti awal yang diminta:
```bash
# Dari Kali
ping -c 4 192.168.56.20
nmap -sS -sV -p 22,2222,80,443,1883,8883,8080,5432 \
  -oA docs/blueteam/evidence/nmap_before 192.168.56.20
# Baseline MQTT: anonim harus berhasil
timeout 5 mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v
```
Screenshot hasil ping + nmap + MQTT. Simpan output `.nmap/.gnmap/.xml` dan `.png`.
Lalu cek dari Security Onion:
```bash
sudo tcpdump -i <iface-lab> -nn icmp
```
Pastikan ping/scan terlihat. Jika tidak, gunakan fallback PCAP import (`ip_plan.md §8`).

### Step 4 — Hardening 10 kontrol + bukti (5–7 jam)
Ikuti [`hardening_runbook.md`](docs/blueteam/hardening_runbook.md). Urutan aman:
1. A2 key SSH → A1 root off → A3 (opsional) → A4 fail2ban.
2. B1 UFW (allow SSH dulu) → B2 disable service → B3 patch → B4 hapus default cred.
3. C1 secrets → C2 MQTT ACL + validasi/otorisasi → C4 least privilege DB → C6 TLS → C3/C5 jika waktu.
Setiap kontrol: **before screenshot → config → verify → after screenshot → update checklist**.

### Step 5 — Nmap after + demo Security Onion (1 jam)
```bash
nmap -sS -sV -p 22,2222,80,443,1883,8883,8080,5432 \
  -oA docs/blueteam/evidence/nmap_after 192.168.56.20
```
Bandingkan port before vs after (1883/8080/5432 tertutup; 443/8883 TLS). Simpan screenshot SO Hunt (`event.dataset: zeek.conn and source.ip: 192.168.56.10` dan `event.dataset: zeek.mqtt`).

### Step 6 — Desain slide, ekspor PDF, upload (1 hari)
- Isi `slides-outline.md` ke Canva/PowerPoint (16:9).
- Ekspor **PDF**, bukan `.pptx`.
- Upload ke `docs/presentation-minggu9/slides.pdf` **sebelum sesi dimulai**.
- Cek repo dapat diakses publik atau dosen sudah diundang sebagai collaborator.

---

## 7. Definition of Done (Minggu 9)

- [ ] Tabel tech stack terisi lengkap dan disetujui Lead + Red + Blue.
- [ ] Topologi & IP plan sesuai lab aktual (bukan hanya contoh).
- [ ] **Minimal 8 kontrol** (target 10) berstatus `Selesai` dengan bukti before/after.
- [ ] Output `nmap` before vs after menunjukkan pengurangan port terbuka (termasuk 1883/8080/5432).
- [ ] MQTT anonim ditolak setelah hardening; ACL bridge/device/dashboard terbukti.
- [ ] Security Onion terbukti aktif memantau traffic lab (screenshot + timestamp).
- [ ] Attack plan memuat **4 skenario** (min. 2 kategori) + tools + target + ekspektasi deteksi.
- [ ] Slide PDF 6–8 halaman sudah di GitHub sebelum sesi.
- [ ] Logbook Minggu 1–9 terisi (realisasi + bukti, bukan hanya rencana).
- [ ] Commit message deskriptif, mis. `docs: add minggu-9 slides, hardening checklist, and red team attack plan`.
- [ ] Repo publik / dosen sudah diundang sebagai collaborator.

---

## 8. Prinsip keselamatan & etika

1. **Hanya replika.** Target Node adalah VM lab, bukan server produksi.
2. **Data dummy.** Tidak ada data Mitra, kredensial asli, atau PII.
3. **Terisolasi.** Jaringan host-only; tidak ada route ke jaringan Mitra.
4. **Terkontrol.** DoS maksimal 1 skenario, durasi dibatasi, dan dihentikan jika layanan tidak stabil.
5. **Snapshots.** Ambil snapshot sebelum setiap perubahan besar agar bisa rollback.
6. **Sanitasi bukti.** Blur password, token, key, dan data sensitif pada screenshot.
7. **Izin.** Scanning/exploit hanya pada aset yang disediakan untuk praktikum.

---

## 9. Brief: sudah dikonfirmasi vs masih dibutuhkan

### Sudah dikonfirmasi dari laporan KALTA FARM
| Info | Jawaban |
|---|---|
| Produk | Autodosing nutrisi AB Mix melon, greenhouse KALTA FARM |
| Hardware | ESP32-S3 + TDS/PPM, pH, suhu DS18B20, level, relay/pompa, TFT |
| Protokol asli | MQTT → backend/bridge → Firebase |
| Dashboard asli | Aplikasi mobile owner/petani (belum diimplementasikan) |
| Target replica | Ubuntu 22.04 + Mosquitto + Flask + PostgreSQL + web dashboard |
| Lab | 3 VM: Security Onion, Ubuntu target, Kali attacker |
| Data | Dummy |
| Limitasi | Firebase → PostgreSQL; mobile app → web dashboard; sensor disimulasikan |

### Masih dibutuhkan
| Info | Jawaban |
|---|---|
| Nama kelompok & anggota | «...» |
| Peran Lead/Red/Blue | «...» |
| Tanggal presentasi | «...» |
| OS/backend asli di VPS/cloud | «...» |
| Versi Security Onion & hypervisor | «...» |
| Apakah topologi/IP contoh disetujui? | «Ya/Tidak, ubah: ...» |

---

## 10. Timeline kerja

| Hari | Aktivitas | Output |
|---|---|---|
| H-7 | Konfirmasi brief, finalkan tech stack | `tech_stack_declaration.md` |
| H-6 | Bangun 3 VM + replika jalan | VM + dashboard |
| H-5 | Ping/nmap baseline + snapshot | `evidence/nmap_before.*`, screenshot |
| H-4 | Hardening 8 inti + B4 + C4 | Minimal 10 kontrol selesai |
| H-3 | Nmap after + demo SO | `evidence/nmap_after.*`, screenshot SO |
| H-2 | Isi slide + latihan 20 menit | Draft PDF |
| H-1 | Ekspor PDF, upload, cek akses repo | `slides.pdf` di GitHub |
| Hari-H | Presentasi + live demo | Nilai checkpoint |

---

## 11. Referensi

- Panduan PBL Pertemuan 9 TEK1314 2026–2027 (dokumen utama).
- NIST SP 800-53 Rev. 5 — Security and Privacy Controls.
- NIST SP 800-61r2 — Computer Security Incident Handling Guide.
- CIS Benchmarks — Ubuntu Linux 22.04, PostgreSQL.
- OWASP ASVS 4.0 & OWASP Top 10 2021.
- MITRE ATT&CK — teknik yang dipetakan pada `attack_plan.md`.
- Security Onion Documentation — Hunt, Zeek, Suricata, PCAP.
