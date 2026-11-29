# Opsi 2A — Lab 3 VM di PC Kedua

**Status:** persiapan untuk PC kedua. Belum dieksekusi; belum ada bukti hardening dari PC ini.
**Alasan:** laptop utama (Lenovo `20B7S1DW00`) hanya punya **8 GB RAM, 1 slot, maksimum 8 GB**. Tiga VM live tidak layak dijalankan di sana.

Dokumen ini adalah jalur transfer dari laptop utama ke PC kedua yang RAM-nya cukup. Topologi, IP, dan replika tetap sama dengan [`README.md`](README.md).

---

## 1. Spesifikasi PC kedua

| Komponen | Minimum | Rekomendasi | Catatan |
|---|---|---|---|
| RAM host | **16 GB** (hanya OVA lama/ringan) | **32 GB** | 24 GB kondisional; SO 2.4 resmi butuh 16 GB |
| CPU | 4 core / 8 thread | 6 core / 12 thread | SO saja butuh 4 vCPU |
| Disk bebas | 300 GB | 350–400 GB SSD | 3 disk VM + snapshot + OVA |
| OS host | Windows 10/11 64-bit | Windows 11 64-bit | Panduan skrip memakai PowerShell |
| VirtualBox | 7.x | 7.2.x | ExtPack opsional |
| Jaringan | 1 host-only + NAT | sama | Lab tetap terisolasi |

**Hitungan RAM:**

- **32 GB** — SO 16 GB + target 4 GB + Kali 4 GB + host 8 GB. Paling aman.
- **24 GB** — SO harus diturunkan ke ±12 GB, target 4 GB, Kali 4 GB, host 4 GB. SO di bawah spesifikasi resmi; hanya untuk lab, tidak dijamin stabil.
- **16 GB** — **khusus OVA lama/ringan**: SO ≤ 6 GB + target 3 GB + Kali 2 GB. SO 2.4 resmi 16 GB tidak akan muat; lihat §9.

> Jika PC kedua hanya 16 GB, 3 VM **hanya** layak dicoba bila Security Onion dari OVA lama memakai ≤ 6 GB dan target/Kali diturunkan. Jika SO 8 GB+ atau SO 2.4 resmi, gunakan target + Kali dan analisis PCAP. Catat metode yang benar-benar dipakai; jangan mengklaim SO melihat traffic live jika hanya memakai PCAP import.

---

## 2. Yang perlu dipindahkan

| Item | Sumber | Tujuan | Catatan |
|---|---|---|---|
| Repo `soc-iot-pbl` | laptop utama | PC kedua | Git clone/zip; jangan bawa `.env`, DB, `.venv` |
| ISO Ubuntu Server 22.04 LTS | unduh di PC kedua | `E:\ISOs\` | ±2 GB; verifikasi SHA256 |
| ISO Kali Linux | unduh di PC kedua | `E:\ISOs\` | installer atau image resmi |
| OVA Security Onion | sudah ada di PC kedua (OVA lama) **atau** ekspor/install baru | `E:\KALTA-transfer\` | VM lama 4 GB/1 CPU; cek versinya dulu |
| Kredensial lab | password manager | — | Jangan taruh di repo/chat |

**Ekspor Security Onion dari laptop utama (opsional):**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\Export-KaltaSoc.ps1 `
  -VmName "CyberOps Security Onion" `
  -OutputPath "E:\KALTA-transfer\soc-monitor.ova"
```

Salin OVA + `.sha256` ke PC kedua. Di PC kedua:

```powershell
Get-FileHash .\soc-monitor.ova -Algorithm SHA256
```

> VM `CyberOps Security Onion` adalah VM lab lama 4 GB/1 CPU. Jika versinya bukan Security Onion 2.4.x yang dipakai tugas, lebih baik install SO 2.4 dari ISO di PC kedua. Jangan memakai VM lama hanya karena namanya "Security Onion".

---

## 3. Jaringan host-only

Di PC kedua, buat host-only adapter:

1. VirtualBox Manager → **File → Host Network Manager**.
2. **Create** adapter.
3. Set IPv4 `192.168.56.1/24`.
4. **DHCP server: matikan** (lab memakai IP statis).
5. Pastikan nama adapter dicatat, misalnya `VirtualBox Host-Only Ethernet Adapter`.

