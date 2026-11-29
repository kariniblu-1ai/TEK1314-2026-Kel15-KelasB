#Requires -Version 5.1
<#
.SYNOPSIS
    Start the three KALTA lab VMs in the right mode.

.DESCRIPTION
    Security Onion and the target start headless to save host RAM. Kali starts
    with a GUI because the operator uses it interactively. The script only
    starts VMs that are powered off; running VMs are left alone.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Start-KaltaVMs.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Start-KaltaVMs.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ConfigPath = "",
    [switch]$NoKaliGui,
    [switch]$OnlyTarget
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

function Get-VMState {
    param([string]$Name)
    $info = (& $script:VBox showvminfo $Name --machinereadable 2>&1 | Out-String)
    $m = [regex]::Match($info, '(?m)^VMState="?([^"\r\n]+)"?\s*$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return "unknown"
}

function Start-LabVM {
    param([string]$Name, [string]$Type, [string]$Role)
    $state = Get-VMState -Name $Name
    if ($state -eq "running") {
        Write-Host ("{0} already running ({1})" -f $Name, $Role) -ForegroundColor Yellow
        return
    }
    if ($state -ne "poweroff" -and $state -ne "aborted" -and $state -ne "saved") {
        Write-Warning "VM '$Name' is '$state'; not starting it."
        return
    }
    if ($state -eq "saved") {
        Write-Warning "VM '$Name' is in saved state. Start it interactively and discard/save as appropriate."
        return
    }
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] VBoxManage startvm `"{0}`" --type {1}" -f $Name, $Type) -ForegroundColor DarkGray
        return
    }
    Write-Host ("Starting {0} as {1}..." -f $Name, $Type) -ForegroundColor Cyan
    $output = & $script:VBox startvm $Name --type $Type 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("Could not start {0}:`n{1}" -f $Name, ($output -join "`n"))
    }
    Write-Host ($output -join "`n") -ForegroundColor Green
}

$configFull = [IO.Path]::GetFullPath($ConfigPath)
if (-not (Test-Path -LiteralPath $configFull)) {
    throw "Config not found: $configFull. Run New-KaltaConfig.ps1 first."
}
$config = Get-Content -Raw -Encoding UTF8 -LiteralPath $configFull | ConvertFrom-Json
$script:VBox = Find-VBoxManage

Write-Host ("Target IP : {0}" -f $config.vms.target.ip) -ForegroundColor Cyan
Write-Host ("Kali IP   : {0}" -f $config.vms.kali.ip) -ForegroundColor Cyan
Write-Host ("SO IP     : {0}" -f $config.vms.soc.ip) -ForegroundColor Cyan
Write-Host ""

if (-not $OnlyTarget) {
    Start-LabVM -Name $config.vms.soc.name -Type "headless" -Role "Security Onion"
}
Start-LabVM -Name $config.vms.target.name -Type "headless" -Role "target"
if (-not $OnlyTarget) {
    if ($NoKaliGui) {
        Start-LabVM -Name $config.vms.kali.name -Type "headless" -Role "Kali"
    } else {
        Start-LabVM -Name $config.vms.kali.name -Type "gui" -Role "Kali"
    }
}

Write-Host ""
Write-Host "Wait 60-120 seconds for guests to boot." -ForegroundColor Cyan
Write-Host ("Target console: VBoxManage startvm `"{0}`" --type separate" -f $config.vms.target.name) -ForegroundColor DarkGray
Write-Host ("Check target:   ping {0}" -f $config.vms.target.ip) -ForegroundColor DarkGray
Write-Host ("SSH target:     ssh {0}@{1}" -f $config.vms.target.sshUser, $config.vms.target.ip) -ForegroundColor DarkGray
