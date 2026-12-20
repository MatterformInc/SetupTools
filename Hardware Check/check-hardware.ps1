#Requires -Version 5.1
<#
.SYNOPSIS
  Read-only hardware health check for installation PCs: known CPU / GPU / RAM / SSD gotchas and
  signs of instability. Changes nothing.
  Output: a one-line summary, then NEEDS ATTENTION (FAIL / WARN, each with a "Fix:" line),
  LOOKS GOOD (OK) and FOR INFO (INFO). Also writes %ProgramData%\SetupTools\hardware-check.json.
  Exit code: 0 = no FAIL, 1 = at least one FAIL.
#>
$Script:Counts = @{ OK = 0; INFO = 0; WARN = 0; FAIL = 0 }
$Script:Items = New-Object System.Collections.ArrayList
function Report([string]$Level, [string]$Area, [string]$Message, [string]$Fix = '') {
    $Script:Counts[$Level]++
    [void]$Script:Items.Add([ordered]@{ level = $Level; area = $Area; message = $Message; fix = $Fix })
}
function Try-Check([string]$Area, [scriptblock]$Check) {
    try { & $Check } catch { Report INFO $Area "Could not check: $($_.Exception.Message)" }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$since = (Get-Date).AddDays(-30)
$bios = Get-CimInstance Win32_BIOS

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
    Report INFO 'CPU' "$cpu (microcode $microText)"

    # Intel 13th/14th gen desktop (Raptor Lake) instability / degradation: fixed by microcode 0x12F.
    if ($cpu -match '(?i)\bi([579])-(1[34])(\d{3})([A-Z]*)\b') {
        $tier = [int]$Matches[1]; $model = [int]$Matches[3]; $suffix = $Matches[4].ToUpper()
        $desktop = $suffix -in @('', 'K', 'KF', 'KS', 'F', 'T', 'HX')
        $raptorDie = $tier -ge 7 -or ($tier -eq 5 -and $model -ge 600)
        if ($desktop -and $raptorDie) {
            if ($null -eq $micro) {
                Report WARN 'CPU' 'Intel 13th/14th gen: microcode version unknown' 'Make sure the BIOS includes microcode 0x12F or newer.'
            } elseif ($micro -lt 0x12F) {
                Report FAIL 'CPU' "Intel 13th/14th gen on old microcode $microText (can permanently damage the CPU)" "Update the BIOS to one with microcode 0x12F+ and use the board's 'Intel Default Settings' profile."
            } else {
                Report OK 'CPU' "Intel 13th/14th gen degradation fix installed (microcode $microText)"
            }
        }
    }

    # AMD Ryzen 7000 X3D: early BIOSes allowed high SoC voltage that could burn the CPU (fixed mid-2023).
    if ($cpu -match '(?i)Ryzen.*\b7\d{3}X3D\b' -and $bios.ReleaseDate -lt [datetime]'2023-06-01') {
        Report WARN 'CPU' "Ryzen 7000 X3D on a BIOS from $($bios.ReleaseDate.ToString('yyyy-MM-dd'))" 'Update the BIOS to AGESA 1.0.0.7b or newer (SoC voltage fix).'
    }

    $biosText = "BIOS $($bios.SMBIOSBIOSVersion), $($bios.ReleaseDate.ToString('yyyy-MM-dd'))"
    if (((Get-Date) - $bios.ReleaseDate).TotalDays -gt 730) { Report INFO 'BIOS' "$biosText (over 2 years old; check the maker for stability updates)" }
    else { Report OK 'BIOS' $biosText }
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
            Report FAIL 'GPU' "$($dev.FriendlyName) running at PCIe x$cur instead of x$max" 'Reseat the card (support it if it sags), check any riser, use the top x16 slot, check the BIOS slot setting.'
        } else {
            Report OK 'GPU' "$($dev.FriendlyName) at full PCIe width (x$cur)"
        }
    }
    if (-not $found) { Report INFO 'GPU' 'Integrated graphics only (no PCIe graphics card)' }

    foreach ($vc in Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match '(?i)nvidia|radeon|\bamd\b|intel.*arc' }) {
        if ($vc.DriverDate) {
            $date = $vc.DriverDate.ToString('yyyy-MM-dd')
            $where = if ($vc.Name -match '(?i)nvidia') { 'Install the latest NVIDIA Studio driver' } elseif ($vc.Name -match '(?i)intel') { 'Install the latest Intel Arc driver (intel.com or the laptop maker)' } else { 'Install the latest AMD Adrenalin driver' }
            if (((Get-Date) - $vc.DriverDate).TotalDays -gt 365) { Report WARN 'GPU' "$($vc.Name) driver is over a year old ($date)" "$where, then test before deploying." }
            else { Report OK 'GPU' "$($vc.Name) driver is current ($date)" }
        }
        if ($vc.Name -match '(?i)RTX\s*(4090|5090|4080|5080)') {
            Report INFO 'GPU' 'Power connector (12VHPWR): make sure it clicks fully in and isn''t bent near the plug'
        }
    }

    $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($smi) {
        $q = & $smi.Source -q -d MEMORY 2>$null | Out-String
        if ($q -match '(?s)BAR1 Memory Usage\s+Total\s+:\s+(\d+)\s*MiB') {
            if ([int]$Matches[1] -gt 256) { Report OK 'GPU' 'Resizable BAR is on' }
            else { Report INFO 'GPU' 'Resizable BAR is off (turning on Above 4G Decoding + Re-Size BAR in the BIOS can help)' }
        }
    }

    $tdr = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name TdrDelay -ErrorAction SilentlyContinue).TdrDelay
    if ($tdr) { Report INFO 'GPU' "GPU timeout set to $tdr s" }
    else { Report INFO 'GPU' 'GPU timeout is the Windows default (2 s)' }
}