Atau lewat PowerShell (VBoxManage):

```powershell
& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" hostonlyif create
& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" hostonlyif ipconfig `
  "VirtualBox Host-Only Ethernet Adapter" --ip 192.168.56.1 --netmask 255.255.255.0
```

**Adapter VM:**

| VM | NIC 1 | NIC 2 | NIC 3 |
|---|---|---|---|
| `KALTA-target` | Host-only `192.168.56.20/24` | NAT (update saja) | — |
| `KALTA-kali` | Host-only `192.168.56.10/24` | NAT (update saja) | — |
| `KALTA-soc` | Host-only mgmt `192.168.56.30/24` | Host-only monitor, tanpa IP, promiscuous | NAT (update saja) |

Di VirtualBox, NIC monitor SO: **Advanced → Promiscuous Mode → Allow All**.
Karena SO memakai dua NIC pada host-only yang sama, NIC monitor akan melihat traffic lab; ini cukup untuk lab kecil. Catat metode ini di slide.

Setelah instalasi dan update selesai, **lepaskan/disable NIC NAT** agar lab tidak punya jalan keluar. Jangan mematikan NIC host-only.

---

## 4. Membuat VM di PC kedua

> **Jika tiga VM dari OVA lama sudah ada, lewati bagian ini.** Jalankan inventaris §9.1, cek RAM/versi, lalu atur alokasi §9.2. Jangan membuat VM baru hanya karena skrip tersedia.

Prasyarat:

- VirtualBox 7.x terpasang.
- ISO Ubuntu dan Kali sudah ada.
- OVA SO sudah ada (jika memakai VM lama).

Cek host terlebih dahulu:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\Test-KaltaHost.ps1 `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

Pratinjau pembuatan VM:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\New-KaltaLab.ps1 -WhatIf `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

Buat VM:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\New-KaltaLab.ps1 `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

Skrip hanya membuat **cangkang VM**, disk, NIC, dan memasang ISO. Skrip **tidak** menginstal OS. Nama VM yang sudah ada tidak diubah.

Jika tidak memakai OVA SO, hilangkan `-SocOva` dan import/install SO secara terpisah.

---

## 5. Instalasi guest OS

### 5.1 Ubuntu target

1. Start `KALTA-target`; boot dari ISO.
2. Pilih **Ubuntu Server 22.04 LTS**, filesystem default, disk 40 GB.
3. Hostname `iot-target`; user admin `blueadmin`; aktifkan OpenSSH.
4. Setelah reboot, login dan set IP host-only:

> Setelah instalasi selesai, lepaskan ISO installer dari virtual DVD dan ubah boot order ke **Hard Disk** sebelum reboot berikutnya.

```bash
ip -br addr
sudo tee /etc/netplan/01-lab.yaml >/dev/null <<'EOF'
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses: [192.168.56.20/24]
      optional: true
EOF
sudo chmod 600 /etc/netplan/01-lab.yaml
sudo netplan apply
```

Ganti `enp0s8` sesuai NIC host-only. Jangan menambahkan gateway di NIC lab.

### 5.2 Kali attacker

1. Start `KALTA-kali`; install Kali.
2. Set IP `192.168.56.10/24` tanpa gateway di NIC host-only:
   ```bash
   sudo nmcli connection modify "Wired connection 1" \
     ipv4.method manual ipv4.addresses 192.168.56.10/24 \
     ipv4.gateway "" ipv4.dns ""
   sudo nmcli connection up "Wired connection 1"
   ```
3. Pastikan `nmap`, `hydra`, `curl`, `mosquitto-clients`, Burp/ZAP tersedia.

### 5.3 Security Onion

- Management: `192.168.56.30/24`, tanpa gateway.
- Monitoring NIC: tanpa IP, promiscuous.
- Uji:
  ```bash
  sudo tcpdump -i <iface-monitor> -nn icmp
  ```
  Dari Kali: `ping -c 4 192.168.56.20`.

Jika SO lama tidak bisa diubah tanpa merusak konfigurasi, gunakan snapshot sebelum perubahan.

---

## 6. Deploy replika ke target

Di PC kedua, ikuti [`README.md`](README.md) bagian **3–9**:

