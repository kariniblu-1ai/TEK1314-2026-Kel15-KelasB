#Requires -Version 5.1
<#
.SYNOPSIS
    Build the KALTA lab role map from the VirtualBox VMs already on this host.

.DESCRIPTION
    Existing VMs on the second laptop are reused. This script does not create,
    import, or delete VMs. It only writes config/lab-config.json, which the
    other host scripts read.

    Run it once, check the role mapping, then run Set-KaltaVMs.ps1.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\New-KaltaConfig.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\New-KaltaConfig.ps1 -Auto
#>
[CmdletBinding()]
param(
    [string]$OutputPath = "",
    [switch]$Auto,
    [switch]$Force,
    [string]$SocName = "",
    [string]$TargetName = "",
    [string]$KaliName = "",
    [int]$SocRamMB = 0,
    [int]$TargetRamMB = 0,
    [int]$KaliRamMB = 0,
    [int]$SocCpus = 0,
    [int]$TargetCpus = 0,
    [int]$KaliCpus = 0,
    [string]$SocIp = "192.168.56.30",
    [string]$TargetIp = "192.168.56.20",
    [string]$KaliIp = "192.168.56.10",
    [string]$TargetSshUser = "blueadmin"
)

$ErrorActionPreference = "Stop"
if (-not $OutputPath) { $OutputPath = Join-Path $PSScriptRoot "..\config\lab-config.json" }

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

function Get-VMInventory {
    param([string]$VBox)

    $text = (& $VBox list vms 2>&1 | Out-String)
    $names = @()
    foreach ($line in ($text -split "\r?\n")) {
        $m = [regex]::Match($line, '^"(.+)"\s+\{([0-9a-fA-F-]+)\}')
        if ($m.Success) { $names += $m.Groups[1].Value }
    }

    $items = @()
    foreach ($name in $names) {
        $info = (& $VBox showvminfo $name --machinereadable 2>&1 | Out-String)
        $memory = 0
        $cpus = 0
        $ostype = ""
        $state = ""
        $m = [regex]::Match($info, '(?m)^memory="?(\d+)"?\s*$')
        if ($m.Success) { $memory = [int]$m.Groups[1].Value }
        $m = [regex]::Match($info, '(?m)^cpus="?(\d+)"?\s*$')
        if ($m.Success) { $cpus = [int]$m.Groups[1].Value }
        $m = [regex]::Match($info, '(?m)^ostype="?([^"\r\n]+)"?\s*$')
        if ($m.Success) { $ostype = $m.Groups[1].Value.Trim() }
        $m = [regex]::Match($info, '(?m)^VMState="?([^"\r\n]+)"?\s*$')
        if ($m.Success) { $state = $m.Groups[1].Value.Trim() }

        $items += [pscustomobject]@{
            Name = $name
            MemoryMB = $memory
            Cpus = $cpus
            OsType = $ostype
            State = $state
        }
    }
    return $items
}

function Select-Role {
    param(
        [object[]]$Inventory,
        [string]$Role,
        [string]$Pattern,
        [string]$ExplicitName,
        [string[]]$UsedNames
    )

    if ($ExplicitName) {
        $match = $Inventory | Where-Object { $_.Name -eq $ExplicitName } | Select-Object -First 1
        if (-not $match) { throw "VM not found: $ExplicitName" }
        return $match
    }

    $candidates = @($Inventory | Where-Object {
        $_.Name -match $Pattern -and ($UsedNames -notcontains $_.Name)
    })
    if ($candidates.Count -eq 1) {
        return @($candidates)[0]
    }

    if ($Auto) {
        if ($candidates.Count -eq 0) {
            throw "Cannot auto-detect the $Role VM. Available VMs: $($Inventory.Name -join ', '). Pass -${Role}Name."
        }
        throw "Multiple VMs match the $Role role: $($candidates.Name -join ', '). Pass -${Role}Name."
    }

    Write-Host ""
    Write-Host "Available VMs:" -ForegroundColor Cyan
    $i = 1
    foreach ($vm in $Inventory) {
        Write-Host ("  [{0}] {1}  ({2} MB, {3} vCPU, {4}, {5})" -f $i, $vm.Name, $vm.MemoryMB, $vm.Cpus, $vm.OsType, $vm.State)
        $i++
    }
    $default = if ($candidates.Count -gt 0) { $candidates[0].Name } else { "" }
    while ($true) {
        $prompt = "VM name for $Role"
        if ($default) { $prompt += " [$default]" }
        $answer = Read-Host $prompt
        if (-not $answer) { $answer = $default }
        if ($answer) {
            $match = $Inventory | Where-Object { $_.Name -eq $answer } | Select-Object -First 1
            if ($match) { return $match }
        }
        Write-Host "Enter an existing VM name." -ForegroundColor Yellow
    }
}

