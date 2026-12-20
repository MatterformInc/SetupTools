#Requires -Version 5.1
<#
.SYNOPSIS
  Scheduled update window: Windows Update downloads in the background but installs and restarts ONLY at
  the maintenance time, every day or on one weekday. Alternative to disable-auto-updates.bat (manual-only).
  Used by scheduled-updates.bat. Official Windows Update policies (Pro / Enterprise / Education).

    - Install + restart at the window (Configure Automatic Updates = 4, scheduled day/time,
      restart at the scheduled time)
    - No driver updates through Windows Update; Windows version pinned (no feature upgrades)
  Pair with "Show safety" so active hours end at the same time and nothing else runs during shows.
  Exit code: 0 = applied, 1 = failed.
#>
param(
    [string]$Time = '04:00',          # 24-hour HH:MM; installs start at this hour
    [string]$Day = 'Every day'        # 'Every day' or a weekday name (Sunday ... Saturday)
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
    Write-Host "FAILED  Invalid time '$Time'. Use 24-hour HH:MM, e.g. 04:00."; exit 1
}
$days = @('Every day', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday')
$dayIndex = [array]::IndexOf($days, ($days | Where-Object { $_ -eq $Day.Trim() } | Select-Object -First 1))
if ($dayIndex -lt 0) { Write-Host "FAILED  Invalid day '$Day'. Use: $($days -join ', ')."; exit 1 }
$when = if ($dayIndex -eq 0) { "every day at $($at.ToString('HH:00'))" } else { "every $($days[$dayIndex]) at $($at.ToString('HH:00'))" }

$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$au = "$wu\AU"
Write-Host "Scheduled update window: installs and restarts only $when..."

Invoke-Step "Install + restart only $when" {
    Set-Value $au 'NoAutoUpdate' 0
    Set-Value $au 'AUOptions' 4                          # download automatically, install at the scheduled time
    Set-Value $au 'ScheduledInstallDay' $dayIndex        # 0 = every day, 1 = Sunday ... 7 = Saturday
    Set-Value $au 'ScheduledInstallTime' $at.Hour        # whole hours only (Windows limitation)
    Set-Value $au 'ScheduledInstallEveryWeek' 1
    Set-Value $au 'AlwaysAutoRebootAtScheduledTime' 1    # restart at the window, not whenever Windows likes
    Set-Value $au 'AlwaysAutoRebootAtScheduledTimeMinutes' 15
    # Manual-only mode blocks restarts while signed in; a window needs the restart to actually happen.
    Remove-Value $au 'NoAutoRebootWithLoggedOnUsers'
}
Invoke-Step 'No driver updates through Windows Update' { Set-Value $wu 'ExcludeWUDriversInQualityUpdate' 1 }

$cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
if ($cv.DisplayVersion) {
    $product = if ([int]$cv.CurrentBuildNumber -ge 22000) { 'Windows 11' } else { 'Windows 10' }
    Invoke-Step "Stay on $product $($cv.DisplayVersion) (no feature upgrades)" {
        Set-Value $wu 'TargetReleaseVersion' 1
        Set-Value $wu 'ProductVersion' $product 'String'
        Set-Value $wu 'TargetReleaseVersionInfo' $cv.DisplayVersion 'String'
    }
} else {
    Write-Host '  INFO    Could not read the Windows version; feature version not pinned.'
}

& gpupdate /target:computer /force 2>&1 | Out-Null
Write-Host ''
if ($failures -gt 0) { Write-Host "$failures item(s) failed."; exit 1 }
Write-Host "Done. Updates install and the PC restarts only $when (a 15-minute restart notice is hidden by Do Not Disturb)."
exit 0
