#Requires -Version 5.1
<#
.SYNOPSIS
    Copy the automation bundle to the target VM and run baseline/harden/verify.

.DESCRIPTION
    This is the optional remote driver. It uses the Windows OpenSSH client
    (ssh.exe/scp.exe), so the target must already have SSH enabled and the
    chosen user must be able to sudo. You will be prompted for the target
    password (and sudo password) on the first connection.

    For A2 (key-only SSH), the script can generate an ed25519 key and install
    its public half before password authentication is disabled. Keep the
    private key on the Windows host; it is never copied to the VM.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Invoke-TargetSetup.ps1 -Stage all

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Invoke-TargetSetup.ps1 `
      -Stage harden -TargetSshHost 192.168.56.20 -TargetSshUser blueadmin `
      -SshKeyPath "$env:USERPROFILE\.ssh\kalta_lab"
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ConfigPath = "",
    [ValidateSet("baseline", "harden", "verify", "all")]
    [string]$Stage = "all",
    [string]$TargetSshHost = "",
    [string]$TargetSshUser = "",
    [string]$SshKeyPath = "",
    [string]$BundlePath = "",
    [string]$RemoteRoot = "/tmp/kalta-automation",
    [switch]$NoCopy,
    [switch]$NoSnapshot
)

$ErrorActionPreference = "Stop"

function Find-VBoxManage {
    $candidates = @(
        $env:VBOXMANAGE,
        "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe",
        "C:\Program Files (x86)\Oracle\VirtualBox\VBoxManage.exe"
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    if (-not $candidates -or $candidates.Count -eq 0) { return $null }
    return @($candidates)[0]
}

function Test-SnapshotExists {
    param([string]$VBox, [string]$Name, [string]$Snapshot)
    $text = (& $VBox snapshot $Name list 2>&1 | Out-String)
    return [regex]::IsMatch($text, ("(?m)^\s*Name:\s*" + [regex]::Escape($Snapshot) + "(?:\s+\(UUID:.*\))?\s*$"))
}

function New-LabSnapshot {
    param([string]$Name, [string]$Snapshot, [string]$Description)
    if ($NoSnapshot) { return }
    $vbox = Find-VBoxManage
    if (-not $vbox) {
        Write-Warning "VBoxManage not found; skipping snapshot $Snapshot."
        return
    }
    if (Test-SnapshotExists -VBox $vbox -Name $Name -Snapshot $Snapshot) {
        Write-Host ("Snapshot {0} already exists on {1}" -f $Snapshot, $Name) -ForegroundColor DarkGray
        return
    }
    Write-Host ("Taking snapshot {0} on {1}..." -f $Snapshot, $Name) -ForegroundColor Cyan
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] VBoxManage snapshot `"{0}`" take {1} --description `"{2}`"" -f $Name, $Snapshot, $Description) -ForegroundColor DarkGray
        return
    }
    $out = & $vbox snapshot $Name take $Snapshot --description $Description 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("Snapshot {0} failed on {1}:`n{2}" -f $Snapshot, $Name, ($out -join "`n"))
    }
    Write-Host ("Snapshot created: {0}" -f $Snapshot) -ForegroundColor Green
}
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot "..\config\lab-config.json" }
if (-not $BundlePath) { $BundlePath = Join-Path $PSScriptRoot ".." }

function Get-CommandPath {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if (-not $cmd) { return $null }
    return $cmd.Source
}

function Invoke-Native {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$Label
    )
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] {0} {1}" -f $Exe, ($Arguments -join " ")) -ForegroundColor DarkGray
        return
    }
    Write-Host ("+ {0} {1}" -f $Exe, ($Arguments -join " ")) -ForegroundColor DarkGray
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw ("{0} failed with exit code {1}" -f $Label, $LASTEXITCODE)
    }
}

if (-not (Test-Path -LiteralPath $ConfigPath)) {
    throw "Config not found: $ConfigPath. Run New-KaltaConfig.ps1 first."
}
$config = Get-Content -Raw -Encoding UTF8 -LiteralPath $ConfigPath | ConvertFrom-Json
if (-not $TargetSshHost) { $TargetSshHost = $config.vms.target.ip }
if (-not $TargetSshUser) { $TargetSshUser = $config.vms.target.sshUser }
if (-not $TargetSshHost -or -not $TargetSshUser) {
    throw "Target SSH host/user missing. Pass -TargetSshHost and -TargetSshUser."
}

$bundleRoot = [IO.Path]::GetFullPath($BundlePath)
if (-not (Test-Path -LiteralPath (Join-Path $bundleRoot "guest\kalta-target.sh"))) {
    throw "Bundle root does not contain guest\kalta-target.sh: $bundleRoot"
}

$ssh = Get-CommandPath "ssh.exe"
if (-not $ssh) { $ssh = Get-CommandPath "ssh" }
$scp = Get-CommandPath "scp.exe"
if (-not $scp) { $scp = Get-CommandPath "scp" }
$keygen = Get-CommandPath "ssh-keygen.exe"
if (-not $keygen) { $keygen = Get-CommandPath "ssh-keygen" }
if (-not $ssh -or -not $scp) {
    throw "OpenSSH client not found (ssh.exe/scp.exe). Install the Windows OpenSSH Client feature."
}

if (-not $SshKeyPath) {
    $SshKeyPath = Join-Path $env:USERPROFILE ".ssh\kalta_lab"
}
if ($Stage -in @("harden", "all") -and -not (Test-Path -LiteralPath $SshKeyPath)) {
    if (-not $keygen) {
        Write-Warning "ssh-keygen not found; harden will keep password authentication enabled (A2 incomplete)."
    } else {
        $keyDir = Split-Path -Parent $SshKeyPath
        if (-not (Test-Path -LiteralPath $keyDir)) { New-Item -ItemType Directory -Path $keyDir -Force | Out-Null }
        Write-Host "Generating lab SSH key: $SshKeyPath" -ForegroundColor Cyan
        Invoke-Native -Exe $keygen -Arguments @("-t", "ed25519", "-f", $SshKeyPath, "-N", "", "-C", "kalta-lab") -Label "ssh-keygen"
    }
}
$hasKey = (Test-Path -LiteralPath $SshKeyPath) -and (Test-Path -LiteralPath ($SshKeyPath + ".pub"))

$sshArgs = @("-o", "StrictHostKeyChecking=accept-new", "-o", "ServerAliveInterval=30")
$scpArgs = @("-o", "StrictHostKeyChecking=accept-new")
if ($hasKey) {
    $sshArgs += @("-i", $SshKeyPath)
    $scpArgs += @("-i", $SshKeyPath)
}
$target = "{0}@{1}" -f $TargetSshUser, $TargetSshHost

if (-not $NoCopy) {
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] would copy {0} to {1}:{2}" -f $bundleRoot, $target, $RemoteRoot) -ForegroundColor DarkGray
    } else {
        # Remove only the fixed /tmp staging directory, then copy the bundle.
        Invoke-Native -Exe $ssh -Arguments ($sshArgs + @($target, "rm -rf '$RemoteRoot'")) -Label "remote cleanup"
        Invoke-Native -Exe $scp -Arguments ($scpArgs + @("-r", $bundleRoot, ("{0}:{1}" -f $target, $RemoteRoot))) -Label "scp bundle"

        # Depending on the scp version, the result can be the bundle contents
        # directly or a nested directory. Detect it once and use the real path.
        $probe = & $ssh @sshArgs $target "if [ -f '$RemoteRoot/guest/kalta-target.sh' ]; then echo '$RemoteRoot'; elif [ -f '$RemoteRoot/KALTA-lab-automation/guest/kalta-target.sh' ]; then echo '$RemoteRoot/KALTA-lab-automation'; else echo MISSING; fi"
        if ($LASTEXITCODE -ne 0) { throw "Could not inspect remote staging directory." }
        $found = (($probe | Out-String).Trim() -split "\r?\n")[-1]
        if ($found -eq "MISSING" -or -not $found) {
            throw "Remote bundle not found under $RemoteRoot after scp."
        }
        $RemoteRoot = $found
    }
}

$remoteScript = "$RemoteRoot/guest/kalta-target.sh"
Write-Host ""
Write-Host ("Target : {0}" -f $target) -ForegroundColor Cyan
Write-Host ("Script : {0}" -f $remoteScript) -ForegroundColor Cyan
Write-Host ("Stage  : {0}" -f $Stage) -ForegroundColor Cyan
Write-Host ("Key    : {0}" -f $(if ($hasKey) { $SshKeyPath } else { "(none - A2 will be skipped)" })) -ForegroundColor Cyan
Write-Host ""

function Invoke-RemoteStage {
    param([string]$Name)
    $cmd = "sudo bash '$remoteScript' $Name"
    Write-Host ("=== {0} ===" -f $Name) -ForegroundColor Green
    Invoke-Native -Exe $ssh -Arguments ($sshArgs + @("-t", $target, $cmd)) -Label "remote $Name"
}

if ($Stage -eq "baseline" -or $Stage -eq "all") {
    Invoke-RemoteStage "baseline"
    New-LabSnapshot -Name $config.vms.target.name -Snapshot "01-baseline" `
        -Description "KALTA target after baseline install and before hardening"
}

