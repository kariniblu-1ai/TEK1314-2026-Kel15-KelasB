# IP Plan & Network Design — Lab SOC IoT KALTA FARM

**Status:** AKTUAL + DRAFT v2 — direkonsiliasi dengan implementasi VM lab (`dmz` `192.168.50.0/24`)
**Topologi:** [`topology.png`](topology.png)
**Pemilik:** Blue Team (Network)
**Terakhir diperbarui:** 2026-11-29

> **Rekonsiliasi IP Aktual Lab (2026-11-29):** Rancangan awal Minggu ke-4 (di bawah) menggunakan subnet contoh `192.168.56.0/24`. Pada implementasi VM aktual VirtualBox yang digunakan untuk eksekusi hardening & Purple Team Loop, Attacker (`KALTA-kali`) dan Target (`KALTA-target` / `target-server`, Ubuntu 24.04.5 LTS) terhubung pada VirtualBox Internal Network **`dmz` (`192.168.50.0/24`)**:
> - `KALTA-kali` (Attacker): **`192.168.50.10/24`** (NIC1 intnet `dmz`)
> - `KALTA-target` (Target): **`192.168.50.20/24`** (`enp0s3` intnet `dmz`), `192.168.1.20/24` (`enp0s8` host-only), `10.0.4.15/24` (`enp0s9` NAT untuk patch OS & manajemen SSH host `10.0.4.2 → 2222/tcp`)
> - Port terbuka aktual pada `enp0s3` (`192.168.50.20`) pasca-hardening: **`2222/tcp` (SSH key-only)**, **`80/tcp` (Nginx redirect 301)**, **`443/tcp` (Nginx HTTPS TLSv1.3)**, dan **`8883/tcp` (Mosquitto MQTTS TLSv1.3 + auth + ACL)**. Port `22`, `1883` (`127.0.0.1` only), `3306` (`mysql` disabled), `5432` (`127.0.0.1` only), dan `8080` (`127.0.0.1` only) tidak terekspos ke jaringan lab.
> - Tabel rancangan Minggu ke-4 di bawah tetap dipertahankan sesuai ketentuan Panduan PBL Bagian XI.

---

## 1. Tujuan

Menyediakan jaringan latihan yang **terisolasi, reproducible, dan cukup realistis** untuk:

- menjalankan replika backend IoT KALTA FARM (Mosquitto + bridge + database + web dashboard),
- melakukan scanning/eksploitasi terkontrol dari Attacker Node,
- memantau traffic MQTT/HTTP di Security Onion tanpa risiko ke sistem produksi.

---

## 2. Asumsi desain

| Item | Asumsi |
|---|---|
| Hypervisor | VirtualBox / VMware Workstation di host Windows/Linux |
| Jumlah VM inti | 3 (Attacker, Target, Monitoring) + 1 opsional (Analyst WS) |
| Jaringan lab | Host-only / internal network, **tanpa route** ke LAN kampus/Mitra |
| Jaringan update | NAT terpisah, hanya diaktifkan saat patch |
| Alamat | Statis, tidak memakai DHCP |
| Data | 100% dummy/sintetis |
| Protokol sensor | **MQTT/JSON** (utama) + HTTP REST/JSON fallback |
| Device | Satu `kaltafarm-01` (ESP32-S3) dengan 4 metrik logis: PPM/TDS, suhu, pH, level; status pompa |

> Jika lab kampus sudah memberikan subnet, ganti `192.168.56.0/24` dengan subnet tersebut dan perbarui seluruh tabel.

---

## 3. Segmen jaringan

| Segmen | CIDR | Fungsi | DHCP | Akses internet |
|---|---|---|---|---|
| `lab-iot` (host-only) | `192.168.56.0/24` | Attacker–Target–Monitoring | Tidak | Tidak |
| `mgmt-nat` | `10.0.2.0/24` | Update OS/paket | Ya | Ya (sementara) |
| `docker-internal` (opsional) | `172.20.0.0/16` | Jika memakai Docker | Tidak | Tidak |

**Aturan:** NIC `lab-iot` tidak boleh memiliki default gateway ke internet. Jika VM butuh update, gunakan NIC NAT dan matikan kembali setelah selesai.

---

## 4. Inventaris host

| Hostname | Peran | OS | IP `lab-iot` | IP NAT (opsional) | Keterangan |
|---|---|---|---|---|---|
| `lab-gw` | Gateway virtual / host | — | `192.168.56.1` | — | Disediakan hypervisor |
| `kali-attacker` | Attacker Node | Kali Linux 2024.x+ | `192.168.56.10` | `10.0.2.10` | Nmap, Hydra, Burp/ZAP, mosquitto clients, Ettercap/Bettercap |
| `iot-target` | Target Node (replika backend) | Ubuntu Server 22.04 LTS | `192.168.56.20` | `10.0.2.20` | Mosquitto, bridge, Nginx, Flask/Gunicorn, PostgreSQL |
| `soc-monitor` | Monitoring Node | Security Onion 2.4.x | `192.168.56.30` | `10.0.2.30` | Zeek, Suricata, Elastic, Hunt |
| `analyst-ws` *(opsional)* | Analyst workstation | Windows/Linux | `192.168.56.50` | `10.0.2.50` | Browser ke SO/dashboard |

