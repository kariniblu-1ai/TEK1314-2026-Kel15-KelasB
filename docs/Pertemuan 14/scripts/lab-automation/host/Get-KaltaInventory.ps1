#Requires -Version 5.1
<#
.SYNOPSIS
    Read-only inventory of the second laptop's VirtualBox lab.

.DESCRIPTION
    Collects host RAM/CPU/disk, VirtualBox version, host-only adapters, and
    per-VM memory/CPU/NIC/disk/snapshot settings. It does not start, stop, or
    modify any VM, and it does not read guest passwords.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Get-KaltaInventory.ps1
    powershell -ExecutionPolicy Bypass -File .\Get-KaltaInventory.ps1 `
      -OutFile "C:\Users\you\Desktop\KALTA-inventory.txt"
#>
[CmdletBinding()]
param(
    [string]$OutFile = ""
)

$ErrorActionPreference = "Stop"

if (-not $OutFile) {
    $desktop = [Environment]::GetFolderPath("Desktop")
    if (-not $desktop) { $desktop = (Get-Location).Path }
    $OutFile = Join-Path $desktop "KALTA-inventory.txt"
}

$lines = New-Object System.Collections.Generic.List[string]
function Add-Line {
    param([string]$Text = "")
    $lines.Add($Text) | Out-Null
}

function Find-VBoxManage {
    $candidates = @(
        @(
            $env:VBOXMANAGE,
            "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
            "C:\Program Files (x86)\Oracle\VirtualBox\VBoxManage.exe",
            "/usr/bin/VBoxManage",
            "/usr/local/bin/VBoxManage"
        ) | Where-Object { $_ -and (Test-Path $_) }
    )
    if ($candidates.Count -eq 0) {
        return $null
    }
    return @($candidates)[0]
}

Add-Line "KALTA FARM - VirtualBox inventory"
Add-Line ("Generated: {0}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"))
Add-Line "This file contains no passwords. It is safe to share with the lab team."
Add-Line ""

$computer = Get-CimInstance Win32_ComputerSystem
$os = Get-CimInstance Win32_OperatingSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
Add-Line "=== HOST ==="
Add-Line ("Manufacturer : {0}" -f $computer.Manufacturer)
Add-Line ("Model        : {0}" -f $computer.Model)
Add-Line ("OS           : {0} {1}" -f $os.Caption, $os.Version)
Add-Line ("RAM GB       : {0}" -f [math]::Round($computer.TotalPhysicalMemory / 1GB, 1))
Add-Line ("CPU          : {0}" -f $cpu.Name)
Add-Line ("Cores/threads: {0}/{1}" -f $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
Add-Line ("VirtualizationFirmwareEnabled: {0}" -f $cpu.VirtualizationFirmwareEnabled)
Add-Line ""

Add-Line "=== DISKS ==="
foreach ($disk in (Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3")) {
    Add-Line ("{0} free {1} GB / total {2} GB" -f $disk.DeviceID,
        [math]::Round($disk.FreeSpace / 1GB, 1),
        [math]::Round($disk.Size / 1GB, 1))
}
Add-Line ""

$vbox = Find-VBoxManage
if (-not $vbox) {
    Add-Line "=== VIRTUALBOX ==="
    Add-Line "VBoxManage.exe NOT FOUND"
    $lines | Set-Content -Encoding UTF8 -LiteralPath $OutFile
    Write-Host "VBoxManage not found. Report written to $OutFile" -ForegroundColor Red
    exit 2
}

Add-Line "=== VIRTUALBOX ==="
Add-Line ("Version: {0}" -f ((& $vbox --version 2>&1 | Out-String).Trim()))
Add-Line ("Path   : {0}" -f $vbox)
Add-Line ""

Add-Line "=== HOST-ONLY ADAPTERS ==="
Add-Line ((& $vbox list hostonlyifs 2>&1 | Out-String).Trim())
Add-Line ""

Add-Line "=== VMs ==="
$vmText = (& $vbox list vms 2>&1 | Out-String)
$vmNames = @()
foreach ($line in ($vmText -split "\r?\n")) {
    $m = [regex]::Match($line, '^"(.+)"\s+\{([0-9a-fA-F-]+)\}')
    if ($m.Success) { $vmNames += $m.Groups[1].Value }
}

if ($vmNames.Count -eq 0) {
    Add-Line "(no registered VMs)"
} else {
    foreach ($name in $vmNames) {
        Add-Line ("--- {0} ---" -f $name)
        $info = (& $vbox showvminfo $name --machinereadable 2>&1 | Out-String)
        $wanted = @(
            "name", "memory", "cpus", "ostype", "VMState",
            "nic1", "nic2", "nic3", "nic4",
            "hostonlyadapter1", "hostonlyadapter2", "hostonlyadapter3", "hostonlyadapter4",
            "intnet1", "intnet2", "intnet3", "intnet4",
            "bridgeadapter1", "bridgeadapter2", "bridgeadapter3", "bridgeadapter4",
            "natnet1", "natnet2", "natnet3", "natnet4",
            "macaddress1", "macaddress2", "macaddress3", "macaddress4",
            "SnapshotName", "CurrentSnapshotName", "CurrentSnapshotUUID",
            "Forwarding(0)", "Forwarding(1)", "Forwarding(2)", "Forwarding(3)",
            "SATA-0-0", "SATA-1-0", "SATA-2-0", "SATA-3-0",
            "SATA-ImageUUID-0-0", "SATA-ImageUUID-1-0", "SATA-ImageUUID-2-0", "SATA-ImageUUID-3-0",
            "IDE-0-0", "IDE-0-1", "IDE-1-0", "IDE-1-1",
            "NVMe-0-0", "NVMe-1-0"
        )
        foreach ($line in ($info -split "\r?\n")) {
            $normalized = $line -replace '^"([^"]+)"=', '$1='
            foreach ($key in $wanted) {
                if ($normalized -match ("^{0}=" -f [regex]::Escape($key))) {
                    Add-Line ("  {0}" -f $normalized)
                    break
                }
            }
        }
        Add-Line ""
    }
}

Add-Line "=== HARD DISKS ==="
Add-Line ((& $vbox list hdds 2>&1 | Out-String).Trim())
Add-Line ""

$lines | Set-Content -Encoding UTF8 -LiteralPath $OutFile
Write-Host "Inventory written to: $OutFile" -ForegroundColor Green
Write-Host "Open it with Notepad and share the contents (no passwords included)." -ForegroundColor Cyan