# ---------------------------------------------------------------------------
# RAM
# ---------------------------------------------------------------------------
Try-Check 'RAM' {
    $dimms = @(Get-CimInstance Win32_PhysicalMemory)
    if ($dimms.Count -eq 0) { Report INFO 'RAM' 'No memory module info available'; return }
    $totalGB = [math]::Round(($dimms | Measure-Object Capacity -Sum).Sum / 1GB)
    $configured = ($dimms | Measure-Object ConfiguredClockSpeed -Maximum).Maximum
    $rated = ($dimms | Measure-Object Speed -Maximum).Maximum
    $ddr5 = @($dimms | Where-Object { $_.SMBIOSMemoryType -eq 34 }).Count -gt 0
    $lpddr5 = @($dimms | Where-Object { $_.SMBIOSMemoryType -eq 35 }).Count -gt 0
    $type = if ($ddr5) { "$($dimms.Count) x DDR5" } elseif ($lpddr5) { 'LPDDR5 (soldered)' } elseif (@($dimms | Where-Object { $_.SMBIOSMemoryType -eq 26 }).Count) { "$($dimms.Count) x DDR4" } else { "$($dimms.Count) modules" }
    $speed = if ($configured -eq $rated) { "$configured MT/s" } else { "$configured MT/s (rated $rated)" }
    Report INFO 'RAM' "$totalGB GB, $type, $speed"

    if (-not $lpddr5) {
        $parts = @($dimms | ForEach-Object { "$($_.Manufacturer) $($_.PartNumber) $($_.Capacity)".Trim() } | Sort-Object -Unique)
        if ($parts.Count -gt 1) { Report WARN 'RAM' "Mixed memory modules ($($parts.Count) different kinds)" 'Use one matched kit; mixed sticks are much less stable at XMP/EXPO speeds.' }
        else { Report OK 'RAM' 'Memory modules match' }
    }
    if ($ddr5 -and $dimms.Count -ge 4 -and $configured -gt 5200) {
        Report WARN 'RAM' "4 DDR5 sticks at $configured MT/s (a common cause of crashes)" 'Lower the speed to about 4800-5200 in the BIOS, or use 2 larger sticks.'
    }
}