- install PostgreSQL, Mosquitto, Nginx, Python, UFW, fail2ban;
- salin `replica/` ke `/opt/iot-dashboard`;
- buat database/role, seed, systemd;
- baseline MQTT, dashboard, nmap;
- hardening dan evidence.

Jangan menyalin `.env`, database SQLite, atau `.venv` dari laptop utama.

---

## 7. Verifikasi awal

Dari Kali:

```bash
ping -c 4 192.168.56.20
ping -c 4 192.168.56.30
nmap -sV -p 22,80,443,1883,8883,8080,5432 192.168.56.20
```

Dari Target:

```bash
curl -s http://127.0.0.1:8080/health
sudo systemctl status mosquitto iot-dashboard kalta-mqtt-bridge --no-pager
```

Dari SO:

```bash
sudo tcpdump -i <iface-monitor> -nn host 192.168.56.10 or host 192.168.56.20
```

Jika SO tidak melihat unicast, gunakan PCAP import:

```bash
# Di target
sudo tcpdump -i any -w /tmp/kalta-baseline.pcap
# hentikan dengan Ctrl+C, lalu upload ke SO Hunt / PCAP
```

---

## 8. Snapshot dan transfer balik

Setelah baseline:

```text
00-clean-install
01-baseline-replica
02-hardened
```

- Simpan snapshot di disk VM, bukan di folder repo.
- Ekspor OVA hanya jika perlu pindah PC lagi.
- Salin **evidence** (screenshot, nmap, log, pcap kecil) ke `docs/blueteam/evidence/` atau `docs/redteam/evidence/`.
- Jangan commit ISO/OVA/VDI; sudah ada di `.gitignore`.

---

## 9. Kasus aktual: PC kedua 16 GB + 3 OVA lama

PC kedua yang tersedia: **Ryzen 7 8845HS, 16 GB RAM, 512 GB SSD**, VirtualBox sudah ada, dan tiga VM sudah dibuat dari OVA lama. Konfigurasi ini **mungkin** cukup, karena OVA lama biasanya memakai Security Onion 4 GB — bukan SO 2.4 resmi 16 GB. Harus dicek dulu; jangan menebak.

### 9.1 Inventaris dulu

Salin `scripts/vbox/Get-KaltaInventory.ps1` ke PC kedua, lalu jalankan:

```powershell
powershell -ExecutionPolicy Bypass -File .\Get-KaltaInventory.ps1
```

Hasilnya `KALTA-inventory.txt` di Desktop. Isinya: RAM host, CPU, disk, versi VirtualBox, host-only, dan **memory/CPU/NIC/disk setiap VM**. Tidak ada password.

Yang perlu dicatat dari file itu:

- nama ketiga VM;
- `memory=` dan `cpus=` untuk masing-masing;
- `VMState=` (harus `poweroff` sebelum diubah);
- `nic1=`, `hostonlyadapter1=`, `intnet1=`, `natnet1=`;
- versi guest: nyalakan SO, lalu cek `sudo so-version` (jika tersedia) atau menu About; target/Kali: `lsb_release -a`.
- IP guest: `ip -br a` di masing-masing VM (catat nama interface dan alamat).

### 9.2 Alokasi yang disarankan untuk 16 GB

| VM | RAM | vCPU | Mode | Catatan |
|---|---:|---:|---|---|
| Security Onion | **4096** jika OVA 4 GB; maksimum **6144** | 4 | headless | Jangan paksa 8 GB+ |
| Ubuntu target | **3072** | 2 | headless | Cukup untuk PostgreSQL + Mosquitto + Flask |
| Kali | **2048** | 2 | GUI saat perlu | Burp berat; tutup saat tidak dipakai |
| **Total guest** | **9–11 GB** | 8 | — | Host menyisakan ±5–7 GB |

Jika OVA SO sudah 8 GB: 8 + 3 + 2 = 13 GB, host hanya ±3 GB. **Tidak disarankan**; turunkan SO ke 6 GB atau gunakan fallback §9.4.
Jika OVA SO 16 GB: **tidak mungkin** di host 16 GB; jangan dipaksakan.

Langkah (VM harus poweroff):

> Sebelum mengubah RAM/NIC, buat snapshot `00-pre-tuning` untuk setiap VM. Jika NIC/IP kacau, revert snapshot; jangan menebak.

