# Slide Outline & Naskah Presentasi — Minggu 9

**Durasi:** 20 menit presentasi + 5 menit Q&A
**Jumlah slide:** 8 (maks. 8 sesuai panduan)
**Format akhir:** PDF 16:9, upload ke `docs/presentation-minggu9/slides.pdf` **sebelum sesi**
**Status:** outline + teks + angka bukti VM aktual siap (diperbarui 2026-11-29: **14/15 kontrol selesai**); tinggal ekspor ke `slides.pdf` & tempel output verifikasi ulang Kali Tahap 5

> Ganti semua `«...»` dengan data aktual. Jangan tampilkan klaim tanpa bukti.

---

## Pembagian waktu & pembicara

| Slide | Topik | Durasi | Pembicara |
|---|---|---|---|
| 1 | Judul & tim | 1 menit | Lead |
| 2 | Konteks proyek IoT | 2 menit | Lead / Product |
| 3 | Deklarasi tech stack & replikasi | 3 menit | Lead + Blue |
| 4 | Arsitektur simulasi | 3 menit | Blue (Network) |
| 5 | Progres hardening | 4 menit | Blue (Defender) |
| 6 | Baseline + live demo SO | 4 menit | Blue (Monitoring) |
| 7 | Attack plan Fase 2 | 2 menit | Red Team |
| 8 | Kendala, pembelajaran, next | 1 menit | Lead |
| **Total** | | **20 menit** | |

**Transisi:** Lead membuka; Blue mengambil slide 4–6; Red slide 7; Lead menutup. Saat Q&A, pertanyaan diarahkan ke pemilik topik.

---

## Slide 1 — Judul & Tim

**Judul:**
> Simulated SOC Engagement:
> Mengamankan Backend IoT KALTA FARM

**Subjudul:**
> Autodosing nutrisi AB Mix · ESP32-S3 + MQTT + dashboard | TEK1314 Keamanan Siber | Kelompok 5

**Isi:**
- **KALTA FARM** — sistem autodosing nutrisi AB Mix untuk budidaya melon di greenhouse
- Tim: Lead «Nama» · Red Team «Nama» · Blue Team «Nama»
- «Tanggal presentasi»

**Visual:** screenshot dashboard replika atau mini-topologi. Jangan penuhi slide dengan teks.

**Naskah (30–60 detik):**
> "Selamat pagi. Kami Kelompok 5, tim SOC untuk KALTA FARM, sistem autodosing nutrisi AB Mix berbasis ESP32-S3 dengan sensor PPM/TDS, pH, suhu, dan level. Hari ini kami menunjukkan apa yang kami lindungi, sejauh mana hardening replika kami, dan rencana serangan Fase 2."

---

## Slide 2 — Konteks Proyek IoT

**Judul:** Apa yang kami lindungi?

**Isi (4 bullet):**
- **Produk:** KALTA FARM — autodosing nutrisi AB Mix; **ESP32-S3 + sensor PPM/TDS, pH, suhu, level**.
- **Pengguna:** **owner** (pemantauan + setpoint) dan **petani** (pemantauan); **data:** nilai sensor, riwayat, setpoint, kredensial.
- **Alur data:** ESP32-S3 → **MQTT** → backend/bridge → Firebase → aplikasi mobile.
- **Mengapa penting:** data dipakai untuk keputusan dosing; data palsu atau dashboard down = dosis salah/operasi terhenti.

**Scope statement (banner bawah):**
> Fokus: **infrastruktur backend** (Mosquitto, bridge, database, Nginx, Flask, dashboard). Sensor fisik dan sistem Mitra tidak diuji.

**Visual:** diagram: ESP32-S3 → MQTT → bridge → Firebase/DB → mobile/web dashboard. Tandai area yang diuji dengan border merah.

**Naskah (2 menit):**
> "KALTA FARM mengelola nutrisi AB Mix secara otomatis. ESP32-S3 membaca PPM, pH, suhu, dan level, lalu mengirim data lewat MQTT ke backend/bridge dan Firebase; owner dan petani memantau lewat aplikasi mobile. Yang kami lindungi bukan hanya data, tetapi kepercayaan pada data itu: kalau penyerang bisa memalsukan nilai sensor atau setpoint, pompa bisa mengambil keputusan yang salah. Karena itu fokus kami adalah backend: broker MQTT, bridge, database, dashboard, dan jalur datanya."

---

