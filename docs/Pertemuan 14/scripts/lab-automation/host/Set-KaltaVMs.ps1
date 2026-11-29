#Requires -Version 5.1
<#
.SYNOPSIS
    Apply the KALTA FARM VM hardware/NIC profile to existing VirtualBox VMs.

.DESCRIPTION
    This script only edits existing VMs. It does not create or import them.
    All VMs must be powered off (or saved state discarded) first.

    Profile for a 16 GB host:
      Security Onion : 4096 MB, 4 vCPU, mgmt + monitor host-only, optional NAT
      Target         : 3072 MB, 2 vCPU, host-only + optional NAT
      Kali           : 2048 MB, 2 vCPU, host-only + optional NAT

    NAT is disabled by default because the lab must stay isolated. Use
    -EnableNat only while installing packages, then rerun with -DisableNat
    before attack/evidence work.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Set-KaltaVMs.ps1 -WhatIf

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Set-KaltaVMs.ps1 -EnableNat

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Set-KaltaVMs.ps1 -DisableNat
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ConfigPath = "",
    [switch]$EnableNat,
    [switch]$DisableNat,
    [switch]$SkipSoc,
    [switch]$NoSnapshot
)

$ErrorActionPreference = "Stop"
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot "..\config\lab-config.json" }
$script:VBox = $null

function Find-VBoxManage {
    $candidates = @(
        $env:VBOXMANAGE,
        "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
        "C:\Program Files (x86)\Oracle\VirtualBox\VBoxManage.exe",
        "/usr/bin/VBoxManage",
        "/usr/local/bin/VBoxManage"
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    if (-not $candidates -or $candidates.Count -eq 0) {
        throw "VBoxManage not found. Install VirtualBox or set VBOXMANAGE."
    }
    return @($candidates)[0]
}

function Invoke-VBox {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] VBoxManage {0}" -f ($Arguments -join " ")) -ForegroundColor DarkGray
        return @()
    }
    $output = & $script:VBox @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("VBoxManage {0} failed (exit {1}):`n{2}" -f ($Arguments -join " "), $LASTEXITCODE, ($output -join "`n"))
    }
    return $output
}

function Get-VMNames {
    $text = (& $script:VBox list vms 2>&1 | Out-String)
    $names = @()
    foreach ($line in ($text -split "\r?\n")) {
        $m = [regex]::Match($line, '^"(.+)"\s+\{([0-9a-fA-F-]+)\}')
        if ($m.Success) { $names += $m.Groups[1].Value }
    }
    return $names
}

function Get-VMState {
    param([string]$Name)
    $info = (& $script:VBox showvminfo $Name --machinereadable 2>&1 | Out-String)
    $m = [regex]::Match($info, '(?m)^VMState="?([^"\r\n]+)"?\s*$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return "unknown"
}

function Test-SnapshotExists {
    param([string]$Name, [string]$Snapshot)
    $text = (& $script:VBox snapshot $Name list 2>&1 | Out-String)
    return [regex]::IsMatch($text, ("(?m)^\s*Name:\s*" + [regex]::Escape($Snapshot) + "(?:\s+\(UUID:.*\))?\s*$"))
}

function New-LabSnapshot {
    param([string]$Name, [string]$Snapshot)
    if ($NoSnapshot) { return }
    if (Test-SnapshotExists -Name $Name -Snapshot $Snapshot) {
        Write-Host ("Snapshot {0} already exists on {1}" -f $Snapshot, $Name) -ForegroundColor DarkGray
        return
    }
    Write-Host ("Taking snapshot {0} on {1}..." -f $Snapshot, $Name) -ForegroundColor Cyan
    Invoke-VBox -Arguments @(
        "snapshot", $Name, "take", $Snapshot,
        "--description", "KALTA FARM lab before VM tuning; created by Set-KaltaVMs.ps1"
    ) | Out-Null
}

function Get-HostOnlyAdapter {
    param([string]$Ip = "192.168.56.1")

    $text = (& $script:VBox list hostonlyifs 2>&1 | Out-String)
    $adapters = @()
    foreach ($block in [regex]::Split($text, "\r?\n\r?\n")) {
        $nameMatch = [regex]::Match($block, "(?m)^Name:\s+(.+?)\s*$")
        if ($nameMatch.Success) {
            $ipMatch = [regex]::Match($block, "(?m)^IPAddress:\s+(\S+)\s*$")
            $adapters += [pscustomobject]@{
                Name = $nameMatch.Groups[1].Value.Trim()
                IPAddress = if ($ipMatch.Success) { $ipMatch.Groups[1].Value.Trim() } else { "" }
            }
        }
    }

    $byIp = $adapters | Where-Object { $_.IPAddress -eq $Ip } | Select-Object -First 1
    if ($byIp) { return $byIp.Name }

    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] would create host-only adapter with IP {0}" -f $Ip) -ForegroundColor DarkGray
        return "VirtualBox Host-Only Ethernet Adapter"
    }

    $output = Invoke-VBox -Arguments @("hostonlyif", "create")
    $joined = ($output -join "`n")
    $match = [regex]::Match($joined, "Interface '(.+?)' was successfully created")
    if (-not $match.Success) {
        throw "Could not parse new host-only adapter name from:`n$joined"
    }
    $name = $match.Groups[1].Value
    Invoke-VBox -Arguments @("hostonlyif", "ipconfig", $name, "--ip", $Ip, "--netmask", "255.255.255.0") | Out-Null
    Write-Host ("Created host-only adapter {0} ({1}/24)" -f $name, $Ip) -ForegroundColor Green
    return $name
}

