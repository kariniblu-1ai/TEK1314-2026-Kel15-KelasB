#Requires -Version 5.1
<#
.SYNOPSIS
    One-command entry point for the KALTA FARM second-laptop lab.

.DESCRIPTION
    Sequence:
      1. detect/map the three existing VMs (first run only)
      2. apply RAM/CPU/NIC profile
      3. start Security Onion + target headless and Kali with a GUI
      4. optionally copy the bundle and run target baseline/harden/verify over SSH

    The first run needs a config. It is interactive unless -Auto is supplied and
    the VM names are unambiguous.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Start-Here.ps1 -EnableNat

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Start-Here.ps1 -Auto -EnableNat `
      -RunAll -TargetSshHost 192.168.56.20 -TargetSshUser blueadmin

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Start-Here.ps1 -DisableNat
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = "",
    [switch]$Auto,
    [switch]$EnableNat,
    [switch]$DisableNat,
    [switch]$NoStart,
    [switch]$RunBaseline,
    [switch]$RunHarden,
    [switch]$RunVerify,
    [switch]$RunAll,
    [string]$TargetSshHost = "",
    [string]$TargetSshUser = "",
    [string]$SshKeyPath = "",
    [int]$GuestBootWaitSeconds = 60
)

$ErrorActionPreference = "Stop"
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot "..\config\lab-config.json" }

function Invoke-Step {
    param([string]$Script, [string[]]$Arguments)
    $path = Join-Path $PSScriptRoot $Script
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing script: $path" }
    Write-Host ""
    Write-Host ("=== {0} ===" -f $Script) -ForegroundColor Cyan
    & $path @Arguments
    if (-not $?) { throw "$Script failed" }
}

$configFull = [IO.Path]::GetFullPath($ConfigPath)
if (-not (Test-Path -LiteralPath $configFull)) {
    $newArgs = @("-OutputPath", $configFull)
    if ($Auto) { $newArgs += "-Auto" }
    Invoke-Step -Script "New-KaltaConfig.ps1" -Arguments $newArgs
}

$setArgs = @("-ConfigPath", $configFull)
if ($EnableNat) { $setArgs += "-EnableNat" }
if ($DisableNat) { $setArgs += "-DisableNat" }
Invoke-Step -Script "Set-KaltaVMs.ps1" -Arguments $setArgs

if (-not $NoStart) {
    Invoke-Step -Script "Start-KaltaVMs.ps1" -Arguments @("-ConfigPath", $configFull)
}

$config = Get-Content -Raw -Encoding UTF8 -LiteralPath $configFull | ConvertFrom-Json
$user = if ($TargetSshUser) { $TargetSshUser } else { $config.vms.target.sshUser }
$hostIp = if ($TargetSshHost) { $TargetSshHost } else { $config.vms.target.ip }

if ($RunAll) {
    $RunBaseline = $true
    $RunHarden = $true
    $RunVerify = $true
}

if ($RunBaseline -or $RunHarden -or $RunVerify) {
    if ($NoStart) {
        Write-Warning "-NoStart was used; remote setup may fail if the target is not running."
    }
    if ($GuestBootWaitSeconds -gt 0) {
        Write-Host ""
        Write-Host ("Waiting {0}s for guest boot. Press Ctrl+C if you need to intervene." -f $GuestBootWaitSeconds) -ForegroundColor Yellow
        Start-Sleep -Seconds $GuestBootWaitSeconds
    }

    $remoteArgs = @(
        "-ConfigPath", $configFull,
        "-TargetSshHost", $hostIp,
        "-TargetSshUser", $user
    )
    if ($SshKeyPath) { $remoteArgs += @("-SshKeyPath", $SshKeyPath) }
    if ($RunAll) {
        $remoteArgs += @("-Stage", "all")
        Invoke-Step -Script "Invoke-TargetSetup.ps1" -Arguments $remoteArgs
    } else {
        $stages = @()
        if ($RunBaseline) { $stages += "baseline" }
        if ($RunHarden) { $stages += "harden" }
        if ($RunVerify) { $stages += "verify" }
        foreach ($stage in $stages) {
            $oneArgs = $remoteArgs + @("-Stage", $stage)
            Invoke-Step -Script "Invoke-TargetSetup.ps1" -Arguments $oneArgs
        }
    }
} else {
    $bundleRoot = Split-Path -Parent $PSScriptRoot
    Write-Host ""
    Write-Host "Host-side setup is done. Guest commands (copy the whole folder first):" -ForegroundColor Green
    Write-Host ""
    Write-Host ("  scp -r `"{0}`" {1}@{2}:/tmp/kalta-automation" -f $bundleRoot, $user, $hostIp) -ForegroundColor Gray
    Write-Host ("  ssh {0}@{1}" -f $user, $hostIp) -ForegroundColor Gray
    Write-Host "  sudo bash /tmp/kalta-automation/guest/kalta-target.sh baseline" -ForegroundColor Gray
    Write-Host ("  sudo KALTA_SSH_PUBKEY_FILE=/tmp/kalta-key.pub KALTA_ADMIN_USER={0} bash /tmp/kalta-automation/guest/kalta-target.sh harden" -f $user) -ForegroundColor Gray
    Write-Host "  sudo bash /tmp/kalta-automation/guest/kalta-target.sh verify" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Or rerun with -RunAll and target SSH details to do this automatically." -ForegroundColor Yellow
}

Write-Host ""
Write-Host ("Config: {0}" -f $configFull) -ForegroundColor Cyan
Write-Host ("Target: {0}@{1}" -f $user, $hostIp) -ForegroundColor Cyan
Write-Host "If NAT was enabled for package installation, disable it before Phase 2:" -ForegroundColor Yellow
Write-Host ("  powershell -ExecutionPolicy Bypass -File `"{0}\Set-KaltaVMs.ps1`" -DisableNat" -f $PSScriptRoot) -ForegroundColor Yellow