## Slide 3 — Deklarasi Tech Stack & Replikasi

**Judul:** Dari sistem asli ke Target Node replika

**Tabel (5 baris):**

| Komponen | Proyek IoT asli (laporan KALTA FARM) | Replika Target Node |
|---|---|---|
| OS | Linux VPS «konfirmasi» | Ubuntu Server 22.04 LTS |
| Protokol | **MQTT** (ESP32-S3 → bridge) | **Mosquitto** (1883 baseline / 8883 TLS) |
| Backend | Backend/bridge → Firebase | Python bridge → PostgreSQL |
| Database | **Firebase** (managed) | PostgreSQL 14/15 *(limitasi)* |
| Dashboard | **Aplikasi mobile** owner/petani | Web dashboard Flask/Jinja, role owner/petani |

**Banner:**
> Protokol MQTT & role sama · Firebase/mobile diganti komponen lab yang setara · data dummy · **risiko ke Mitra = nol**

**Visual:** tabel + panah "replikasi" + stempel "REPLICA / DUMMY DATA".

**Naskah (3 menit):**
> "Kami tidak menguji sistem asli. Kami membangun replika dengan pola yang sama: Linux, MQTT, broker Mosquitto, backend/bridge, database, dashboard login, dan role owner/petani. Yang berbeda: Firebase kami ganti PostgreSQL karena layanan managed tidak bisa direplikasi penuh, dan aplikasi mobile kami ganti web dashboard karena mobile app belum dibuat. Kami sebut ini limitasi, bukan klaim parity sempurna. Yang penting, protokol MQTT dan alur data sensor tetap sama, sehingga serangan seperti topic hijack dan spoofing relevan."

**Antisipasi pertanyaan:** "Kenapa tidak langsung test sistem asli?" → "Dilarang panduan dan berisiko; replika memberi validitas teknis tanpa risiko."

---

## Slide 4 — Arsitektur Simulasi

**Judul:** Topologi lab: Attacker — Target — Monitoring

**Isi:**
- Jaringan internal terisolasi VirtualBox **`dmz` (`192.168.50.0/24`)** *(rancangan awal Minggu 4: `192.168.56.0/24`)*, tanpa route ke sistem Mitra/produksi.
- **Attacker** `192.168.50.10` (`KALTA-kali`) — Kali Linux (Nmap, Hydra, curl, mosquitto clients).
- **Target** `192.168.50.20` (`KALTA-target` / Ubuntu 24.04.5 LTS) — **Mosquitto `:8883` TLS** (`:1883` localhost-only) + bridge + **Nginx `:443` TLS** (`:80` redirect 301) + Flask `:8080` (localhost) + PostgreSQL 16 `:5432` (localhost) + SSH `:2222` (key-only + fail2ban).
- **Monitoring:** Rancangan 3-VM memakai Security Onion (`192.168.56.30`); pada implementasi 2-VM host ini monitoring menggunakan **log lokal persisten pada Target** (`ufw.log`, `journald`/`auth.log`, `fail2ban.log`, `mosquitto.log`, Nginx `iot_access.log`/`iot_error.log`, `kalta-mqtt-bridge`, PostgreSQL) — dicatat jujur sebagai limitasi RAM host.

**Visual:** `docs/design/topology.png`. Beri label IP besar; merah = jalur serangan, hijau = mirror/log.

**Naskah (3 menit):**
> "Lab kami tiga VM. Attacker di .10, Target di .20, Security Onion di .30. Target menjalankan Mosquitto di 1883 untuk baseline dan 8883 setelah TLS, bridge MQTT ke PostgreSQL, Nginx di 443, Flask di localhost:8080, dan PostgreSQL di localhost:5432 — jadi port internal tidak terekspos. Security Onion melihat traffic lewat «metode». Semua host-only, tidak ada jalan ke jaringan kampus atau Mitra."

**Antisipasi:** "Bagaimana isolasi dijamin?" → "Tidak ada default gateway di NIC lab, snapshot, data dummy, dan tidak ada route ke produksi."

---

## Slide 5 — Progres Hardening

**Judul:** Hardening: 14/15 kontrol selesai (8/8 inti + 2 risiko + 4 defence-in-depth)

**Isi kiri — progress:**
> **8/8 inti selesai** · **2/2 tambahan risiko (B4, C4) selesai** · **4/5 defence-in-depth selesai** (A5 MFA `[!] N/A`)
> Snapshot VM tersedia: `pre-audit-friend` → `01-baseline-replica` → `02-hardened-complete`

