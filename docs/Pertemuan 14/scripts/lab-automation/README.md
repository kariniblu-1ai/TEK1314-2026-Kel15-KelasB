# KALTA FARM — paket eksekusi lab 3 VM

Paket ini dibuat untuk **laptop kedua** (Ryzen 7 8845HS, 16 GB RAM, VirtualBox 7.x) yang sudah memiliki ketiga VM:

| Peran | IP host-only | Profil 16 GB | Layanan |
|---|---|---|---|
| Security Onion | `192.168.56.30` | 4096 MB / 4 vCPU | monitoring, pcaps |
| Target IoT | `192.168.56.20` | 3072 MB / 2 vCPU | Ubuntu 22.04, Flask, Nginx, Mosquitto, PostgreSQL |
| Kali | `192.168.56.10` | 2048 MB / 2 vCPU | operator/attacker |

Tujuannya bukan menambah teori, tetapi menjalankan urutan yang sudah ada di repo:

1. konfigurasi RAM/CPU/NIC ketiga VM,
2. deploy replika target dalam keadaan **baseline yang sengaja lemah**,
3. ambil bukti `before`,
4. terapkan hardening A1, A2, A4, B1–B4, C1, C2, C4, C5, C6,
5. ambil bukti `after` dan verifikasi,
6. siapkan Phase 2 dan ekspor OVA.

> **Penting:** Paket ini belum dijalankan di laptop kedua. Semua status di checklist tetap `0/15` sampai output asli dari VM dikumpulkan. Jangan menandai kontrol selesai hanya karena skrip sudah ada.

---

## 1. Isi paket

```text
KALTA-lab-automation/
├── START-HERE.txt
├── README.md                     <- file ini
├── host/
│   ├── Start-Here.ps1            <- orkestrasi utama
│   ├── New-KaltaConfig.ps1       <- deteksi 3 VM dan tulis config
│   ├── Set-KaltaVMs.ps1          <- RAM/CPU/NIC host-only
│   ├── Start-KaltaVMs.ps1        <- start SO+target headless, Kali GUI
│   ├── Invoke-TargetSetup.ps1    <- scp + baseline/harden/verify via SSH
│   ├── Export-KaltaVMs.ps1       <- ekspor OVA + SHA256
│   ├── Get-KaltaInventory.ps1    <- inventory read-only
│   └── Test-KaltaHost.ps1        <- cek host
├── guest/
│   ├── kalta-target.sh           <- network/baseline/harden/verify target
│   ├── kalta-kali.sh             <- IP statis + tools Kali
│   └── kalta-so-check.sh         <- cek SO read-only
├── config/
│   └── lab-config.example.json
├── payload/
│   └── replica/                  <- aplikasi target + config Mosquitto/Nginx
└── reference/                    <- runbook, checklist, attack plan, slide outline
```

---

## 2. Sebelum mulai (sekali saja)

1. Ekstrak ZIP ke **drive yang masih lega**, misalnya:

   ```powershell
   Expand-Archive .\KALTA-lab-automation.zip -DestinationPath E:\KALTA-lab
   cd E:\KALTA-lab\KALTA-lab-automation
   ```

   Jangan ekstrak ke `C:` jika ruangnya hampir penuh.

2. Pastikan ketiga VM sudah **terdaftar** di VirtualBox, bukan hanya file OVA. Cek:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\host\Get-KaltaInventory.ps1 `
     -OutFile E:\KALTA-inventory.txt
   notepad E:\KALTA-inventory.txt
   ```

   Kirim isi `KALTA-inventory.txt` ke tim/chat jika perlu bantuan. File ini tidak berisi password.

3. **Matikan ketiga VM** (bukan save state) sebelum mengubah RAM/CPU/NIC:

   ```powershell
   & "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" controlvm "NAMA-VM" acpipowerbutton
   ```

   Tunggu sampai `VBoxManage list runningvms` kosong.

4. `Set-KaltaVMs.ps1` otomatis membuat snapshot `00-pre-tuning` untuk setiap VM sebelum mengubah RAM/CPU/NIC. Jika ingin membuatnya manual lebih dulu, gunakan GUI VirtualBox: pilih VM → **Snapshots** → **Take Snapshot** → `00-pre-tuning`. Gunakan `-NoSnapshot` hanya jika ruang disk sangat sempit.

---

## 3. Jalankan konfigurasi host (satu perintah)

Dari folder paket:

