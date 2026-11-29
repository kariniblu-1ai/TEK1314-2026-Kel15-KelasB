#Requires -Version 5.1
<#
.SYNOPSIS
    Create the KALTA FARM target and Kali VMs, and optionally import Security Onion.

.DESCRIPTION
    This script only creates VirtualBox VM shells, disks, host-only networking,
    and attaches installer ISOs. It does NOT install the guest operating systems.

    Run Test-KaltaHost.ps1 first. Use -WhatIf to preview every VBoxManage call.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\New-KaltaLab.ps1 -WhatIf `
      -VmRoot "E:\VirtualBox VMs\KALTA" `
      -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
      -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso"

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\New-KaltaLab.ps1 `
      -VmRoot "E:\VirtualBox VMs\KALTA" `
      -UbuntuIso "E:\ISOs\ubuntu-22.04.5-live-server-amd64.iso" `
      -KaliIso "E:\ISOs\kali-linux-installer-amd64.iso" `
      -SocOva "E:\KALTA-transfer\soc-monitor.ova"
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$VmRoot = "E:\VirtualBox VMs\KALTA",
    [Parameter(Mandatory = $true)][string]$UbuntuIso,
    [Parameter(Mandatory = $true)][string]$KaliIso,
    [string]$SocOva = "",
    [string]$HostOnlyName = "",
    [string]$HostIp = "192.168.56.1",
    [string]$TargetName = "KALTA-target",
    [string]$KaliName = "KALTA-kali",
    [string]$SocName = "KALTA-soc",
    [int]$TargetRamMB = 4096,
    [int]$KaliRamMB = 4096,
    [int]$SocRamMB = 16384,
    [int]$TargetCpus = 2,
    [int]$KaliCpus = 2,
    [int]$SocCpus = 4,
    [int]$TargetDiskGB = 40,
    [int]$KaliDiskGB = 40,
    [int]$TargetVramMB = 16,
    [int]$KaliVramMB = 64,
    [switch]$SkipSoc,
    [switch]$SkipHostOnly
)

$ErrorActionPreference = "Stop"
$script:VBox = $null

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
        throw "VBoxManage not found. Install VirtualBox 7.x or set VBOXMANAGE."
    }
    return @($candidates)[0]
}

function Invoke-VBox {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )
    if ($WhatIfPreference) {
        Write-Host ("[WhatIf] & VBoxManage {0}" -f ($Arguments -join " ")) -ForegroundColor DarkGray
        return @()
    }
    $output = & $script:VBox @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("VBoxManage {0} failed (exit {1}):`n{2}" -f ($Arguments -join " "), $LASTEXITCODE, ($output -join "`n"))
    }
    return $output
}

function Test-VMExists {
    param([string]$Name)
    $text = (& $script:VBox list vms 2>&1 | Out-String)
    return [regex]::IsMatch($text, '(?m)^"' + [regex]::Escape($Name) + '"\s+\{')
}

function Get-HostOnlyAdapter {
    param([string]$PreferredName, [string]$Ip, [switch]$SkipCreate)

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

    if ($PreferredName) {
        $selected = $adapters | Where-Object { $_.Name -eq $PreferredName } | Select-Object -First 1
        if (-not $selected) {
            throw "Host-only adapter '$PreferredName' not found. Create it or omit -HostOnlyName."
        }
        if ($selected.IPAddress -and $selected.IPAddress -ne $Ip) {
            Write-Warning "Adapter '$PreferredName' has IP $($selected.IPAddress), not $Ip. Using it as requested."
        }
        return $selected.Name
    }

    $byIp = $adapters | Where-Object { $_.IPAddress -eq $Ip } | Select-Object -First 1
    if ($byIp) {
        return $byIp.Name
    }

    if ($SkipCreate) {
        throw "No host-only adapter has IP $Ip and -SkipHostOnly was specified."
    }

    if (-not $PSCmdlet.ShouldProcess("host-only adapter $Ip", "Create")) {
        return "VirtualBox Host-Only Ethernet Adapter"
    }

    $output = Invoke-VBox -Arguments @("hostonlyif", "create")
    $joined = ($output -join "`n")
    $match = [regex]::Match($joined, "Interface '(.+?)' was successfully created")
    if (-not $match.Success) {
        throw "Could not parse the new host-only adapter name from VBoxManage output:`n$joined"
    }
    $createdName = $match.Groups[1].Value
    Invoke-VBox -Arguments @("hostonlyif", "ipconfig", $createdName, "--ip", $Ip, "--netmask", "255.255.255.0") | Out-Null
    return $createdName
}