if ($Stage -eq "harden" -or $Stage -eq "all") {
    if ($hasKey) {
        $pub = $SshKeyPath + ".pub"
        if (-not $WhatIfPreference) {
            Invoke-Native -Exe $scp -Arguments ($scpArgs + @($pub, ("{0}:/tmp/kalta-key.pub" -f $target))) -Label "scp public key"
        } else {
            Write-Host ("[WhatIf] scp {0} {1}:/tmp/kalta-key.pub" -f $pub, $target) -ForegroundColor DarkGray
        }
        $cmd = "sudo env KALTA_SSH_PUBKEY_FILE=/tmp/kalta-key.pub KALTA_ADMIN_USER='$TargetSshUser' bash '$remoteScript' harden"
    } else {
        $cmd = "sudo env KALTA_ADMIN_USER='$TargetSshUser' bash '$remoteScript' harden"
    }
    Write-Host "=== harden ===" -ForegroundColor Green
    Invoke-Native -Exe $ssh -Arguments ($sshArgs + @("-t", $target, $cmd)) -Label "remote harden"
    New-LabSnapshot -Name $config.vms.target.name -Snapshot "02-hardened" `
        -Description "KALTA target after hardening and verification"
}

if ($Stage -eq "verify" -or $Stage -eq "all") {
    Invoke-RemoteStage "verify"
}

Write-Host ""
Write-Host "Done. Evidence is under /root/kalta-evidence and /home/$TargetSshUser/kalta-evidence on the target." -ForegroundColor Green
Write-Host "If the target kernel/OpenSSH was upgraded, reboot the VM and run -Stage verify." -ForegroundColor Yellow
