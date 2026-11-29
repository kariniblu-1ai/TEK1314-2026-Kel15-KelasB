# Dasar Pemilihan Kontrol Hardening

**Tujuan:** menjelaskan **mengapa** setiap kontrol dipilih, bukan sekadar daftar dari Google. Dokumen ini menjawab pertanyaan dosen: *"Kontrolnya tahu dari mana?"*

**Konteks:** replika backend **KALTA FARM** — satu ESP32-S3 (PPM/TDS, pH, suhu, level) → **MQTT** → bridge → PostgreSQL → web dashboard; role owner/petani.

---

## 1. Metode 5 langkah

### Langkah 1 — Inventaris aset & data flow

| Aset | Lokasi | Nilai |
|---|---|---|
| Data sensor PPM/pH/suhu/level | PostgreSQL | Keputusan dosing AB Mix |
| Kredensial dashboard & MQTT | tabel `users`, `.env`, `/etc/mosquitto/passwd` | Akses admin/device |
| API key device (fallback HTTP) | `.env` / header | Kontrol ingestion data |
| Broker MQTT & topic | Mosquitto | Integritas/ketersediaan data |
| Web dashboard & API | Nginx → Flask | Ketersediaan & integritas layanan |
| SSH & OS | Ubuntu Server | Akses penuh ke server |
| Log | journald/Nginx/PostgreSQL/Mosquitto | Deteksi & forensik |

**Data flow:** ESP32-S3/simulator → MQTT `kaltafarm/kaltafarm-01/telemetry` → `mqtt_bridge.py` → PostgreSQL → dashboard (session login); setpoint dashboard → PostgreSQL → bridge → MQTT `setpoint`.

### Langkah 2 — Threat modeling (STRIDE)

| Ancaman STRIDE | Contoh pada sistem ini | Skenario Red Team |
|---|---|---|
| **S**poofing | Device/topic MQTT palsu mengirim PPM/pH/suhu; session/API key dicuri | RT-02, RT-03, RT-04 |
| **T**ampering | Data sensor atau setpoint diubah | RT-03 |
| **R**epudiation | Tidak ada log login/telemetry/MQTT | RT-02, RT-03 |
| **I**nformation disclosure | HTTP/MQTT plaintext; DB terbuka; error verbose | RT-01, RT-04 |
| **D**enial of service | Flood login/API; layanan monitoring mati | RT-05 |
| **E**levation of privilege | Default admin; SQLi; role DB terlalu luas | RT-02, RT-03 |

### Langkah 3 — Baseline dari standar

| Sumber | Bagian yang dipakai |
|---|---|
| **NIST SP 800-53 Rev. 5** | AC-2 (account management), AC-3 (access enforcement), AC-6 (least privilege), AC-7 (unsuccessful login), AC-17 (remote access), AU-2/AU-12 (audit), SC-7 (boundary protection), SC-8 (transmission confidentiality), SI-2 (flaw remediation), SI-10 (input validation), RA-5 (vulnerability scanning) |
| **NIST SP 800-61r2** | Preparation, Detection & Analysis, Containment/Eradication/Recovery, Post-Incident |
| **CIS Ubuntu Linux 22.04 Benchmark** | SSH config, UFW, updates, unnecessary services, file permissions |
| **CIS PostgreSQL Benchmark** | Role/privilege, `pg_hba.conf`, `listen_addresses`, authentication |
| **OWASP ASVS 4.0** | V2 authentication, V3 session, V4 access control, V5 validation, V7 logging, V9 communication |
| **OWASP Top 10 2021** | A01 broken access control, A03 injection, A05 misconfiguration, A07 auth failures, A09 logging |
| **Vendor docs** | OpenSSH, Nginx, PostgreSQL, Mosquitto, Flask security |

### Langkah 4 — Petakan ancaman → kontrol → skenario → bukti

| ID | Kontrol | Ancaman yang ditutup | Referensi utama | Skenario | Prioritas |
|---|---|---|---|---|---|
| A1 | Root login off | Brute-force root | CIS Ubuntu 5.2.x; NIST AC-6 | RT-02 | P0 |
| A2 | SSH key-only | Password guessing | CIS Ubuntu 5.2.x; NIST IA-5 | RT-02 | P0 |
| A3 | Ganti port SSH | Noise scan | CIS Ubuntu 5.2.x (defence in depth) | RT-01 | P2 |
| A4 | fail2ban | Brute-force berulang | NIST AC-7; CIS Ubuntu | RT-02 | P0 |
| A5 | MFA dashboard | Session theft | NIST IA-2; OWASP ASVS V2 | RT-02 | P2 |
| B1 | UFW whitelist | Ekspos DB/API | NIST SC-7; CIS Ubuntu | RT-01 | P0 |
| B2 | Disable service | Permukaan serang | CIS Ubuntu 2.x | RT-01 | P1 |
| B3 | Patch OS | CVE known | NIST SI-2; CIS Ubuntu 1.x | RT-01/02 | P0 |
| B4 | Hapus default cred | Akses langsung | NIST AC-2; OWASP A05 | RT-02/03 | P0 |
| C1 | Secrets di env | Kebocoran kredensial | OWASP ASVS V6; NIST SC-12 | RT-03/04 | P0 |
| C2 | Validasi input, otorisasi, **MQTT ACL** | SQLi/XSS/IDOR/MQTT spoof | OWASP ASVS V4/V5; NIST SI-10/AC-3 | RT-03 | P0 |
| C3 | Rate limit login | Brute-force | NIST AC-7; OWASP A07 | RT-02/05 | P1 |
| C4 | Least privilege DB | Eskalasi via SQLi/cred | NIST AC-6; CIS PostgreSQL | RT-03 | P0 |
| C5 | Logging | Buta deteksi/forensik | NIST AU-2/AU-12; OWASP A09 | Semua | P1 |
| C6 | TLS | Sniffing/session theft (HTTP/MQTT) | NIST SC-8; OWASP ASVS V9 | RT-04 | P2 |