**Isi kanan — checklist ringkas:**

| Kategori | Kontrol | Status |
|---|---|---|
| **A. Access & Auth** | A1 root off · A2 key-only (Ed25519) · A3 port 2222 · A4 fail2ban (`mode=aggressive`) · A5 MFA (`N/A`) | ✅ 4/5 (1 N/A) |
| **B. Service & Surface** | B1 UFW (`2222/80/443/8883`) · B2 disable `apache2`/`mysql` · B3 patch 15 paket (`0 upgradable`) · B4 rotasi kredensial default | ✅ 4/4 |
| **C. Data & App** | C1 secrets env + izin `750/640` · C2 MQTT 3 user + ACL per-device + validasi · C3 rate limit `429` · C4 DB least-privilege `iot_app` · C5 persistent logging · C6 TLSv1.3 (`443` & `8883`, `1883` localhost-only) | ✅ 6/6 |

**Banner metodologi (jawaban dosen):**
> 8 inti dari **NIST SP 800-53 / CIS Benchmark / OWASP ASVS**; B4 & C4 ditambahkan dari **risk assessment** (likelihood × impact) dan attack plan — bukan daftar acak.

**Bukti yang ditunjuk (`docs/blueteam/evidence/`):**
- `sshd -T` before/after + `root` & password-only SSH ditolak (`Permission denied (publickey)`).
- `ufw status numbered` + `ss -lntp`: hanya `2222, 80, 443, 8883` terbuka di `dmz` (`192.168.50.0/24`); `1883, 8080, 5432` hanya `127.0.0.1`; `22` & `3306` mati.
- Login default `admin123`/`petani123` gagal; MQTT anonim ditolak (`not authorised`); publish lintas device (`kaltafarm-02`) ditolak ACL (`Denied PUBLISH`); payload ekstrem (`ppm=9999`) ditolak bridge; `DROP TABLE` oleh `iot_app` ditolak; burst `/login` → `HTTP 429`.
- `openssl s_client` port `443` & `8883` → `TLSv1.3`, `Verify return code: 0 (ok)`.

**Visual:** traffic-light checklist; 1–2 thumbnail screenshot dengan caption. Jangan tampilkan password/key.

**Naskah (4 menit):**
> "Kami menetapkan 8 kontrol inti, 3 di access, 3 di attack surface, 2 di data/aplikasi. Dasarnya bukan Google: kami mulai dari aset dan threat model, lalu baseline NIST, CIS, dan OWASP. Dari risk assessment, kami menambahkan B4 dan C4 karena default credential/MQTT anonim dan hak DB terlalu luas berdampak tinggi. Yang sudah selesai: «...». Buktinya: config before/after, login default gagal, MQTT anonim ditolak, dan nmap turun dari «N» ke «M» port."

---

## Slide 6 — Baseline Traffic & Live Demo Security Onion

**Judul:** Security Onion melihat apa yang terjadi di lab

**Isi kiri — baseline:**
- Traffic normal: dashboard ↔ Nginx/Flask, simulator → **MQTT `kaltafarm/#`** → bridge, admin → SSH.
- Port normal: «22/80/443/1883» sebelum hardening; «22 atau 2222 + 80/443/8883» sesudah.
- Alert normal: «0 high-severity / ...».
- Nmap before → after: «...».

**Isi kanan — demo (3 langkah):**
1. `ping -c 4 192.168.56.20` dari Attacker.
2. `nmap -sS -p 22,80,443,1883,8883,8080,5432 192.168.56.20`.
3. Buka SO **Hunt** → `event.dataset: zeek.conn and source.ip: 192.168.56.10` → tunjukkan koneksi/HTTP/MQTT.

**Fallback:** screenshot ber-timestamp + PCAP yang sudah di-import.

**Visual:** screenshot SO Hunt sebagai background, panah ke query. Siapkan tab browser yang sudah login.

**Naskah (4 menit):**
> "Ini baseline kami. Saya kirim ping dan scan dari Attacker. Di Security Onion, query ini menunjukkan koneksi dari .10 ke .20. Artinya monitoring benar-benar melihat traffic lab, bukan dashboard kosong. «Jika ada alert, tunjukkan; jika tidak, katakan deteksi masih perlu rule tambahan.»"

