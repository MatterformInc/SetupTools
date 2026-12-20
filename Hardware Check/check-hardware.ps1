#Requires -Version 5.1
<#
.SYNOPSIS
  Read-only hardware health check for installation PCs: known CPU / GPU / RAM / SSD gotchas and
  signs of instability. Changes nothing.
  Output lines start with OK / INFO / WARN / FAIL. Exit code: 0 = no FAIL, 1 = at least one FAIL.
#>
$Script:Counts = @{ OK = 0; INFO = 0; WARN = 0; FAIL = 0 }
$Script:Items = New-Object System.Collections.ArrayList
function Report([string]$Level, [string]$Area, [string]$Message) {
    $Script:Counts[$Level]++
    [void]$Script:Items.Add([ordered]@{ level = $Level; area = $Area; message = $Message })
    $color = @{ OK = 'Green'; INFO = 'Gray'; WARN = 'Yellow'; FAIL = 'Red' }[$Level]
    Write-Host ('{0,-5} {1,-8} {2}' -f $Level, $Area, $Message) -ForegroundColor $color
}
function Try-Check([string]$Area, [scriptblock]$Check) {
    try { & $Check } catch { Report INFO $Area "Could not check: $($_.Exception.Message)" }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$since = (Get-Date).AddDays(-30)
$bios = Get-CimInstance Win32_BIOS

Write-Host 'Hardware health check (read-only)'
Write-Host ''

# ---------------------------------------------------------------------------
# CPU
# ---------------------------------------------------------------------------
Try-Check 'CPU' {
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
    $raw = (Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0').'Update Revision'
    $micro = $null
    if ($raw -and $raw.Length -ge 8 -and [BitConverter]::ToUInt32($raw, 4) -ne 0) { $micro = [BitConverter]::ToUInt32($raw, 4) }
    elseif ($raw -and $raw.Length -ge 4) { $micro = [BitConverter]::ToUInt32($raw, 0) }
    $microText = if ($null -ne $micro) { '0x{0:X}' -f $micro } else { 'unknown' }
    Report INFO 'CPU' "$cpu, microcode $microText"

    # Intel 13th/14th gen desktop (Raptor Lake) instability / degradation: fixed by microcode 0x12F.
    if ($cpu -match '(?i)\bi([579])-(1[34])(\d{3})([A-Z]*)\b') {
        $tier = [int]$Matches[1]; $model = [int]$Matches[3]; $suffix = $Matches[4].ToUpper()
        $desktop = $suffix -in @('', 'K', 'KF', 'KS', 'F', 'T', 'HX')
        $raptorDie = $tier -ge 7 -or ($tier -eq 5 -and $model -ge 600)
        if ($desktop -and $raptorDie) {
            if ($null -eq $micro) {
                Report WARN 'CPU' 'Intel 13th/14th gen: could not read microcode. Make sure the BIOS includes microcode 0x12F or newer.'
            } elseif ($micro -lt 0x12F) {
                Report FAIL 'CPU' "Intel 13th/14th gen on microcode $microText. Update the BIOS to one with microcode 0x12F+ (prevents permanent CPU degradation), and use the board's 'Intel Default Settings' profile."
            } else {
                Report OK 'CPU' "Intel 13th/14th gen degradation fix present (microcode $microText). Keep the board's 'Intel Default Settings' power profile."
            }
        }
    }

    # AMD Ryzen 7000 X3D: early BIOSes allowed high SoC voltage that could burn the CPU (fixed mid-2023).
    if ($cpu -match '(?i)Ryzen.*\b7\d{3}X3D\b' -and $bios.ReleaseDate -lt [datetime]'2023-06-01') {
        Report WARN 'CPU' "Ryzen 7000 X3D with a BIOS from $($bios.ReleaseDate.ToString('yyyy-MM-dd')). Update to AGESA 1.0.0.7b or newer (SoC voltage fix)."
    }

    $age = ((Get-Date) - $bios.ReleaseDate).TotalDays
    $biosText = "$($bios.SMBIOSBIOSVersion) from $($bios.ReleaseDate.ToString('yyyy-MM-dd'))"
    if ($age -gt 730) { Report INFO 'BIOS' "BIOS $biosText (over 2 years old; check the board maker for stability updates)." }
    else { Report OK 'BIOS' "BIOS $biosText." }
}

# ---------------------------------------------------------------------------
# GPU
# ---------------------------------------------------------------------------
Try-Check 'GPU' {
    $keys = 'DEVPKEY_PciDevice_CurrentLinkWidth', 'DEVPKEY_PciDevice_MaxLinkWidth'
    $found = $false
    foreach ($dev in Get-PnpDevice -Class Display -PresentOnly -ErrorAction SilentlyContinue) {
        $props = @{}
        Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName $keys -ErrorAction SilentlyContinue | ForEach-Object { $props[$_.KeyName] = $_.Data }
        $cur = $props['DEVPKEY_PciDevice_CurrentLinkWidth']; $max = $props['DEVPKEY_PciDevice_MaxLinkWidth']
        if (-not $cur -or -not $max) { continue }   # integrated / USB / virtual adapters
        $found = $true
        if ([int]$cur -lt [int]$max) {
            Report FAIL 'GPU' "$($dev.FriendlyName) running at PCIe x$cur of x$max. Reseat the card (support sagging cards), check any riser, use the top CPU x16 slot, check the BIOS slot setting."
        } else {
            Report OK 'GPU' "$($dev.FriendlyName) at full PCIe width (x$cur)."
        }
    }
    if (-not $found) { Report INFO 'GPU' 'No PCIe GPU found.' }

    foreach ($vc in Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match '(?i)nvidia|radeon|\bamd\b|intel.*arc' }) {
        if ($vc.DriverDate) {
            $days = [int]((Get-Date) - $vc.DriverDate).TotalDays
            $msg = "$($vc.Name) driver $($vc.DriverVersion) from $($vc.DriverDate.ToString('yyyy-MM-dd'))"
            $where = if ($vc.Name -match '(?i)nvidia') { 'the NVIDIA Studio driver' } elseif ($vc.Name -match '(?i)intel') { 'the latest Intel Arc / graphics driver from intel.com (or the laptop maker)' } else { 'the latest AMD Adrenalin driver' }
            if ($days -gt 365) { Report WARN 'GPU' "$msg is over a year old. Update to $where and test before deploying." }
            else { Report OK 'GPU' "$msg." }
        }
        if ($vc.Name -match '(?i)RTX\s*(4090|5090|4080|5080)') {
            Report INFO 'GPU' "$($vc.Name) uses the 12V-2x6 / 12VHPWR power connector: make sure it clicks fully in and isn't bent sharply near the plug (melting risk)."
        }
    }

    $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($smi) {
        $q = & $smi.Source -q -d MEMORY 2>$null | Out-String
        if ($q -match '(?s)BAR1 Memory Usage\s+Total\s+:\s+(\d+)\s*MiB') {
            if ([int]$Matches[1] -gt 256) { Report OK 'GPU' "Resizable BAR on ($($Matches[1]) MiB BAR1)." }
            else { Report INFO 'GPU' 'Resizable BAR off. Enabling Above 4G Decoding + Re-Size BAR in the BIOS can help some workloads.' }
        }
    }

    $tdr = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name TdrDelay -ErrorAction SilentlyContinue).TdrDelay
    if ($tdr) { Report INFO 'GPU' "GPU timeout (TdrDelay) set to $tdr s." }
    else { Report INFO 'GPU' 'GPU timeout (TdrDelay) is the Windows default 2 s. Very heavy GPU jobs can trip "display driver stopped responding".' }
}