```powershell
powershell -ExecutionPolicy Bypass -File .\host\Start-Here.ps1 -EnableNat
```

Yang dilakukan:

- mendeteksi VM dan menanyakan mana SO/target/Kali (tekan Enter untuk default),
- menulis `config\lab-config.json`,
- membuat/menemukan host-only adapter `192.168.56.1/24`,
- mengatur RAM/CPU/NIC,
- menyalakan SO dan target headless, Kali GUI.

`-EnableNat` hanya untuk fase instalasi/paket. NIC NAT akan dimatikan sebelum Phase 2.

Kalau nama VM sudah jelas dan ingin non-interaktif:

```powershell
powershell -ExecutionPolicy Bypass -File .\host\Start-Here.ps1 -Auto -EnableNat
```

Jika auto-deteksi gagal, tentukan nama eksplisit:

```powershell
powershell -ExecutionPolicy Bypass -File .\host\New-KaltaConfig.ps1 -Force `
  -SocName "Security Onion" `
  -TargetName "KALTA-target" `
  -KaliName "KALTA-kali"
```

Konfigurasi manual yang bisa diedit ada di `config\lab-config.json` (RAM/CPU/IP/user SSH). Setelah diedit, jalankan lagi `Set-KaltaVMs.ps1`.

### Profil RAM

| Host RAM | SO | Target | Kali | Catatan |
|---|---:|---:|---:|---|
| 16 GB | 4096 | 3072 | 2048 | total 9 GB untuk 3 VM |
| 16 GB, SO 2.4 berat | 6144 | 3072 | 2048 | total 11 GB; tutup browser host |
| 32 GB | 8192 | 4096 | 4096 | lebih nyaman |

SO 2.4 resmi meminta minimal 16 GB untuk host SO saja. Jika VM SO di laptop kedua adalah 2.4 dan tidak mau boot dengan 4 GB, naikkan ke 6144–8192 MB dan turunkan Kali ke 1536 MB. Jangan memaksa tiga VM berjalan jika host swapping.

---

## 4. Konfigurasi IP di dalam guest

Host hanya mengatur **NIC**. IP statis harus diatur di guest.

### 4.1 Target (Ubuntu)

Buka console target lewat VirtualBox (bukan SSH dulu), login, lalu:

```bash
ip -brief link
# cari NIC host-only, biasanya enp0s8 (NIC kedua=enp0s3 biasanya NAT)
sudo bash /tmp/kalta-automation/guest/kalta-target.sh network --interface enp0s8
ip -brief addr
```

Kalau folder belum ada di guest, copy dulu dari host:

```powershell
scp -r E:\KALTA-lab\KALTA-lab-automation blueadmin@192.168.56.20:/tmp/
```

atau gunakan `Invoke-TargetSetup.ps1` (bagian 6) yang menyalin otomatis.

> Jika SSH putus setelah `netplan apply`, buka console VirtualBox. Hapus `/etc/netplan/99-kalta-lab.yaml`, lalu `sudo netplan apply` untuk kembali.

### 4.2 Kali

```bash
ip -brief link
sudo bash /tmp/kalta-automation/guest/kalta-kali.sh --interface eth0
```

Ganti `eth0` dengan nama interface host-only. Script memakai NetworkManager dan tidak mengubah gateway default kecuali profil interface tersebut.

### 4.3 Security Onion

SO adalah appliance. Jangan jalankan script hardening Ubuntu generik di SO. Cek dulu:

```bash
sudo bash /tmp/kalta-automation/guest/kalta-so-check.sh
```

Atur IP `192.168.56.30/24` lewat **Setup** SO atau `nmtui` pada NIC manajemen. NIC kedua sudah diset promiscuous oleh `Set-KaltaVMs.ps1` untuk monitoring. Rekam output `kalta-so-check.sh` sebagai bukti.

---

## 5. Baseline target (before)

Setelah target punya IP dan bisa di-SSH:

```powershell
ssh blueadmin@192.168.56.20
```

Di dalam target:

```bash
cd /tmp/kalta-automation
sudo bash guest/kalta-target.sh baseline
```

Script akan:

- install PostgreSQL, Mosquitto, Nginx, Python venv, UFW, fail2ban,
- membuat user `iotapp`, database `iotdb`, role `iot_owner`/`iot_app`,
- deploy Flask/Gunicorn + bridge + simulator,
- menyalakan HTTP port 80, MQTT anonim 1883, SSH password,
- **tidak** mengaktifkan UFW,
- menulis evidence ke `/root/kalta-evidence/before`,
- menulis password acak (kecuali password demo baseline) ke `/root/kalta-secrets.env`.

Jika memakai `Invoke-TargetSetup.ps1 -Stage all`, snapshot `01-baseline` dibuat otomatis setelah baseline dan sebelum hardening. Jika menjalankan baseline manual, ambil snapshot VirtualBox `01-baseline` sekarang.

Cek baseline dari Kali:

```bash
nmap -sT -Pn -p 22,80,443,1883,8080,8883,5432 192.168.56.20
curl -s http://192.168.56.20/health
mosquitto_sub -h 192.168.56.20 -t 'kaltafarm/#' -v
```

Semua port di atas seharusnya terlihat/terbuka pada baseline. Itu sengaja.

---

## 6. Hardening target (after)

### Opsi A — otomatis dari Windows (disarankan)

Dari folder paket, setelah target hidup dan IP-nya bisa di-ping:

```powershell
powershell -ExecutionPolicy Bypass -File .\host\Invoke-TargetSetup.ps1 `
  -Stage all `
  -TargetSshHost 192.168.56.20 `
  -TargetSshUser blueadmin
```