$vbox = Find-VBoxManage
Write-Host ("VBoxManage: {0}" -f ((& $vbox --version 2>&1 | Out-String).Trim())) -ForegroundColor Cyan
$inventory = @(Get-VMInventory -VBox $vbox)
if ($inventory.Count -eq 0) {
    throw "No registered VirtualBox VMs found on this host."
}

$configFull = [IO.Path]::GetFullPath($OutputPath)
if ((Test-Path -LiteralPath $configFull) -and -not $Force) {
    Write-Host "Config already exists: $configFull" -ForegroundColor Yellow
    Write-Host "Use -Force to overwrite it." -ForegroundColor Yellow
    exit 0
}

$used = @()
$soc = Select-Role -Inventory $inventory -Role "Soc" -Pattern 'Security\s*Onion|CyberOps|\bSO\b|\bSoc\b' -ExplicitName $SocName -UsedNames $used
$used += $soc.Name
# Detect Kali before the broad target pattern: names such as "KALTA-kali"
# must not be stolen by the target matcher.
$kali = Select-Role -Inventory $inventory -Role "Kali" -Pattern 'Kali' -ExplicitName $KaliName -UsedNames $used
$used += $kali.Name
$target = Select-Role -Inventory $inventory -Role "Target" -Pattern 'Ubuntu|LabVM|Lab.?VM|target|iot|KALTA' -ExplicitName $TargetName -UsedNames $used

if ($Auto) {
    if (-not $SocIp) { throw "SocIp is empty" }
} else {
    $a = Read-Host "Security Onion IP [$SocIp]"
    if ($a) { $SocIp = $a }
    $a = Read-Host "Target IP [$TargetIp]"
    if ($a) { $TargetIp = $a }
    $a = Read-Host "Kali IP [$KaliIp]"
    if ($a) { $KaliIp = $a }
    $a = Read-Host "Target SSH user [$TargetSshUser]"
    if ($a) { $TargetSshUser = $a }
}

$hostRamGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
if ($SocRamMB -le 0)  { $SocRamMB = if ($hostRamGB -le 18) { 4096 } else { 8192 } }
if ($TargetRamMB -le 0) { $TargetRamMB = if ($hostRamGB -le 18) { 3072 } else { 4096 } }
if ($KaliRamMB -le 0) { $KaliRamMB = if ($hostRamGB -le 18) { 2048 } else { 4096 } }
if ($SocCpus -le 0) { $SocCpus = [math]::Min(4, [Environment]::ProcessorCount) }
if ($TargetCpus -le 0) { $TargetCpus = [math]::Min(2, [Environment]::ProcessorCount) }
if ($KaliCpus -le 0) { $KaliCpus = [math]::Min(2, [Environment]::ProcessorCount) }

$config = [ordered]@{
    generatedAt = (Get-Date).ToString("s")
    hostRamGB = $hostRamGB
    natDuringSetup = $false
    hostOnly = [ordered]@{
        ip = "192.168.56.1"
        adapter = ""
    }
    vms = [ordered]@{
        soc = [ordered]@{
            name = $soc.Name
            role = "soc"
            memoryMB = $SocRamMB
            cpus = $SocCpus
            ip = $SocIp
        }
        target = [ordered]@{
            name = $target.Name
            role = "target"
            memoryMB = $TargetRamMB
            cpus = $TargetCpus
            ip = $TargetIp
            sshUser = $TargetSshUser
        }
        kali = [ordered]@{
            name = $kali.Name
            role = "kali"
            memoryMB = $KaliRamMB
            cpus = $KaliCpus
            ip = $KaliIp
        }
    }
}

$dir = Split-Path -Parent $configFull
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$config | ConvertTo-Json -Depth 8 | Set-Content -Encoding UTF8 -LiteralPath $configFull

Write-Host ""
Write-Host "Wrote $configFull" -ForegroundColor Green
Write-Host ("Roles: SOC={0} ({1} MB), target={2} ({3} MB, SSH {4}), Kali={5} ({6} MB)" -f `
    $soc.Name, $SocRamMB, $target.Name, $TargetRamMB, $TargetSshUser, $kali.Name, $KaliRamMB) -ForegroundColor Cyan
Write-Host "Next: powershell -ExecutionPolicy Bypass -File .\Set-KaltaVMs.ps1" -ForegroundColor Cyan
