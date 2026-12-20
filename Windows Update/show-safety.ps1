#Requires -Version 5.1
<#
.SYNOPSIS
  Show safety for public-facing installs (LED walls etc.): stop background work that can interrupt or
  stutter playback, and move what must run to one maintenance time (the daily restart time).
  Used by show-safety.bat (and undo-show-safety.bat with -Undo).

    - Microsoft Store app auto-updates off (apps aren't closed/updated mid-show)       [policy]
    - No update restart notifications                                                   [policy]
    - Active hours set to the Windows maximum (18 h) ending at the maintenance time     [policy]
    - Windows automatic maintenance runs at the maintenance time and never wakes the PC [policy]
    - Wake timers off (nothing wakes the PC by itself)
    - Defender scheduled scans at the maintenance time, low CPU, only when idle, no catch-up scans
  Exit code: 0 = applied, 1 = something failed.
#>
param(
    [string]$Time = '04:00',   # maintenance time, 24-hour HH:MM (the GUI passes the daily restart time)
    [switch]$Undo
)

$failures = 0
function Invoke-Step([string]$Name, [scriptblock]$Action) {
    try { & $Action; Write-Host "  OK      $Name" }
    catch { Write-Host "  FAILED  $Name ($($_.Exception.Message))"; $script:failures++ }
}
function Set-Value([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type -ErrorAction Stop
}
function Remove-Value([string]$Path, [string]$Name) {
    if (Test-Path $Path) { Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue }
}

try { $at = [DateTime]::ParseExact($Time.Trim(), 'H:mm', $null) } catch {
    Write-Host "FAILED  Invalid maintenance time '$Time'. Use 24-hour HH:MM, e.g. 04:00."
    exit 1
}
$hhmm = $at.ToString('HH:mm')
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'

if ($Undo) {
    Write-Host 'Restoring Windows defaults for background maintenance...'
    Invoke-Step 'Store app auto-updates back on'     { Remove-Value 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'AutoDownload' }
    Invoke-Step 'Update restart notifications back' { Remove-Value $wu 'SetAutoRestartNotificationDisable' }
    Invoke-Step 'Active hours policy removed'        { foreach ($n in 'SetActiveHours', 'ActiveHoursStart', 'ActiveHoursEnd') { Remove-Value $wu $n } }
    Invoke-Step 'Automatic maintenance at 02:00, wake allowed' {
        Set-Value 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Schedule\Maintenance' 'Activation Boundary' '2000-01-01T02:00:00' 'String'
        Remove-Value 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Task Scheduler\Maintenance' 'WakeUp'
    }
    Invoke-Step 'Wake timers back on (AC)' { & powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1 | Out-Null; & powercfg /setactive SCHEME_CURRENT | Out-Null }
    if (Get-MpComputerStatus -ErrorAction SilentlyContinue) {
        Invoke-Step 'Defender scan settings back to defaults' { Set-MpPreference -ScanAvgCPULoadFactor 50 -ScanScheduleTime ([TimeSpan]'02:00:00') -ScanScheduleQuickScanTime ([TimeSpan]'02:00:00') -ErrorAction Stop }
    }
} else {
    Write-Host "Show safety: moving background work to $hhmm and blocking interruptions..."

    Invoke-Step 'Microsoft Store app auto-updates off' {
        Set-Value 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'AutoDownload' 2
    }
    Invoke-Step 'Update restart notifications off' {
        Set-Value $wu 'SetAutoRestartNotificationDisable' 1
    }
    # Windows allows at most 18 active hours; make them end at the maintenance time.
    $end = $at.Hour
    $start = ($end + 6) % 24
    Invoke-Step ("Active hours {0:00}:00-{1:00}:00 (Windows maximum, 18 h)" -f $start, $end) {
        Set-Value $wu 'SetActiveHours' 1
        Set-Value $wu 'ActiveHoursStart' $start
        Set-Value $wu 'ActiveHoursEnd' $end
    }
    Invoke-Step "Automatic maintenance at $hhmm, never wakes the PC" {
        Set-Value 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Schedule\Maintenance' 'Activation Boundary' ('2000-01-01T{0}:00' -f $hhmm) 'String'
        Set-Value 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Task Scheduler\Maintenance' 'WakeUp' 0
    }
    Invoke-Step 'Wake timers off (AC)' {
        $out = & powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 0 2>&1
        if ($LASTEXITCODE -ne 0) { throw "$out" }
        & powercfg /setactive SCHEME_CURRENT | Out-Null
    }

    $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if ($mp -and (-not $mp.AMRunningMode -or $mp.AMRunningMode -eq 'Normal')) {
        Invoke-Step "Defender scans at $hhmm, low CPU, only when idle, no catch-up scans" {
            Set-MpPreference -ScanScheduleTime ([TimeSpan]$hhmm) -ScanScheduleQuickScanTime ([TimeSpan]$hhmm) `
                -ScanAvgCPULoadFactor 20 -ScanOnlyIfIdleEnabled $true `
                -DisableCatchupFullScan $true -DisableCatchupQuickScan $true -ErrorAction Stop
        }
    } else {
        Write-Host '  INFO    Defender is not the active antivirus; set scan times in the installed antivirus instead.'
    }
}

& gpupdate /target:computer /force 2>&1 | Out-Null
Write-Host ''
if ($failures -gt 0) { Write-Host "$failures item(s) failed."; exit 1 }
Write-Host $(if ($Undo) { 'Done. Defaults restored.' } else { "Done. Background work now happens at $hhmm; nothing updates, restarts or wakes the PC by itself." })
exit 0