**Demo checklist:**
- [ ] SO UI terbuka & login.
- [ ] Query tersimpan di Hunt.
- [ ] Terminal Attacker siap.
- [ ] Screenshot cadangan di desktop.
- [ ] Tidak menampilkan data sensitif.

---

## Slide 7 — Attack Plan Fase 2

**Judul:** Rencana serangan Fase 2: 4 kategori + 1 cadangan

**Tabel:**

| ID | Kategori | Teknik | Tools | Target |
|---|---|---|---|---|
| RT-01 | Reconnaissance | Port/service/OS scan | Nmap, WhatWeb, curl | Target .20 |
| RT-02 | Exploitation | Default cred / brute-force | Hydra, Burp Intruder | SSH 22/2222, `/login` |
| RT-03 | Web/API/MQTT | SQLi, XSS, IDOR, **MQTT topic hijack/spoofing** | Burp, ZAP, sqlmap, curl, mosquitto clients | `/api/v1/*`, `kaltafarm/#` |
| RT-04 | Layer 2 | ARP spoofing + sniffing | Ettercap/Bettercap, Wireshark | LAN lab |
| RT-05 | Availability (cadangan) | SYN flood / Slowloris | hping3 | 443/80 |

**Banner:**
> Setiap serangan diuji lewat **Purple Team Loop**: Serang → Deteksi → Analisis → Respons → Verifikasi ulang.

**Visual:** tabel + loop 5 langkah melingkar; merah = Red, biru = Blue.

**Naskah (2 menit):**
> "Kami merencanakan empat skenario dari empat kategori, bukan hanya DoS. RT-01 memetakan port. RT-02 menguji default credential dan brute-force. RT-03 menyasar Web/API **dan protokol MQTT**: SQLi, XSS, IDOR, MQTT topic hijack, dan telemetry spoofing — kalau broker anonim atau API key bocor, penyerang bisa mengirim nilai PPM/pH palsu atau mencuri setpoint. RT-04 menunjukkan risiko HTTP/MQTT plaintext. Setiap skenario punya hipotesis deteksi dan kontrol mitigasi."

**Antisipasi:** "Mengapa MQTT?" → "Karena laporan KALTA FARM memakai MQTT dari ESP32-S3 ke backend; baseline kita memang anonim dan plaintext, sehingga topic hijack/spoofing adalah risiko paling relevan."

---

## Slide 8 — Kendala, Pembelajaran & Next Step

**Judul:** Apa yang sulit, apa yang dipelajari, apa berikutnya

**Tiga kolom:**

| Kendala | Pembelajaran | Next (Minggu 10–11) |
|---|---|---|
| Keterbatasan RAM host untuk menjalankan 3 VM (SO) bersamaan | Jujur pada limitasi; optimalkan log lokal persisten (UFW, fail2ban, journald, Mosquitto, Nginx, PG) & opsi PCAP import | Tutup verifikasi Tahap 5 (RT-01, RT-02, RT-03) dari Kali Linux |
| Konflik konfigurasi awal (`50-cloud-init.conf` override SSH, Apache2 blokir Nginx, UFW over-permissive) | Selalu verifikasi dengan `sshd -T`, `ss -lntp`, dan `ufw status verbose`, bukan hanya mengedit file config | Ekspor slide final `docs/presentation-minggu9/slides.pdf` |
| Firebase & mobile app belum bisa direplikasi identik | Fokus pada kesamaan protokol (MQTT + ACL + TLS), otorisasi role, dan least-privilege DB | Finalisasi Vulnerability Assessment Report Minggu 11 |

**Closing:**
> "Capaian kami: **14/15 kontrol hardening selesai (8/8 inti + B4 + C4 + A3/C3/C5/C6; A5 N/A)** dengan bukti before/after lengkap, dan Tahap 1–4 Purple Team Loop untuk RT-01/RT-02/RT-03 telah tertutup. Siap finalisasi verifikasi Tahap 5."

**Visual:** 3 kolom sederhana.

**Naskah (1 menit):**
> "Kendala terbesar kami «...», solusinya «...». Pelajaran utamanya: «...». Minggu depan kami mulai eksekusi serangan dan menutup loop mitigasi. Terima kasih."

---

# Lampiran A — Q&A yang perlu disiapkan