**Hostname resolution** — tambahkan di `/etc/hosts` setiap VM (Windows: `C:\Windows\System32\drivers\etc\hosts`):

```text
192.168.56.10  attacker.lab
192.168.56.20  target.lab
192.168.56.30  soc.lab
192.168.56.50  analyst.lab
```

---

## 5. Simulasi device dan topik MQTT

Device tidak memakai IP sendiri; `mqtt_simulator.py` berjalan di Target (atau Kali) dan publish ke broker. Ini meniru ESP32-S3 yang terhubung ke Wi-Fi dan mengirim data ke backend.

| Item | Nilai |
|---|---|
| Device ID | `kaltafarm-01` |
| Telemetry topic | `kaltafarm/kaltafarm-01/telemetry` |
| Setpoint topic | `kaltafarm/kaltafarm-01/setpoint` |
| Status topic | `kaltafarm/kaltafarm-01/status` |
| Log topic | `kaltafarm/kaltafarm-01/log` |
| QoS | 1 untuk telemetry/setpoint |
| Payload telemetry | `{"device_id":"kaltafarm-01","ppm":700,"ph":6.5,"suhu":27,"level":72.5,"pump_status":"idle","ts":"..."}` |

**Metrik:**

| Metrik | Unit | Rentang normal | Rentang valid bridge |
|---|---|---|---|
| PPM/TDS | ppm | 350–950 | 0–2000 |
| Suhu air | °C | 24–32 | -10–60 |
| pH air | pH | 6.4–8.6 | 0–14 |
| Level nutrisi | % | 30–90 | 0–100 |

**Data flow:**

```text
mqtt_simulator.py --publish--> Mosquitto :1883 (baseline)
                                  |
                                  v
                         mqtt_bridge.py --subscribe--> PostgreSQL
                                  ^                         |
                                  |                         v
                                  +---- setpoint <---- Flask dashboard
```

> Baseline: broker anonim + plaintext, cocok untuk membuktikan risiko. Setelah hardening: `8883/TLS`, username/password, ACL per device.

---

## 6. Matriks port & layanan

### Target Node (`192.168.56.20`)

| Port | Protokol | Layanan | Bind | Akses | Status setelah hardening |
|---|---|---|---|---|---|
| 22/tcp | SSH | OpenSSH | `0.0.0.0` | Admin | Terbuka key-only; **ditutup jika A3 dipakai** |
| 2222/tcp | SSH | OpenSSH | `0.0.0.0` | Admin + lab | Opsional; terbuka key-only jika A3 dijalankan |
| 80/tcp | HTTP | Nginx redirect | `0.0.0.0` | Lab | Redirect ke 443 |
| 443/tcp | HTTPS | Nginx → dashboard/API | `0.0.0.0` | Lab | Terbuka, TLS |
| 1883/tcp | MQTT | Mosquitto | `0.0.0.0` baseline → `127.0.0.1` hardened | Device/bridge | **Tertutup dari lab** setelah TLS |
| 8883/tcp | MQTTS | Mosquitto TLS | `0.0.0.0` | Device/bridge | Terbuka, TLS + auth + ACL |
| 8080/tcp | HTTP | Flask/Gunicorn | `127.0.0.1` | Internal | **Tidak terekspos** |
| 5432/tcp | PostgreSQL | Database | `127.0.0.1` | Lokal saja | **Tidak terekspos** |

### Monitoring Node (`192.168.56.30`)

| Port | Protokol | Layanan | Akses |
|---|---|---|---|
| 443/tcp | HTTPS | Security Onion UI / Hunt | Analyst |
| 22/tcp | SSH | Manajemen SO | Admin |
| 5514/udp | Syslog | Ingest log Target (opsional) | Target |
| 9200/tcp | HTTP | Elasticsearch | **Localhost saja** |

### Attacker Node (`192.168.56.10`)

Tidak ada layanan inbound. Semua tool berjalan sebagai client.

---

## 7. Kebijakan firewall (Target Node)

`ufw` default: **deny incoming, allow outgoing, deny routed**.