# ---------------------------------------------------------------------------
# RAM
# ---------------------------------------------------------------------------
Try-Check 'RAM' {
    $dimms = @(Get-CimInstance Win32_PhysicalMemory)
    if ($dimms.Count -eq 0) { Report INFO 'RAM' 'No memory module info available.'; return }
    $totalGB = [math]::Round(($dimms | Measure-Object Capacity -Sum).Sum / 1GB)
    $configured = ($dimms | Measure-Object ConfiguredClockSpeed -Maximum).Maximum
    $rated = ($dimms | Measure-Object Speed -Maximum).Maximum
    $ddr5 = @($dimms | Where-Object { $_.SMBIOSMemoryType -eq 34 }).Count -gt 0
    $type = if ($ddr5) { 'DDR5' } elseif (@($dimms | Where-Object { $_.SMBIOSMemoryType -eq 35 }).Count) { 'LPDDR5 (soldered)' } elseif (@($dimms | Where-Object { $_.SMBIOSMemoryType -eq 26 }).Count) { 'DDR4' } else { 'RAM' }
    Report INFO 'RAM' "$($dimms.Count) x $type, $totalGB GB total, running at $configured MT/s (modules report $rated MT/s)."

    $parts = @($dimms | ForEach-Object { "$($_.Manufacturer) $($_.PartNumber) $($_.Capacity)".Trim() } | Sort-Object -Unique)
    if ($parts.Count -gt 1) { Report WARN 'RAM' "Mixed memory modules ($($parts.Count) different kinds). Matched kits are much more stable at XMP/EXPO speeds." }
    else { Report OK 'RAM' 'All memory modules match.' }

    if ($ddr5 -and $dimms.Count -ge 4 -and $configured -gt 5200) {
        Report WARN 'RAM' "4 DDR5 sticks at $configured MT/s: a common cause of crashes. For an always-on PC, lower the speed (around 4800-5200) or use 2 larger sticks."
    }
}

