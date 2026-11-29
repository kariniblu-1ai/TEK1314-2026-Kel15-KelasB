#Requires -Version 5.1
<#
.SYNOPSIS
    Export the three KALTA VMs as OVF 2.0 appliances for transfer/backup.

.DESCRIPTION
    All VMs must be powered off. Exports use OVF 2.0 with a manifest and a
    SHA256 checksum file. This can take a long time and needs free disk space
    roughly equal to the used disk of each VM.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Export-KaltaVMs.ps1 -WhatIf

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Export-KaltaVMs.ps1 `
      -ExportDir "E:\KALTA-transfer\ova-final"
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ConfigPath = "",
    [string]$ExportDir = "E:\KALTA-transfer\ova-final",
    [ValidateSet("all", "soc", "target", "kali")]
    [string]$Only = "all"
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

$configFull = [IO.Path]::GetFullPath($ConfigPath)
if (-not (Test-Path -LiteralPath $configFull)) { throw "Config not found: $ConfigPath" }
$config = Get-Content -Raw -Encoding UTF8 -LiteralPath $configFull | ConvertFrom-Json
$script:VBox = Find-VBoxManage

$roles = if ($Only -eq "all") { @("soc", "target", "kali") } else { @($Only) }
if (-not (Test-Path -LiteralPath $ExportDir)) {
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] would create {0}" -f $ExportDir) -ForegroundColor DarkGray
    } else {
        New-Item -ItemType Directory -Path $ExportDir -Force | Out-Null
    }
}

$results = @()
foreach ($role in $roles) {
    $vm = $config.vms.$role
    if (-not $vm -or -not $vm.name) { throw "Config missing vms.$role" }
    $state = Get-VMState -Name $vm.name
    if ($state -ne "poweroff") {
        throw "VM '$($vm.name)' is '$state'; power it off before export."
    }
    $fileName = "KALTA-{0}.ova" -f $role
    $outPath = Join-Path $ExportDir $fileName
    if (Test-Path -LiteralPath $outPath) {
        $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $outPath = Join-Path $ExportDir ("KALTA-{0}-{1}.ova" -f $role, $stamp)
    }

    Write-Host ""
    Write-Host ("Exporting {0} -> {1}" -f $vm.name, $outPath) -ForegroundColor Cyan
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] VBoxManage export `"{0}`" --output `"{1}`" --ovf20 --manifest" -f $vm.name, $outPath) -ForegroundColor DarkGray
        continue
    }

    $output = & $script:VBox export $vm.name --output $outPath --ovf20 --manifest 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("Export of {0} failed:`n{1}" -f $vm.name, ($output -join "`n"))
    }
    $hash = Get-FileHash -Algorithm SHA256 -LiteralPath $outPath
    $hashLine = "{0}  {1}" -f $hash.Hash.ToLowerInvariant(), (Split-Path -Leaf $outPath)
    $hashFile = "$outPath.sha256"
    $hashLine | Set-Content -Encoding ASCII -LiteralPath $hashFile
    $results += [pscustomobject]@{
        Role = $role
        VM = $vm.name
        Ova = $outPath
        SHA256 = $hash.Hash.ToLowerInvariant()
        HashFile = $hashFile
    }
    Write-Host ("Exported and hashed: {0}" -f $outPath) -ForegroundColor Green
}

if ($results.Count -gt 0) {
    $manifestPath = Join-Path $ExportDir "SHA256SUMS.txt"
    $results | ForEach-Object { "{0}  {1}" -f $_.SHA256, (Split-Path -Leaf $_.Ova) } |
        Set-Content -Encoding ASCII -LiteralPath $manifestPath
    Write-Host ""
    Write-Host ("Wrote {0}" -f $manifestPath) -ForegroundColor Green
    $results | Format-Table Role, VM, Ova -AutoSize
}
