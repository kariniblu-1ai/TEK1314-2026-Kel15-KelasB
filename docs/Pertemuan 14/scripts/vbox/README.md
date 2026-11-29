# VirtualBox helper scripts — KALTA FARM

Skrip ini menyiapkan **cangkang VM** untuk lab 3-VM di PC kedua. Skrip tidak menginstal guest OS dan tidak menjalankan hardening.

**Panduan lengkap:** [`docs/lab-setup/portable-host-2.md`](../../docs/lab-setup/portable-host-2.md)

## Prasyarat PC kedua

- Windows 10/11 64-bit dengan PowerShell 5.1+.
- VirtualBox 7.x (`VBoxManage.exe`).
- RAM host 32 GB direkomendasikan; 24 GB kondisional. **16 GB hanya layak jika SO dari OVA lama ≤ 6 GB** dan target/Kali diturunkan; lihat §9 panduan.
- Disk bebas 300–400 GB.
- ISO Ubuntu Server 22.04 LTS dan Kali Linux.
- OVA Security Onion (opsional) atau installer SO 2.4.

## Jika tiga VM dari OVA sudah ada

Jangan langsung membuat VM baru. Inventaris dulu:

```powershell
powershell -ExecutionPolicy Bypass -File .\Get-KaltaInventory.ps1
```

Bagikan `KALTA-inventory.txt` (tidak berisi password). Lalu ikuti §9 [`portable-host-2.md`](../../docs/lab-setup/portable-host-2.md): cek RAM SO, tentukan alokasi 16 GB, dan start SO/target headless.

## Urutan penggunaan

### 1. Cek host

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\Test-KaltaHost.ps1 `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

Skrip ini read-only. Ia mengecek RAM, CPU, disk, VirtualBox, host-only adapter, VM yang sudah ada, dan file ISO/OVA.

### 2. Pratinjau pembuatan VM

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\New-KaltaLab.ps1 -WhatIf `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

### 3. Buat VM

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\New-KaltaLab.ps1 `
  -VmRoot "E:\VirtualBox VMs\KALTA" `
  -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
  -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
  -SocOva "E:\KALTA-transfer\soc-monitor.ova"
```

Yang dibuat:

| VM | RAM default | vCPU | Disk | NIC |
|---|---:|---:|---:|---|
| `KALTA-target` | 4 GB | 2 | 40 GB | host-only + NAT |
| `KALTA-kali` | 4 GB | 2 | 40 GB | host-only + NAT |
| `KALTA-soc` (dari OVA) | 16 GB | 4 | sesuai OVA | host-only mgmt + host-only monitor + NAT |

> Default di atas untuk host 32 GB. **Di host 16 GB jangan pakai default**: set SO 4–6 GB, target 3 GB, Kali 2 GB (lihat §9.2 panduan).

Host-only default: `192.168.56.1/24`. Jika adapter belum ada, skrip membuatnya; ini memerlukan hak administrator Windows.

### 4. Ekspor Security Onion dari laptop lama

VM harus **poweroff**.

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\vbox\Export-KaltaSoc.ps1 `
  -VmName "CyberOps Security Onion" `
  -OutputPath "E:\KALTA-transfer\soc-monitor.ova"
```

Skrip membuat file `.sha256` di samping OVA. Verifikasi di PC kedua:

```powershell
Get-FileHash .\soc-monitor.ova -Algorithm SHA256
```

## Yang tidak dilakukan skrip

- Tidak menginstal Ubuntu/Kali/Security Onion.
- Tidak mengatur IP di dalam guest.
- Tidak menjalankan hardening.
- Tidak menghapus/mengubah VM yang sudah ada (VM dengan nama sama dilewati).

## Catatan keamanan

- Jangan jalankan skrip pada host produksi.
- Jangan menaruh ISO/OVA/VDI di Git.
- Setelah instalasi/update, lepaskan NIC NAT dari target/Kali/SO.
- Jangan mengklaim bukti hardening sebelum kontrol benar-benar dieksekusi di VM target.

## Linux/macOS

Skrip PowerShell ini ditujukan untuk host Windows. Di Linux, gunakan `VBoxManage` manual dengan urutan yang sama; panduan IP dan VM ada di [`docs/lab-setup/portable-host-2.md`](../../docs/lab-setup/portable-host-2.md).