function Apply-Common {
    param(
        [string]$Name,
        [int]$MemoryMB,
        [int]$Cpus,
        [int]$VramMB
    )
    Invoke-VBox -Arguments @(
        "modifyvm", $Name,
        "--memory", [string]$MemoryMB,
        "--cpus", [string]$Cpus,
        "--vram", [string]$VramMB,
        "--graphicscontroller", "vmsvga",
        "--ioapic", "on",
        "--rtcuseutc", "on",
        "--boot1", "disk", "--boot2", "dvd", "--boot3", "none", "--boot4", "none",
        "--vrde", "off"
    ) | Out-Null
}

$configFull = [IO.Path]::GetFullPath($ConfigPath)
if (-not (Test-Path -LiteralPath $configFull)) {
    throw "Config not found: $configFull. Run New-KaltaConfig.ps1 first."
}
$config = Get-Content -Raw -Encoding UTF8 -LiteralPath $configFull | ConvertFrom-Json

if (-not $config.vms.soc -or -not $config.vms.target -or -not $config.vms.kali) {
    throw "Config is missing one of vms.soc, vms.target, vms.kali."
}
if ($EnableNat -and $DisableNat) { throw "Use only one of -EnableNat and -DisableNat." }
$useNat = [bool]$config.natDuringSetup
if ($EnableNat) { $useNat = $true }
if ($DisableNat) { $useNat = $false }

$script:VBox = Find-VBoxManage
Write-Host ("VBoxManage: {0}" -f ((& $script:VBox --version 2>&1 | Out-String).Trim())) -ForegroundColor Cyan

$known = @(Get-VMNames)
$roles = @("soc", "target", "kali")
foreach ($role in $roles) {
    $vm = $config.vms.$role
    if (-not $vm -or -not $vm.name) { throw "Config missing vms.$role.name" }
    if ($known -notcontains $vm.name) { throw "VM not registered: $($vm.name) ($role)" }
    if ($SkipSoc -and $role -eq "soc") { continue }
    $state = Get-VMState -Name $vm.name
    if ($state -ne "poweroff" -and $state -ne "aborted") {
        throw "VM '$($vm.name)' is '$state'. Power it off completely (not saved) before changing hardware."
    }
}

$adapter = Get-HostOnlyAdapter -Ip "192.168.56.1"
Write-Host ("Host-only adapter: {0} (192.168.56.1/24)" -f $adapter) -ForegroundColor Cyan
Write-Host ("NAT during setup: {0}" -f $useNat) -ForegroundColor Cyan

foreach ($role in $roles) {
    if ($SkipSoc -and $role -eq "soc") { continue }
    $vm = $config.vms.$role
    $name = $vm.name
    Write-Host ""
    Write-Host ("Configuring {0}  [{1}]" -f $name, $role) -ForegroundColor Cyan
    New-LabSnapshot -Name $name -Snapshot "00-pre-tuning"
    Apply-Common -Name $name -MemoryMB ([int]$vm.memoryMB) -Cpus ([int]$vm.cpus) -VramMB $(if ($role -eq "kali") { 64 } else { 16 })

    $args = @("modifyvm", $name)
    if ($role -eq "soc") {
        # nic1 = management, nic2 = monitoring (promiscuous), nic3 = optional NAT
        $args += @(
            "--nic1", "hostonly", "--hostonlyadapter1", $adapter, "--nicpromisc1", "allow-all",
            "--nic2", "hostonly", "--hostonlyadapter2", $adapter, "--nicpromisc2", "allow-all",
            "--nic3", $(if ($useNat) { "nat" } else { "none" }),
            "--cableconnected1", "on", "--cableconnected2", "on", "--cableconnected3", "on"
        )
    } else {
        $args += @(
            "--nic1", "hostonly", "--hostonlyadapter1", $adapter, "--nicpromisc1", "deny",
            "--nic2", $(if ($useNat) { "nat" } else { "none" }),
            "--cableconnected1", "on", "--cableconnected2", "on"
        )
    }
    Invoke-VBox -Arguments $args | Out-Null

    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] would set {0}: {1} MB, {2} vCPU" -f $name, $vm.memoryMB, $vm.cpus) -ForegroundColor DarkGray
    } else {
        Write-Host ("Set {0}: {1} MB, {2} vCPU, host-only {3}" -f $name, $vm.memoryMB, $vm.cpus, $adapter) -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "VM hardware profile applied." -ForegroundColor Green
if ($useNat) {
    Write-Host "NAT is ON for setup. Disable it before Phase 2:" -ForegroundColor Yellow
    Write-Host "  powershell -ExecutionPolicy Bypass -File .\Set-KaltaVMs.ps1 -DisableNat" -ForegroundColor Yellow
} else {
    Write-Host "NAT is OFF. The lab is host-only (192.168.56.0/24)." -ForegroundColor Green
}
Write-Host "Next: powershell -ExecutionPolicy Bypass -File .\Start-KaltaVMs.ps1" -ForegroundColor Cyan
