#Requires -Version 5.1
<#
.SYNOPSIS
    Build the portable KALTA lab automation ZIP for the second laptop.

.DESCRIPTION
    Copies the host scripts, guest scripts, replica payload, and reference docs
    into a staging folder, removes cache/venv artifacts, then creates:
      E:\KALTA-transfer\KALTA-lab-automation.zip

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Build-KaltaAutomationKit.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Build-KaltaAutomationKit.ps1 `
      -OutputRoot "E:\KALTA-transfer" -Force
#>
[CmdletBinding()]
param(
    [string]$OutputRoot = "E:\KALTA-transfer",
    [switch]$Force,
    [switch]$NoZip
)

$ErrorActionPreference = "Stop"
$RepoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$Stage = Join-Path $OutputRoot "KALTA-lab-automation"
$Zip = Join-Path $OutputRoot "KALTA-lab-automation.zip"

if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot "replica\app.py"))) {
    throw "Repo root looks wrong: $RepoRoot"
}
if ((Test-Path -LiteralPath $Stage) -and -not $Force) {
    throw "Staging folder exists: $Stage. Use -Force."
}
if (Test-Path -LiteralPath $Stage) {
    Remove-Item -LiteralPath $Stage -Recurse -Force
}
New-Item -ItemType Directory -Path $Stage -Force | Out-Null

Write-Host "Staging $Stage" -ForegroundColor Cyan
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "README.md") -Destination $Stage
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "START-HERE.txt") -Destination $Stage
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "host") -Destination $Stage -Recurse
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "guest") -Destination $Stage -Recurse
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "config") -Destination $Stage -Recurse

$payload = Join-Path $Stage "payload\replica"
New-Item -ItemType Directory -Path (Split-Path -Parent $payload) -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $RepoRoot "replica") -Destination $payload -Recurse

# Never ship local secrets, venvs, or caches.
$removeNames = @("__pycache__", ".pytest_cache", "venv", ".venv", ".env")
Get-ChildItem -LiteralPath $payload -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object { $removeNames -contains $_.Name } |
    ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }

$ref = Join-Path $Stage "reference"
New-Item -ItemType Directory -Path $ref -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $RepoRoot "README.md") -Destination (Join-Path $ref "repo-README.md")
foreach ($dir in @("blueteam", "lab-setup", "redteam", "presentation-minggu9", "design")) {
    $src = Join-Path $RepoRoot "docs\$dir"
    if (Test-Path -LiteralPath $src) {
        Copy-Item -LiteralPath $src -Destination (Join-Path $ref $dir) -Recurse
    }
}
foreach ($file in @("purple-team-log.md", "logbook.md")) {
    $src = Join-Path $RepoRoot "docs\$file"
    if (Test-Path -LiteralPath $src) {
        Copy-Item -LiteralPath $src -Destination (Join-Path $ref $file)
    }
}

$commit = ""
try { $commit = (& git -C $RepoRoot rev-parse --short HEAD 2>$null | Out-String).Trim() } catch { }
@(
    "KALTA FARM lab automation kit"
    "Built: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    "Repo commit: $commit"
    "Purpose: second laptop, 3 VirtualBox VMs, host-only 192.168.56.0/24"
    "No passwords or .env files are included."
) | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $Stage "VERSION.txt")

# Remove any accidental .env from reference docs too (none expected).
Get-ChildItem -LiteralPath $Stage -Recurse -Force -Filter ".env" -ErrorAction SilentlyContinue |
    ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }

if (-not $NoZip) {
    if (Test-Path -LiteralPath $Zip) { Remove-Item -LiteralPath $Zip -Force }
    Compress-Archive -Path (Join-Path $Stage "*") -DestinationPath $Zip -CompressionLevel Optimal
    $hash = Get-FileHash -Algorithm SHA256 -LiteralPath $Zip
    "$($hash.Hash.ToLowerInvariant())  $(Split-Path -Leaf $Zip)" |
        Set-Content -Encoding ASCII -LiteralPath "$Zip.sha256"
    Write-Host ""
    Write-Host ("Built {0}" -f $Zip) -ForegroundColor Green
    Write-Host ("SHA256 {0}" -f $hash.Hash.ToLowerInvariant()) -ForegroundColor Cyan
} else {
    Write-Host "Staging complete (NoZip)." -ForegroundColor Green
}

Write-Host ""
Write-Host "Copy the ZIP to the second laptop, extract to E:\KALTA-lab, then run:" -ForegroundColor Cyan
Write-Host "  powershell -ExecutionPolicy Bypass -File .\host\Start-Here.ps1 -EnableNat" -ForegroundColor Yellow