# ---------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------
Try-Check 'Disk' {
    foreach ($d in Get-PhysicalDisk) {
        $name = "$($d.FriendlyName) ($([math]::Round($d.Size / 1GB)) GB, firmware $($d.FirmwareVersion))"
        if ($d.HealthStatus -ne 'Healthy') { Report FAIL 'Disk' "$name health is $($d.HealthStatus). Back up and replace." }
        else { Report OK 'Disk' "$name healthy." }

        # Known firmware bugs that make health/wear drop fast
        if ($d.FriendlyName -match '(?i)990 PRO' -and $d.FirmwareVersion -match '^[0]B2Q') {
            Report FAIL 'Disk' "$($d.FriendlyName) firmware $($d.FirmwareVersion) has the 990 Pro health-drop bug. Update with Samsung Magician (1B2QJXD7 or newer)."
        }
        if ($d.FriendlyName -match '(?i)980 PRO' -and $d.FirmwareVersion -match '^3B2QGXA7') {
            Report FAIL 'Disk' "$($d.FriendlyName) firmware 3B2QGXA7 can fail early. Update with Samsung Magician (5B2QGXA7 or newer)."
        }

        if ($isAdmin) {
            $r = $d | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
            if ($r) {
                if ($null -ne $r.Wear) {
                    if ($r.Wear -ge 90) { Report FAIL 'Disk' "$($d.FriendlyName) is $($r.Wear)% worn out. Replace it soon." }
                    elseif ($r.Wear -ge 70) { Report WARN 'Disk' "$($d.FriendlyName) is $($r.Wear)% worn." }
                }
                if ($r.Temperature -and $r.Temperature -ge 70) { Report WARN 'Disk' "$($d.FriendlyName) is at $($r.Temperature) C. Add airflow or a heatsink (hot SSDs throttle and wear faster)." }
                if ($r.ReadErrorsUncorrected -gt 0) { Report WARN 'Disk' "$($d.FriendlyName) has $($r.ReadErrorsUncorrected) uncorrected read errors." }
            }
        }
    }
    if (-not $isAdmin) { Report INFO 'Disk' 'Run as Administrator to also check SSD wear and temperature.' }

    # Drives that are installed but not usable yet (new drives come blank and get no drive letter).
    foreach ($disk in Get-Disk -ErrorAction SilentlyContinue | Where-Object { -not $_.IsBoot -and -not $_.IsSystem }) {
        $name = "$($disk.FriendlyName.Trim()) ($([math]::Round($disk.Size / 1GB)) GB)"
        $howTo = 'Right-click Start > Disk Management'
        if ($disk.PartitionStyle -eq 'RAW') {
            Report WARN 'Disk' "$name is blank (never set up), so it has no drive letter. $howTo > Initialize Disk (GPT) > right-click the Unallocated space > New Simple Volume."
            continue
        }
        $data = @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue | Where-Object { $_.Type -notin 'Reserved', 'System', 'Recovery', 'Unknown' })
        if ($data.Count -eq 0) {
            Report WARN 'Disk' "$name has no volume yet, so it has no drive letter. $howTo > right-click the Unallocated space > New Simple Volume."
        } elseif (-not ($data | Where-Object { $_.DriveLetter })) {
            Report WARN 'Disk' "$name has a volume without a drive letter. $howTo > right-click the volume > Change Drive Letter and Paths > Add."
        }
    }

    $trim = & fsutil behavior query DisableDeleteNotify 2>$null | Out-String
    if ($trim -match 'NTFS DisableDeleteNotify\s*=\s*1') { Report WARN 'Disk' 'TRIM is off. Turn it on: fsutil behavior set DisableDeleteNotify 0' }
    elseif ($trim -match 'NTFS DisableDeleteNotify\s*=\s*0') { Report OK 'Disk' 'TRIM is on.' }

    $sys = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
    $freePct = [math]::Round(100 * $sys.FreeSpace / $sys.Size)
    if ($freePct -lt 15) { Report WARN 'Disk' "System drive only $freePct% free ($([math]::Round($sys.FreeSpace / 1GB)) GB). Keep at least 15% free for updates, caches and SSD health." }
    else { Report OK 'Disk' "System drive $freePct% free." }
}