### Langkah 5 — Prioritaskan dengan risiko

**Skor risiko = likelihood × impact** (1–5 each).

| Kontrol tambahan | Likelihood | Impact | Skor | Keputusan |
|---|---:|---:|---:|---|
| B4 default credential | 5 | 5 | 25 | **Wajib** — direct admin access |
| C4 least privilege DB | 4 | 5 | 20 | **Wajib** — membatasi dampak SQLi/cred theft |
| C5 logging | 5 | 4 | 20 | Prioritas — tanpa log, deteksi tidak mungkin |
| C3 rate limit | 4 | 3 | 12 | Prioritas — brute-force |
| C6 TLS | 4 | 4 | 16 | Prioritas — sniffing |
| A3 port SSH | 3 | 2 | 6 | Defence in depth |
| A5 MFA | 2 | 5 | 10 | Defence in depth (effort tinggi) |

---

## 2. Mengapa rencananya 8 inti (3/3/2)?

Contoh pembagian yang diminta: **Access & Auth 3, Service & Attack Surface 3, Data & App 2**. Alasannya:

| Kategori | Fokus | Kontrol inti |
|---|---|---|
| **A. Access & Authentication** | Siapa yang boleh masuk | A1 root off, A2 key-only, A4 fail2ban |
| **B. Service & Attack Surface** | Apa yang terlihat dari luar | B1 UFW, B2 disable service, B3 patch |
| **C. Data & Application** | Apa yang terjadi setelah masuk | C1 secrets, C2 validasi/otorisasi + MQTT ACL |

Ini memenuhi **minimum 8 kontrol dan minimal 2 per kategori** sesuai panduan.

### Tambahan berbasis risiko (bukan asal tambah)

| Kontrol | Alasan ditambahkan | Bukti pendukung |
|---|---|---|
| **B4** hapus default credential | Password `admin123`/`petani123` dan DB default adalah jalan masuk termudah; MQTT anonim ditutup oleh C2. Muncul di RT-02/RT-03 | `evidence/B4_*` |
| **C4** least privilege DB | Jika API terkena SQLi atau kredensial DB bocor, role terbatas mencegah `DROP`/baca semua tabel | `evidence/C4_*` |

**Target eksekusi yang disarankan: 10 kontrol** = 8 inti + B4 + C4. Sisanya (A3, A5, C3, C5, C6) adalah *defence in depth* yang boleh ditambahkan jika waktu memungkinkan.

> Ini jawaban untuk komentar dosen: 8 inti berasal dari **baseline NIST/CIS/OWASP**; tambahan berasal dari **risk assessment dan attack plan**, bukan dari daftar acak di Google.

---

## 3. Traceability: kontrol → serangan → bukti

| Skenario | Kontrol yang mencegah/mendeteksi | Bukti yang harus ada |
|---|---|---|
| RT-01 Recon | B1, B2, B3, A3 | nmap before/after, `ufw status`, `ss -tulpn` |
| RT-02 Brute-force | A1, A2, A4, C3, B4 | auth.log, fail2ban status, login default gagal |
| RT-03 Web/API/MQTT | C1, C2, C4, B4, C5, C6 | input validation, MQTT ACL, role DB, log telemetry, uji SQLi/XSS/IDOR/hijack |
| RT-04 ARP spoof | C6, C2, segmentasi, C5 | PCAP plaintext vs TLS (HTTP/MQTT), Zeek ARP |
| RT-05 DoS | B1, C3, SYN cookies | latency before/after, alert SO |

---

## 4. Kalimat singkat untuk menjawab dosen

> "Kami tidak memilih kontrol dari Google. Kami mulai dari aset dan data flow, lalu threat model STRIDE. Baseline-nya kami ambil dari NIST SP 800-53, CIS Benchmark Ubuntu/PostgreSQL, dan OWASP ASVS. Setelah itu kami memetakan setiap kontrol ke skenario serangan dan memberi prioritas berdasarkan likelihood × impact. Karena itu 8 kontrol inti kami 3/3/2, lalu kami menambahkan B4 dan C4 karena risk assessment menunjukkan keduanya berdampak tinggi. Setiap kontrol punya bukti before/after."

---

## 5. Referensi

- NIST SP 800-53 Rev. 5 — Security and Privacy Controls: <https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final>
- NIST SP 800-61r2 — Incident Handling Guide: <https://csrc.nist.gov/pubs/sp/800/61/r2/final>
- CIS Benchmarks: <https://www.cisecurity.org/cis-benchmarks>
- OWASP ASVS: <https://owasp.org/www-project-application-security-verification-standard/>
- OWASP Top 10: <https://owasp.org/www-project-top-ten/>
- Ubuntu Security Notices: <https://ubuntu.com/security/notices>
- OpenSSH manual: <https://www.openssh.com/manual.html>
- PostgreSQL documentation: <https://www.postgresql.org/docs/current/>
- Nginx documentation: <https://nginx.org/en/docs/>
- Mosquitto documentation: <https://mosquitto.org/documentation/>
- Flask security considerations: <https://flask.palletsprojects.com/en/stable/web-security/>