function New-LabVM {
    param(
        [string]$Name,
        [string]$OsType,
        [string]$Iso,
        [int]$RamMB,
        [int]$Cpus,
        [int]$DiskGB,
        [int]$VramMB
    )

    if (Test-VMExists -Name $Name) {
        Write-Warning "VM '$Name' already exists; leaving it unchanged."
        return
    }

    if (-not $WhatIfPreference) {
        if (-not (Test-Path -LiteralPath $Iso)) {
            throw "ISO not found: $Iso"
        }
        if (-not (Test-Path -LiteralPath $VmRoot)) {
            New-Item -ItemType Directory -Path $VmRoot -Force | Out-Null
        }
    }

    $vmDir = Join-Path $VmRoot $Name
    $disk = Join-Path $vmDir ("{0}.vdi" -f $Name)

    Invoke-VBox -Arguments @(
        "createvm", "--name", $Name, "--ostype", $OsType,
        "--register", "--basefolder", $VmRoot
    ) | Out-Null

    if (-not $WhatIfPreference -and -not (Test-Path -LiteralPath $vmDir)) {
        New-Item -ItemType Directory -Path $vmDir -Force | Out-Null
    }

    Invoke-VBox -Arguments @(
        "createmedium", "disk", "--filename", $disk,
        "--size", [string]($DiskGB * 1024), "--format", "VDI"
    ) | Out-Null

    Invoke-VBox -Arguments @(
        "storagectl", $Name, "--name", "SATA", "--add", "sata",
        "--controller", "IntelAhci", "--portcount", "2"
    ) | Out-Null
    Invoke-VBox -Arguments @(
        "storageattach", $Name, "--storagectl", "SATA", "--port", "0",
        "--device", "0", "--type", "hdd", "--medium", $disk
    ) | Out-Null

    Invoke-VBox -Arguments @(
        "storagectl", $Name, "--name", "IDE", "--add", "ide",
        "--controller", "PIIX4", "--portcount", "2"
    ) | Out-Null
    Invoke-VBox -Arguments @(
        "storageattach", $Name, "--storagectl", "IDE", "--port", "1",
        "--device", "0", "--type", "dvddrive", "--medium", $Iso
    ) | Out-Null

    Invoke-VBox -Arguments @(
        "modifyvm", $Name,
        "--memory", [string]$RamMB,
        "--cpus", [string]$Cpus,
        "--vram", [string]$VramMB,
        "--graphicscontroller", "vmsvga",
        "--ioapic", "on",
        "--rtcuseutc", "on",
        "--audio", "none",
        "--boot1", "dvd", "--boot2", "disk", "--boot3", "none", "--boot4", "none",
        "--nic1", "hostonly", "--hostonlyadapter1", $HostOnlyName,
        "--nic2", "nat",
        "--cableconnected1", "on", "--cableconnected2", "on",
        "--vrde", "off"
    ) | Out-Null

    if ($WhatIfPreference) {
        Write-Host "Would create $Name ($RamMB MB, $Cpus vCPU, ${DiskGB} GB disk)" -ForegroundColor DarkGray
    } else {
        Write-Host "Created $Name ($RamMB MB, $Cpus vCPU, ${DiskGB} GB disk)" -ForegroundColor Green
    }
}

$script:VBox = Find-VBoxManage
$version = (& $script:VBox --version 2>&1 | Out-String).Trim()
Write-Host "VBoxManage: $version" -ForegroundColor Cyan

if (-not $SkipHostOnly) {
    $HostOnlyName = Get-HostOnlyAdapter -PreferredName $HostOnlyName -Ip $HostIp
    Write-Host "Host-only adapter: $HostOnlyName ($HostIp/24)" -ForegroundColor Cyan
} elseif (-not $HostOnlyName) {
    throw "-SkipHostOnly requires -HostOnlyName."
}

New-LabVM -Name $TargetName -OsType "Ubuntu_64" -Iso $UbuntuIso `
    -RamMB $TargetRamMB -Cpus $TargetCpus -DiskGB $TargetDiskGB -VramMB $TargetVramMB

New-LabVM -Name $KaliName -OsType "Debian_64" -Iso $KaliIso `
    -RamMB $KaliRamMB -Cpus $KaliCpus -DiskGB $KaliDiskGB -VramMB $KaliVramMB

if (-not $SkipSoc) {
    if (-not $SocOva) {
        Write-Warning "No -SocOva supplied. Import Security Onion manually or rerun with -SocOva."
    } elseif (-not $WhatIfPreference -and -not (Test-Path -LiteralPath $SocOva)) {
        throw "SO OVA not found: $SocOva"
    } elseif (Test-VMExists -Name $SocName) {
        Write-Warning "VM '$SocName' already exists; leaving it unchanged."
    } else {
        Invoke-VBox -Arguments @(
            "import", $SocOva, "--vsys", "0", "--vmname", $SocName,
            "--basefolder", $VmRoot, "--memory", [string]$SocRamMB,
            "--cpus", [string]$SocCpus
        ) | Out-Null

        Invoke-VBox -Arguments @(
            "modifyvm", $SocName,
            "--memory", [string]$SocRamMB,
            "--cpus", [string]$SocCpus,
            "--nic1", "hostonly", "--hostonlyadapter1", $HostOnlyName,
            "--nicpromisc1", "allow-all",
            "--nic2", "hostonly", "--hostonlyadapter2", $HostOnlyName,
            "--nicpromisc2", "allow-all",
            "--nic3", "nat",
            "--cableconnected1", "on", "--cableconnected2", "on", "--cableconnected3", "on"
        ) | Out-Null
        Write-Host "Imported and configured $SocName" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Lab shell is ready. Next steps:" -ForegroundColor Cyan
Write-Host "  1. Start $TargetName and install Ubuntu Server 22.04 LTS."
Write-Host "  2. Start $KaliName and install Kali Linux."
Write-Host "  3. Set static IPs: target 192.168.56.20, Kali 192.168.56.10, SO 192.168.56.30."
Write-Host "  4. Follow docs/lab-setup/README.md sections 3-9 for the target deployment."
Write-Host "  5. Disable each VM's NAT adapter after OS/package installation."
Write-Host ""
Write-Host "VM root: $VmRoot" -ForegroundColor Cyan
