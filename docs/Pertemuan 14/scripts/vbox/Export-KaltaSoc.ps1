#Requires -Version 5.1
<#
.SYNOPSIS
    Export an existing VirtualBox VM as an OVA for transfer to the second host.

.DESCRIPTION
    The VM must be powered off. The OVA is written to -OutputPath and a SHA256
    file is created next to it. Run this on the current laptop to move the
    existing Security Onion VM to the second lab host.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Export-KaltaSoc.ps1 `
      -VmName "CyberOps Security Onion" `
      -OutputPath "E:\KALTA-transfer\soc-monitor.ova"
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$VmName = "CyberOps Security Onion",
    [string]$OutputPath = "E:\KALTA-transfer\soc-monitor.ova",
    [switch]$Force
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
        throw "VBoxManage not found."
    }
    return @($candidates)[0]
}

$vbox = Find-VBoxManage
$vmList = (& $vbox list vms 2>&1 | Out-String)
if (-not [regex]::IsMatch($vmList, '(?m)^"' + [regex]::Escape($VmName) + '"\s+\{')) {
    throw "VM '$VmName' is not registered in VirtualBox."
}

$stateText = (& $vbox showvminfo $VmName --machinereadable 2>&1 | Out-String)
$stateMatch = [regex]::Match($stateText, '(?m)^VMState="([^"]+)"')
if (-not $stateMatch.Success) {
    throw "Could not read VM state for '$VmName'."
}
$state = $stateMatch.Groups[1].Value
if ($state -ne "poweroff") {
    throw "VM '$VmName' is '$state'. Power it off before exporting."
}

$outputDir = Split-Path -Parent $OutputPath
if (-not $outputDir) {
    throw "OutputPath must include a directory: $OutputPath"
}
if (-not $WhatIfPreference) {
    if (-not (Test-Path -LiteralPath $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }
    if ((Test-Path -LiteralPath $OutputPath) -and -not $Force) {
        throw "Output already exists: $OutputPath (use -Force to overwrite)."
    }
}

$sizeNote = "Export can take 10-30 minutes and needs free space roughly equal to the VM's allocated disk."
Write-Host $sizeNote -ForegroundColor Yellow

if ($WhatIfPreference) {
    Write-Host "[WhatIf] VBoxManage export `"$VmName`" --output `"$OutputPath`" --ovf20" -ForegroundColor DarkGray
    return
}

if ($PSCmdlet.ShouldProcess($VmName, "Export to $OutputPath")) {
    & $vbox export $VmName --output $OutputPath --ovf20 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "VBoxManage export failed (exit $LASTEXITCODE)."
    }
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $OutputPath).Hash.ToLowerInvariant()
    $hashFile = "$OutputPath.sha256"
    "$hash  $(Split-Path -Leaf $OutputPath)" | Set-Content -Encoding ASCII -LiteralPath $hashFile
    Write-Host "Exported: $OutputPath" -ForegroundColor Green
    Write-Host "SHA256 : $hash" -ForegroundColor Green
    Write-Host "Hash   : $hashFile" -ForegroundColor Green
}