| No | Source | Destination | Port | Tujuan | Keputusan |
|---|---|---|---|---|---|
| 1 | `192.168.56.0/24` | target | 22/tcp | SSH admin (default) | ALLOW |
| 2 | `192.168.56.0/24` | target | 2222/tcp | SSH admin (jika A3) | ALLOW/DENY sesuai A3 |
| 3 | `192.168.56.0/24` | target | 80/tcp | Redirect HTTP | ALLOW |
| 4 | `192.168.56.0/24` | target | 443/tcp | Dashboard/API | ALLOW |
| 5 | `192.168.56.0/24` | target | 8883/tcp | MQTT TLS | ALLOW |
| 6 | any | target | 1883/tcp | MQTT plaintext | **DENY** (hanya localhost) |
| 7 | any | target | 8080/tcp | Flask | **DENY** (bind localhost) |
| 8 | any | target | 5432/tcp | PostgreSQL | **DENY** (bind localhost) |
| 9 | target | `192.168.56.30` | 5514/udp | Kirim log | ALLOW |
| 10 | target | any | 53, 123, 80, 443 | Update/waktu | ALLOW hanya window patch |
| 11 | target | `192.168.56.0/24` | any | Lateral | DENY (default) |

> Saat presentasi, tunjukkan `sudo ufw status numbered` dan `sudo ss -tulpn` sebagai bukti permukaan serang yang menyusut.

---

## 8. Titik monitoring Security Onion

### Opsi utama — promiscuous mode pada NIC lab

1. Set adapter VM Security Onion ke jaringan host-only yang sama.
2. VirtualBox: **Settings → Network → Advanced → Promiscuous Mode: Allow All**.
3. VMware: port group → **Security → Promiscuous Mode: Accept**.
4. Verifikasi dari SO:
   ```bash
   sudo tcpdump -i <iface-lab> -nn icmp
   ```
   Lalu ping dari Attacker ke Target. Jika paket terlihat, monitoring siap.

### Jika unicast tidak terlihat

Virtual switch bisa saja hanya meneruskan frame ke port tujuan. Pilihan fallback:

- **Mirror/SPAN:** bridge Open vSwitch di host Linux dengan port mirroring ke NIC SO.
- **Inline bridge:** SO menjadi transparent bridge antara Attacker dan Target (lebih rumit, ubah skema IP).
- **PCAP import:** capture di Target (`sudo tcpdump -i any -w capture.pcap`), upload ke Security Onion Hunt/PCAP.
- **Zeek lokal:** jalankan Zeek di Target untuk log sementara, bandingkan dengan SO.

Catat metode yang dipakai di slide arsitektur — kejujuran metode lebih penting daripada terlihat canggih.

### Baseline yang perlu dicatat

| Metrik | Nilai normal (contoh) | Cara ambil |
|---|---|---|
| Top talker | Attacker ↔ Target, device ↔ broker | SO Hunt / Zeek `conn.log` |
| Port umum | 80, 443, 1883 baseline; 8883 setelah TLS | `conn.log` query |
| MQTT | `connect`, `publish`, `subscribe` ke `kaltafarm/#` | Zeek `mqtt.log` (jika analyzer aktif) / `mosquitto` log / PCAP |
| HTTP request | `/login`, `/dashboard`, `/api/v1/*` | Nginx access log / Zeek `http.log` |
| Volume | «isi» MB/jam | SO dashboards |
| Alert normal | «isi» (mis. 0 high-severity) | SO Alerts |

---

## 9. Verifikasi jaringan

```bash
# Dari Attacker
ip addr show
ping -c 4 192.168.56.20
ping -c 4 192.168.56.30
nmap -sn 192.168.56.0/24
nmap -sV -p 22,80,443,1883,8883,8080,5432 192.168.56.20

# Dari Target
ip route
sudo ufw status verbose
sudo ss -tulpn
curl -s http://127.0.0.1:8080/health
mosquitto_sub -h 127.0.0.1 -t 'kaltafarm/#' -v

# Dari SO
ip addr show
sudo tcpdump -i <iface> -nn -c 20
```

**Kriteria lulus:**

- Attacker dapat mencapai Target pada port yang diizinkan (22 atau 2222, 80/443/8883).
- 1883, 8080, dan 5432 **tidak** terlihat dari Attacker setelah hardening.
- Target **tidak** dapat mencapai internet saat NIC lab aktif.
- SO melihat traffic Attacker↔Target (minimal ICMP/ARP/HTTP/MQTT).
- Tidak ada route dari lab ke subnet produksi/Mitra.

---

## 10. Perubahan & keputusan

| Tanggal | Perubahan | Alasan | Oleh |
|---|---|---|---|
| «tanggal» | Draft v1: 192.168.56.0/24, 3 VM, HTTP REST | Baseline Minggu 9 | «nama» |
| «tanggal» | Draft v2: MQTT 1883/8883, device `kaltafarm-01`, 4 metrik + status pompa, PostgreSQL | Menyesuaikan laporan KALTA FARM | «nama» |