Script akan:

1. membuat SSH key `C:\Users\<kamu>\.ssh\kalta_lab` jika belum ada,
2. menyalin paket ke `/tmp/kalta-automation`,
3. menjalankan `baseline` (jika belum),
4. menyalin public key ke target,
5. membuat snapshot `01-baseline`,
6. menjalankan `harden` dan memasang key sebelum mematikan password SSH,
7. membuat snapshot `02-hardened`, lalu menjalankan `verify`.

Password target akan diminta beberapa kali pada koneksi pertama. Itu normal; setelah A2 aktif, koneksi berikutnya memakai key.

### Opsi B — manual di dalam target

```bash
cd /tmp/kalta-automation
sudo bash guest/kalta-target.sh baseline
# dari Windows, copy public key ke target:
# scp $env:USERPROFILE\.ssh\kalta_lab.pub blueadmin@192.168.56.20:/tmp/kalta-key.pub
sudo KALTA_SSH_PUBKEY_FILE=/tmp/kalta-key.pub \
     KALTA_ADMIN_USER=blueadmin \
     bash guest/kalta-target.sh harden
sudo bash guest/kalta-target.sh verify
```

Jika belum punya key:

```powershell
ssh-keygen -t ed25519 -f "$env:USERPROFILE\.ssh\kalta_lab" -N '""' -C "kalta-lab"
```

Jika tidak memberikan public key, harden tetap berjalan tetapi **A2 tidak selesai** dan password SSH tetap aktif. Script akan memberi warning.

### Yang diterapkan

| Kontrol | Implementasi | Bukti utama |
|---|---|---|
| A1 | `PermitRootLogin no` | `after/30-sshd.txt` |
| A2 | key-only SSH bila public key diberikan | `after/30-sshd.txt` |
| A4 | fail2ban sshd | `after/40-services.txt` |
| B1 | UFW default deny; hanya 22/80/443/8883 dari `192.168.56.0/24` | `after/20-ufw.txt` |
| B2 | service tidak perlu dimatikan | `after/40-services.txt` |
| B3 | `apt full-upgrade` + unattended-upgrades | `after/42-upgradable.txt` |
| B4 | password demo `admin123`/`petani123` diganti acak | `secrets.env`, login test |
| C1 | secret di env 640 root:iotapp, SECRET_KEY/API key dirotasi | `after/90-secrets.txt` |
| C2 | MQTT auth + ACL, anonymous ditolak | `after/60-*`, `61-*` |
| C4 | runtime DB memakai `iot_app`; DROP ditolak | `after/80-db-drop.txt` |
| C5 | journald persistent | `after/43-journal.txt` |
| C6 | HTTPS 443 + MQTT TLS 8883, HTTP redirect | `after/50`, `51`, `52`, `62`, `63` |

C3 (rate limit Nginx) sudah ada di `nginx-iot.conf`; bukti tambahan bisa diambil dari log Nginx. C6 memakai sertifikat self-signed lab; itu wajar untuk lab terisolasi.

### Ambil evidence ke Windows

```powershell
scp -r blueadmin@192.168.56.20:/home/blueadmin/kalta-evidence E:\KALTA-evidence
```