# ---------------------------------------------------------------------------
# Stability history (last 30 days)
# ---------------------------------------------------------------------------
Try-Check 'Events' {
    function Get-EventCount([hashtable]$Filter) {
        $Filter['LogName'] = 'System'; $Filter['StartTime'] = $since
        # A provider that isn't installed (e.g. nvlddmkm on a PC without NVIDIA) makes Get-WinEvent throw; count 0.
        try { @(Get-WinEvent -FilterHashtable $Filter -ErrorAction Stop).Count } catch { 0 }
    }
    $fatal = Get-EventCount @{ ProviderName = 'Microsoft-Windows-WHEA-Logger'; Id = 18 }
    $corrected = Get-EventCount @{ ProviderName = 'Microsoft-Windows-WHEA-Logger'; Id = 17, 19, 47 }
    $bsod = Get-EventCount @{ ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001 }
    $powerLoss = Get-EventCount @{ ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41 }
    $tdr = (Get-EventCount @{ ProviderName = 'Display'; Id = 4101 }) + (Get-EventCount @{ ProviderName = 'nvlddmkm'; Id = 13, 153 })

    if ($fatal) { Report FAIL 'Events' "$fatal fatal hardware error(s) (WHEA) in 30 days. Usually unstable CPU/RAM settings or a degrading CPU: check BIOS updates, XMP/EXPO, CPU power profile." }
    if ($corrected -ge 10) { Report WARN 'Events' "$corrected corrected hardware errors (WHEA) in 30 days. Early sign of CPU/RAM/PCIe instability." }
    elseif ($corrected) { Report INFO 'Events' "$corrected corrected hardware error(s) (WHEA) in 30 days." }
    if ($bsod) { Report WARN 'Events' "$bsod crash(es) (blue screen) in 30 days." }
    if ($powerLoss) { Report WARN 'Events' "$powerLoss unexpected shutdown(s) in 30 days (power cut, hard reset or crash)." }
    if ($tdr) { Report WARN 'Events' "$tdr GPU driver reset(s) in 30 days (driver timeout / GPU instability)." }
    if (-not ($fatal -or $corrected -or $bsod -or $powerLoss -or $tdr)) { Report OK 'Events' 'No hardware errors, crashes, power losses or GPU resets in 30 days.' }
}

# ---------------------------------------------------------------------------
# Power plan
# ---------------------------------------------------------------------------
Try-Check 'Power' {
    $active = & powercfg /getactivescheme 2>$null | Out-String
    if ($active -match '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c|e9a42b02-d5df-448d-aa00-03f14749eb61') { Report OK 'Power' 'High performance power plan active.' }
    else { Report WARN 'Power' "Power plan is not High performance ($($active.Trim())). Run the Power and performance step." }
}

Write-Host ''
$c = $Script:Counts
# Machine-readable copy for the Motive Agent (read-only on its side).
try {
    $jsonPath = Join-Path $env:ProgramData 'SetupTools\hardware-check.json'
    New-Item -ItemType Directory -Path (Split-Path $jsonPath) -Force | Out-Null
    [ordered]@{ schema = 1; checkedAt = (Get-Date).ToString('o'); counts = [ordered]@{ ok = $c.OK; info = $c.INFO; warn = $c.WARN; fail = $c.FAIL }; items = $Script:Items } |
        ConvertTo-Json -Depth 4 | Set-Content -Path $jsonPath -Encoding UTF8
} catch { }
Write-Host "Hardware check: $($c.OK) OK, $($c.WARN) warning(s), $($c.FAIL) problem(s)."
if ($c.FAIL -gt 0) { exit 1 }
exit 0