| Pertanyaan | Jawaban ringkas |
|---|---|
| Mengapa replika, bukan sistem asli? | Panduan melarang pengujian sistem Mitra; replika dengan kelas teknologi sama memberi validitas tanpa risiko. |
| Dari mana kontrol hardening ditentukan? | Aset → threat model STRIDE → baseline NIST SP 800-53/CIS/OWASP → risk assessment (likelihood × impact) → petakan ke attack plan. Lihat `control_selection.md`. |
| Mengapa 8 kontrol dibagi 3/3/2? | A = siapa yang masuk, B = apa yang terlihat dari luar, C = apa yang terjadi setelah masuk. 8 memenuhi minimum 2 per kategori. |
| Mengapa menambah B4 dan C4? | Default credential (admin123) adalah jalan masuk termudah; least-privilege DB membatasi dampak SQLi/credential theft. Keduanya skor risiko tinggi. |
| Bagaimana isolasi dijamin? | Host-only tanpa gateway, snapshot, data dummy, tidak ada route ke produksi. |
| Bagaimana jika SO tidak melihat traffic? | Sebut metode yang dipakai; fallback SPAN/OVS mirror atau PCAP import. Sebutkan limitasi. |
| Mengapa lab tidak live di laptop ini? | Laptop utama maksimal 8 GB RAM (1 slot, tidak bisa upgrade), jadi lab dipindahkan ke PC kedua. PC kedua 16 GB dan memakai OVA lama; 3 VM hanya layak jika SO ≤ 6 GB, target 3 GB, Kali 2 GB. Jika tidak stabil, gunakan PCAP import dan sebutkan metodenya — jangan mengklaim live monitoring. |
| Mengapa Firebase diganti PostgreSQL? | Firebase managed tidak bisa direplikasi penuh di lab; PostgreSQL memberi kontrol user/role/least privilege yang setara untuk latihan. Ini limitasi yang disebut eksplisit. |
| Mengapa satu device, bukan tiga node? | Laporan KALTA FARM memakai satu ESP32-S3 dengan beberapa sensor; replika memodelkan empat metrik logis pada satu `device_id`. |
| Apa bukti hardening berhasil? | Nmap before/after (port turun), config before/after, login default gagal, MQTT anonim ditolak, telemetry tanpa key 401, `ufw status`, `ss -tulpn`. |
| Serangan mana yang paling relevan? | RT-03 MQTT spoofing/topic hijack: dampak langsung ke data PPM/pH dan setpoint; RT-02 default credential: akses admin. |
| Bagaimana membuktikan Blue Team memitigasi? | Purple Team Loop tahap 5: serangan sama diulang dan gagal/terdeteksi setelah kontrol. |
| Apakah DoS diizinkan? | Maksimal 1 dari 3 skenario, skala lab, terkontrol, disetujui; kami memilih fokus keragaman. |
| Apa bedanya dengan Vulnerability Assessment Report? | Minggu 9 = rencana + progres; Minggu 11 = eksekusi + bukti lengkap 5 tahap. |
| Apakah SQLi pasti berhasil? | Tidak. Replika memakai ORM/parameterized query; hasil negatif juga temuan. Yang diuji adalah validasi & otorisasi. |

---

# Lampiran B — Checklist desain & upload

**Desain:**
- [ ] Rasio 16:9, 1920×1080.
- [ ] Font body ≥ 24 pt; judul ≥ 36 pt.
- [ ] Maksimal 6 bullet per slide; hindari paragraf.
- [ ] Kontras tinggi; jangan merah-hijau saja untuk status (pakai ikon/teks).
- [ ] Setiap screenshot punya caption + timestamp.
- [ ] Konsisten: merah = attacker, biru = defender, hijau = monitoring.
- [ ] Nomor slide & nama kelompok di footer.

**Upload:**
- [ ] Ekspor ke **PDF** (bukan `.pptx`).
- [ ] Cek ukuran file wajar (<20 MB).
- [ ] Simpan sebagai `docs/presentation-minggu9/slides.pdf`.
- [ ] Commit dengan pesan deskriptif.
- [ ] Push **sebelum sesi dimulai**.
- [ ] Buka file dari GitHub (bukan lokal) untuk memastikan tidak corrupt.
- [ ] Pastikan repo publik atau dosen sudah diundang.

---

# Lampiran C — Struktur 6 slide (jika diminta lebih ringkas)

- Slide 1 + 2 → judul & konteks.
- Slide 5 + 6 → hardening + baseline/demo (padatkan).
- Slide 7 + 8 → attack plan & penutup.

Jangan mengurangi: tabel tech stack, topologi, minimal 8 kontrol, dan 3+ skenario serangan.