Folder `/root/kalta-evidence` tetap ada; script juga menyalinnya ke home user admin.

---

## 7. Matikan NAT sebelum Phase 2

Setelah paket terpasang dan baseline/hardening selesai, lab harus kembali host-only. Matikan semua VM dulu:

```powershell
& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" list runningvms
# untuk tiap VM yang berjalan:
& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" controlvm "NAMA-VM" acpipowerbutton
```

Setelah tidak ada VM berjalan:

```powershell
powershell -ExecutionPolicy Bypass -File .\host\Set-KaltaVMs.ps1 -DisableNat
powershell -ExecutionPolicy Bypass -File .\host\Start-KaltaVMs.ps1
```

Cek dari Kali: `ip route` tidak boleh punya default route lewat NAT; target hanya `192.168.56.0/24`. Jika masih ada default route, matikan NIC NAT di GUI atau ulangi `-DisableNat`.

---

## 8. Phase 2 dan ekspor

Setelah hardening terverifikasi:

1. Jalankan skenario di `reference/redteam/attack_plan.md`.
2. Isi `reference/purple-team-log.md` hanya dengan output asli.
3. Cocokkan evidence dengan `reference/blueteam/hardening_checklist.md`.
4. Update `docs/logbook.md` di repo dengan jam, output, dan kendala.
5. Ekspor OVA final (semua VM harus mati):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\host\Export-KaltaVMs.ps1 `
     -ExportDir E:\KALTA-transfer\ova-final
   ```

   Hasil: `KALTA-soc.ova`, `KALTA-target.ova`, `KALTA-kali.ova`, manifest, dan `SHA256SUMS.txt`.

---

## 9. Troubleshooting

| Gejala | Penyebab / solusi |
|---|---|
| `VBoxManage not found` | Tambahkan `C:\Program Files\Oracle\VirtualBox` ke PATH atau set `$env:VBOXMANAGE`. |
| `VM ... is 'running'` saat Set | Matikan VM sepenuhnya; `saved` state juga harus di-discard. |
| `scp`/`ssh` password ditolak | Pastikan OpenSSH server aktif di target dan user benar. Coba dari console: `sudo systemctl status ssh`. |
| `apt` gagal di target | NAT dimatikan. Jalankan `Start-Here.ps1 -EnableNat` atau nyalakan NIC NAT sementara. |
| A2 membuat SSH terkunci | Buka console VM, restore `/etc/ssh/sshd_config.kalta.bak.*`, set `PasswordAuthentication yes`, `systemctl restart ssh`. |
| Target tidak mendapat IP | Jalankan mode `network` dengan interface yang benar; cek `ip -brief link`. |
| `netplan apply` memutus SSH | Console: hapus `/etc/netplan/99-kalta-lab.yaml`, `sudo netplan apply`. |
| Flask gagal start | Cek `journalctl -u iot-dashboard -n 100 --no-pager`; pastikan Python >= 3.9 (Ubuntu 22.04). |
| SO tidak boot dengan 4 GB | Naikkan `memoryMB` SO di config ke 6144/8192, turunkan Kali; snapshot dulu. |
| HTTPS sertifikat warning | Self-signed lab CA; gunakan `curl -k` atau install `/etc/mosquitto/certs/ca.crt` di Kali. |
| Ingin mengulang hardening | Restore snapshot `01-baseline`, lalu jalankan `harden` lagi. Jangan mengulang baseline di VM yang sudah di-harden tanpa snapshot. |
| Snapshot gagal / disk penuh | Hapus snapshot lama di GUI/`VBoxManage snapshot <vm> delete <name>`, atau gunakan `-NoSnapshot` dan buat snapshot manual. |

---

## 10. Batas kejujuran

- Skrip ini **belum diuji end-to-end** di laptop kedua. Yang sudah diuji di repo: parser PowerShell, `-WhatIf` untuk konfigurasi/start/export, sintaks Bash, dan unit test replika.
- Baseline sengaja memakai password demo `admin123`/`petani123`; harden menggantinya. Jika harden gagal, jangan lanjut ke Phase 2 dan jangan menandai B4 selesai.
- Hardening SO tidak dilakukan oleh skrip ini. SO adalah appliance dan punya mekanisme sendiri; jangan jalankan `kalta-target.sh` di SO.
- Semua bukti harus berasal dari VM. Jangan mengisi `hardening_checklist.md` atau `purple-team-log.md` dari template.