```powershell
$VBox = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
& $VBox modifyvm "NAMA-SO"     --memory 4096 --cpus 4
& $VBox modifyvm "NAMA-TARGET" --memory 3072 --cpus 2
& $VBox modifyvm "NAMA-KALI"   --memory 2048 --cpus 2
```

Jika NIC dari OVA masih NAT/internal, sesuaikan (nama adapter host-only harus sama dengan yang ada di Host Network Manager):

```powershell
& $VBox modifyvm "NAMA-TARGET" --nic1 hostonly --hostonlyadapter1 "VirtualBox Host-Only Ethernet Adapter" --nic2 nat
& $VBox modifyvm "NAMA-KALI"   --nic1 hostonly --hostonlyadapter1 "VirtualBox Host-Only Ethernet Adapter" --nic2 nat
& $VBox modifyvm "NAMA-SO" `
  --nic1 hostonly --hostonlyadapter1 "VirtualBox Host-Only Ethernet Adapter" --nicpromisc1 allow-all `
  --nic2 hostonly --hostonlyadapter2 "VirtualBox Host-Only Ethernet Adapter" --nicpromisc2 allow-all `
  --nic3 nat
```

Start:

```powershell
& $VBox startvm "NAMA-SO" --type headless
& $VBox startvm "NAMA-TARGET" --type headless
& $VBox startvm "NAMA-KALI" --type gui
```

SO dan target headless mengurangi beban grafis host. Buka SO Hunt dari browser host (`https://192.168.56.30`).

### 9.3 Jaga RAM host

- Tutup browser berat, Docker Desktop, dan WSL2 saat lab berjalan. Jika memakai WSL2: `wsl --shutdown`.
- Sisakan **≥ 4 GB** untuk Windows. Jika Task Manager menunjukkan swap/disk 100% terus-menerus, turunkan SO ke 4 GB atau target ke 2,5 GB.
- Jangan menjalankan Kali GUI + Burp + SO Hunt + target build bersamaan.
- Catat alokasi final di logbook dan slide; jangan mengklaim memakai 16 GB SO.

### 9.4 Jika 3 VM tetap tidak stabil

Pilih salah satu dan tulis metode aktualnya:

1. **Target + Kali live**, SO mati; capture PCAP di target, lalu import ke SO setelah attack.
2. **SO + target live**, attacker dari WSL/Windows; cocok untuk monitoring dasar.
3. **SO saja** untuk analisis PCAP; target dan attacker dijalankan bergantian.

Kejujuran metode lebih penting daripada terlihat lengkap. Jangan mengklaim SO melihat traffic live jika hanya memakai PCAP import.

### 9.5 Peringatan versi OVA lama

OVA lama bisa berisi SO versi lama (bukan 2.4.x), Ubuntu lama, atau Kali lama. Cek versinya. Jika SO lama tidak mendukung Zeek/Hunt yang dipakai tugas, dokumentasikan sebagai limitasi; jangan tulis "SO 2.4" jika bukan.

---

## 10. Checklist PC kedua

- [ ] RAM 32 GB direkomendasikan; 16 GB hanya untuk OVA SO ≤ 6 GB + target/Kali turun.
- [ ] Disk bebas ≥ 300 GB; VM root di drive yang lega.
- [ ] VirtualBox 7.x terpasang.
- [ ] `Get-KaltaInventory.ps1` dijalankan; nama/RAM/versi ketiga VM dicatat.
- [ ] Host-only `192.168.56.1/24`, DHCP off.
- [ ] ISO Ubuntu + Kali tersedia dan checksum cocok.
- [ ] OVA SO tersedia **atau** ISO SO 2.4 tersedia.
- [ ] `Test-KaltaHost.ps1` lulus/kondisional sesuai rencana.
- [ ] Tiga VM dibuat/dipakai; IP statis benar.
- [ ] Alokasi RAM final dicatat (SO/target/Kali).
- [ ] Target menjalankan dashboard/MQTT.
- [ ] Kali bisa ping target; SO melihat traffic atau PCAP berhasil diimpor.
- [ ] Baseline nmap dan screenshot tersimpan.
- [ ] Snapshot `00-clean-install` dibuat.