# ---------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------
Try-Check 'Disk' {
    foreach ($d in Get-PhysicalDisk) {
        $name = "$($d.FriendlyName.Trim()) ($([math]::Round($d.Size / 1GB)) GB)"
        if ($d.HealthStatus -ne 'Healthy') { Report FAIL 'Disk' "$name health is $($d.HealthStatus)" 'Back up the data and replace the drive.' }
        else { Report OK 'Disk' "$name healthy" }

        # Known firmware bugs that make health/wear drop fast
        if ($d.FriendlyName -match '(?i)990 PRO' -and $d.FirmwareVersion -match '^[0]B2Q') {
            Report FAIL 'Disk' "$name firmware $($d.FirmwareVersion) has the 990 Pro health-drop bug" 'Update the firmware with Samsung Magician (1B2QJXD7 or newer).'
        }
        if ($d.FriendlyName -match '(?i)980 PRO' -and $d.FirmwareVersion -match '^3B2QGXA7') {
            Report FAIL 'Disk' "$name firmware 3B2QGXA7 can fail early" 'Update the firmware with Samsung Magician (5B2QGXA7 or newer).'
        }

        if ($isAdmin) {
            $r = $d | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
            if ($r) {
                if ($null -ne $r.Wear) {
                    if ($r.Wear -ge 90) { Report FAIL 'Disk' "$name is $($r.Wear)% worn out" 'Replace it soon.' }
                    elseif ($r.Wear -ge 70) { Report WARN 'Disk' "$name is $($r.Wear)% worn" 'Plan a replacement.' }
                }
                if ($r.Temperature -and $r.Temperature -ge 70) { Report WARN 'Disk' "$name runs hot ($($r.Temperature) C)" 'Add airflow or a heatsink; hot SSDs slow down and wear faster.' }
                if ($r.ReadErrorsUncorrected -gt 0) { Report WARN 'Disk' "$name has $($r.ReadErrorsUncorrected) uncorrected read errors" 'Back up the data and watch this drive.' }
            }
        }
    }
    if (-not $isAdmin) { Report INFO 'Disk' 'SSD wear and temperature need Administrator (the GUI runs as admin)' }

    # Drives that are installed but not usable yet (new drives come blank and get no drive letter).
    foreach ($disk in Get-Disk -ErrorAction SilentlyContinue | Where-Object { -not $_.IsBoot -and -not $_.IsSystem }) {
        $name = "$($disk.FriendlyName.Trim()) ($([math]::Round($disk.Size / 1GB)) GB)"
        if ($disk.PartitionStyle -eq 'RAW') {
            Report WARN 'Disk' "$name is blank, so it has no drive letter" 'Right-click Start > Disk Management > Initialize Disk (GPT) > right-click Unallocated > New Simple Volume.'
            continue
        }
        $data = @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue | Where-Object { $_.Type -notin 'Reserved', 'System', 'Recovery', 'Unknown' })
        if ($data.Count -eq 0) {
            Report WARN 'Disk' "$name has no volume, so it has no drive letter" 'Right-click Start > Disk Management > right-click Unallocated > New Simple Volume.'
        } elseif (-not ($data | Where-Object { $_.DriveLetter })) {
            Report WARN 'Disk' "$name has a volume without a drive letter" 'Right-click Start > Disk Management > right-click the volume > Change Drive Letter and Paths > Add.'
        }
    }

    $trim = & fsutil behavior query DisableDeleteNotify 2>$null | Out-String
    if ($trim -match 'NTFS DisableDeleteNotify\s*=\s*1') { Report WARN 'Disk' 'TRIM is off (SSDs slow down over time)' 'Run as admin: fsutil behavior set DisableDeleteNotify 0' }
    elseif ($trim -match 'NTFS DisableDeleteNotify\s*=\s*0') { Report OK 'Disk' 'TRIM is on' }

    $sys = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
    $freePct = [math]::Round(100 * $sys.FreeSpace / $sys.Size)
    if ($freePct -lt 15) { Report WARN 'Disk' "System drive only $freePct% free ($([math]::Round($sys.FreeSpace / 1GB)) GB)" 'Free up space; keep at least 15% free for updates and caches.' }
    else { Report OK 'Disk' "System drive $freePct% free" }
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
    $n = { param($count, $word) if ($count -eq 1) { "1 $word" } else { "$count ${word}s" } }

    if ($fatal) { Report FAIL 'Events' "$(& $n $fatal 'fatal hardware error') in 30 days" 'Usually unstable CPU/RAM settings or a failing CPU: update the BIOS, turn off XMP/EXPO, use the default CPU power profile.' }
    if ($corrected -ge 10) { Report WARN 'Events' "$corrected corrected hardware errors in 30 days" 'Early sign of CPU/RAM/PCIe instability: check BIOS updates and memory settings.' }
    elseif ($corrected) { Report INFO 'Events' "$(& $n $corrected 'corrected hardware error') in 30 days" }
    if ($bsod) { Report WARN 'Events' "$(& $n $bsod 'crash') (blue screen) in 30 days" 'Check drivers and the BIOS; repeated crashes usually point to hardware or driver problems.' }
    if ($powerLoss) { Report WARN 'Events' "$(& $n $powerLoss 'unexpected shutdown') in 30 days" 'Power cut, hard reset or crash. If nobody pulled the power, check the power supply / UPS.' }
    if ($tdr) { Report WARN 'Events' "$(& $n $tdr 'GPU driver reset') in 30 days" 'Update the graphics driver, check the GPU power cable, remove any GPU overclock.' }
    if (-not ($fatal -or $corrected -or $bsod -or $powerLoss -or $tdr)) { Report OK 'Events' 'No crashes, hardware errors, power losses or GPU resets in 30 days' }
}

