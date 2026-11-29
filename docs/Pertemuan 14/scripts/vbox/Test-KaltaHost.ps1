#Requires -Version 5.1
<#
.SYNOPSIS
    Read-only readiness check for the KALTA FARM 3-VM VirtualBox lab.

.DESCRIPTION
    Checks RAM, CPU, free disk, VirtualBox, host-only networking, existing VMs,
    and optional ISO/OVA paths. This script never creates or changes anything.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\vbox\Test-KaltaHost.ps1 `
      -VmRoot "E:\VirtualBox VMs\KALTA" `
      -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
      -KaliIso "E:\ISOs\kali-linux-2025.2-installer-amd64.iso" `
      -SocOva "E:\KALTA-transfer\soc-monitor.ova"
#>
[CmdletBinding()]
param(
    [string]$VmRoot = "E:\VirtualBox VMs\KALTA",
    [string]$UbuntuIso = "",
    [string]$KaliIso = "",
    [string]$SocOva = "",
    [string]$HostIp = "192.168.56.1"
)

$ErrorActionPreference = "Stop"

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

function Write-Check {
    param(
        [string]$Name,
        [string]$Value,
        [ValidateSet("OK", "WARN", "FAIL", "INFO")]
        [string]$Status = "INFO"
    )
    $color = switch ($Status) {
        "OK"   { "Green" }
        "WARN" { "Yellow" }
        "FAIL" { "Red" }
        default { "Gray" }
    }
    Write-Host ("[{0}] {1}: {2}" -f $Status.PadRight(4), $Name, $Value) -ForegroundColor $color
}

Write-Host ""
Write-Host "KALTA FARM - VirtualBox host readiness check" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host ""

$vbox = Find-VBoxManage
if (-not $vbox) {
    Write-Check "VirtualBox" "VBoxManage.exe not found" "FAIL"
    Write-Host "Install VirtualBox 7.x first, or set VBOXMANAGE." -ForegroundColor Red
    exit 2
}

$vboxVersion = (& $vbox --version 2>&1 | Out-String).Trim()
Write-Check "VirtualBox" "$vboxVersion ($vbox)" "OK"

$computer = Get-CimInstance Win32_ComputerSystem
$ramGb = [math]::Round($computer.TotalPhysicalMemory / 1GB, 1)
$logicalCpus = [int]$computer.NumberOfLogicalProcessors
$cores = (Get-CimInstance Win32_Processor | Measure-Object NumberOfCores -Sum).Sum

if ($ramGb -ge 30) {
    Write-Check "Host RAM" "$ramGb GB / $logicalCpus logical CPUs" "OK"
} elseif ($ramGb -ge 23) {
    Write-Check "Host RAM" "$ramGb GB - conditional; reduce SO RAM or expect pressure" "WARN"
} elseif ($ramGb -ge 15) {
    Write-Check "Host RAM" "$ramGb GB - 16 GB class; only reduced VMs and a lightweight SO (<= 6 GB)" "WARN"
} else {
    Write-Check "Host RAM" "$ramGb GB - not enough for SO + target + Kali live" "FAIL"
}

if ($logicalCpus -ge 8) {
    Write-Check "CPU" "$cores cores / $logicalCpus threads" "OK"
} else {
    Write-Check "CPU" "$cores cores / $logicalCpus threads - 8+ threads recommended" "WARN"
}

$drive = Split-Path -Qualifier $VmRoot
if ($drive) {
    $disk = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $drive)
    if ($disk) {
        $freeGb = [math]::Round($disk.FreeSpace / 1GB, 1)
        if ($freeGb -ge 300) {
            Write-Check "Free disk ($drive)" "$freeGb GB" "OK"
        } elseif ($freeGb -ge 150) {
            Write-Check "Free disk ($drive)" "$freeGb GB - enough for thin provisioning, tight for snapshots" "WARN"
        } else {
            Write-Check "Free disk ($drive)" "$freeGb GB - too small for three VMs" "FAIL"
        }
    } else {
        Write-Check "Free disk ($drive)" "drive not found" "FAIL"
    }
} else {
    Write-Check "VM root" "cannot determine drive for $VmRoot" "WARN"
}

$hostOnlyText = (& $vbox list hostonlyifs 2>&1 | Out-String)
$hostOnly = @()
foreach ($block in [regex]::Split($hostOnlyText, "\r?\n\r?\n")) {
    $nameMatch = [regex]::Match($block, "(?m)^Name:\s+(.+?)\s*$")
    if ($nameMatch.Success) {
        $ipMatch = [regex]::Match($block, "(?m)^IPAddress:\s+(\S+)\s*$")
        $hostOnly += [pscustomobject]@{
            Name = $nameMatch.Groups[1].Value.Trim()
            IPAddress = if ($ipMatch.Success) { $ipMatch.Groups[1].Value.Trim() } else { "" }
        }
    }
}
$labAdapter = $hostOnly | Where-Object { $_.IPAddress -eq $HostIp } | Select-Object -First 1
if ($labAdapter) {
    Write-Check "Host-only $HostIp" $labAdapter.Name "OK"
} else {
    Write-Check "Host-only $HostIp" "not configured (create it before attaching VMs)" "WARN"
}

$vmsText = (& $vbox list vms 2>&1 | Out-String)
$vmNames = @()
foreach ($line in ($vmsText -split "\r?\n")) {
    $m = [regex]::Match($line, '^"(.+)"\s+\{')
    if ($m.Success) { $vmNames += $m.Groups[1].Value }
}
$expected = @("KALTA-target", "KALTA-kali", "KALTA-soc", "CyberOps Security Onion")
$found = $expected | Where-Object { $vmNames -contains $_ }
if ($found.Count -gt 0) {
    Write-Check "Lab VMs" ($found -join ", ") "INFO"
} else {
    Write-Check "Lab VMs" "none of the expected VMs found" "INFO"
}

foreach ($item in @(
    @{ Label = "Ubuntu ISO"; Path = $UbuntuIso },
    @{ Label = "Kali ISO"; Path = $KaliIso },
    @{ Label = "SO OVA"; Path = $SocOva }
)) {
    if ($item.Path) {
        if (Test-Path -LiteralPath $item.Path) {
            $sizeGb = [math]::Round((Get-Item -LiteralPath $item.Path).Length / 1GB, 2)
            Write-Check $item.Label "$($item.Path) ($sizeGb GB)" "OK"
        } else {
            Write-Check $item.Label "$($item.Path) not found" "FAIL"
        }
    }
}

Write-Host ""
if ($ramGb -lt 15) {
    Write-Host "VERDICT: This host cannot run Security Onion + target + Kali live." -ForegroundColor Red
    Write-Host "Use another host with 32 GB RAM, or run 2 VMs and import PCAP." -ForegroundColor Yellow
    exit 2
} elseif ($ramGb -lt 23) {
    Write-Host "VERDICT: 16 GB class. Possible only with old/light SO <= 6 GB and reduced target/Kali;" -ForegroundColor Yellow
    Write-Host "run Get-KaltaInventory.ps1 first. If SO is 8 GB+, use target+Kali and PCAP import." -ForegroundColor Yellow
    exit 0
} elseif ($ramGb -lt 30) {
    Write-Host "VERDICT: Conditional. 24 GB may work only with a smaller SO allocation." -ForegroundColor Yellow
    exit 0
} else {
    Write-Host "VERDICT: Host looks suitable for the 3-VM live lab." -ForegroundColor Green
    exit 0
}