# ---------------------------------------------------------------------------
# Power plan
# ---------------------------------------------------------------------------
Try-Check 'Power' {
    $active = & powercfg /getactivescheme 2>$null | Out-String
    if ($active -match '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c|e9a42b02-d5df-448d-aa00-03f14749eb61') { Report OK 'Power' 'High performance power plan' }
    else { Report WARN 'Power' 'Power plan is not High performance' 'Run the "Power and performance" step.' }
}

# ---------------------------------------------------------------------------
# Output: summary, then grouped findings
# ---------------------------------------------------------------------------
$c = $Script:Counts
$plural = { param($count, $word) if ($count -eq 1) { "1 $word" } else { "$count ${word}s" } }
Write-Host ("Hardware check: {0}, {1} ({2} OK)" -f (& $plural $c.FAIL 'problem'), (& $plural $c.WARN 'warning'), $c.OK)

function Write-Group([string]$Title, [string[]]$Levels, [string]$Color) {
    # Keep check order (CPU, GPU, RAM, Disk, ...) within each level; earlier levels first (FAIL before WARN).
    $items = @(foreach ($level in $Levels) { $Script:Items | Where-Object { $_.level -eq $level } })
    if ($items.Count -eq 0) { return }
    Write-Host ''
    Write-Host $Title
    foreach ($i in $items) {
        Write-Host ('  {0,-4}  {1}: {2}' -f $i.level, $i.area, $i.message) -ForegroundColor $Color
        if ($i.fix) { Write-Host "        Fix: $($i.fix)" }
    }
}
Write-Group 'NEEDS ATTENTION' @('FAIL', 'WARN') 'Yellow'
Write-Group 'LOOKS GOOD' @('OK') 'Green'
Write-Group 'FOR INFO' @('INFO') 'Gray'

# Machine-readable copy for the Motive Agent (read-only on its side).
try {
    $jsonPath = Join-Path $env:ProgramData 'SetupTools\hardware-check.json'
    New-Item -ItemType Directory -Path (Split-Path $jsonPath) -Force | Out-Null
    [ordered]@{ schema = 1; checkedAt = (Get-Date).ToString('o'); counts = [ordered]@{ ok = $c.OK; info = $c.INFO; warn = $c.WARN; fail = $c.FAIL }; items = $Script:Items } |
        ConvertTo-Json -Depth 4 | Set-Content -Path $jsonPath -Encoding UTF8
} catch { }

if ($c.FAIL -gt 0) { exit 1 }
exit 0
