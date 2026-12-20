#Requires -Version 5.1
<#
.SYNOPSIS
  Power settings for always-on installation PCs: high performance under load, cool at idle, clean boots.
  Used by power-and-performance.bat. Exit code: 0 = applied, 1 = failed.

  - High performance plan (created from Windows' template if it's missing), verified active
  - Minimum processor state 5% / maximum 100% on AC: full boost under load, low idle heat (less wear)
  - Never sleep / hibernate / turn off display or disks on AC (disks: fewer spin-up cycles)
  - USB selective suspend off (no USB dropouts), PCIe link power saving off (GPU stability)
  - Fast Startup and hibernation off: every boot fully reinitializes drivers and the GPU
  -Undo: back to the Balanced plan (Windows default) with Fast Startup and hibernation on.
#>
param([switch]$Undo)
$HighPerf = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$Balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$failures = 0

function Invoke-PowerCfg([string]$Name) {
    $out = & powercfg @args 2>&1
    if ($LASTEXITCODE -ne 0 -and "$out" -match '(?i)does not exist') {
        Write-Host "  SKIP    $Name (this PC doesn't have that setting)"
        return $null
    }
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  FAILED  $Name ($out)"
        $script:failures++
        return $null
    }
    Write-Host "  OK      $Name"
    $out
}

function Get-ActiveScheme {
    $line = & powercfg /getactivescheme 2>&1
    if ("$line" -match '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})') { $Matches[1] } else { $null }
}

if ($Undo) {
    Write-Host 'Restoring Windows default power settings...'
    [void](Invoke-PowerCfg 'Activate Balanced plan' /setactive $Balanced)
    [void](Invoke-PowerCfg 'Hibernation on' /hibernate on)
    try {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -Value 1 -Type DWord -ErrorAction Stop
        Write-Host '  OK      Fast Startup on'
    } catch { Write-Host "  FAILED  Fast Startup on ($($_.Exception.Message))"; $failures++ }
    if ((Get-ActiveScheme) -ne $Balanced) { Write-Host '  FAILED  Balanced plan is not active'; $failures++ }
    if ($failures -gt 0) { exit 1 }
    Write-Host 'Done. Balanced plan active; Fast Startup and hibernation on. (The High performance plan is left in the list.)'
    exit 0
}

Write-Host 'Applying power and performance settings...'
Write-Host ''

# --- High performance plan: use it if listed; otherwise create it from the built-in template ---
$plans = & powercfg /list 2>&1 | Out-String
if ($plans -match $HighPerf) {
    $target = $HighPerf
} else {
    Write-Host '  High performance plan not listed; creating it from the Windows template...'
    $dup = & powercfg -duplicatescheme $HighPerf 2>&1 | Out-String
    $target = if ($dup -match '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})') { $Matches[1] } else { $null }
}
if ($target) {
    [void](Invoke-PowerCfg 'Activate High performance plan' /setactive $target)
} else {
    Write-Host '  FAILED  High performance plan not available on this PC; staying on the current plan.'
    $failures++
}

# --- Processor: full speed when needed, cool at idle ---
[void](Invoke-PowerCfg 'Minimum processor state 5% (AC)'   /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 5)
[void](Invoke-PowerCfg 'Maximum processor state 100% (AC)' /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100)

# --- Never sleep / hibernate / display or disk off on AC ---
[void](Invoke-PowerCfg 'Display never turns off (AC)' /change monitor-timeout-ac 0)
[void](Invoke-PowerCfg 'Never sleep (AC)'             /change standby-timeout-ac 0)
[void](Invoke-PowerCfg 'Never hibernate (AC)'         /change hibernate-timeout-ac 0)
[void](Invoke-PowerCfg 'Disks never spin down (AC)'   /change disk-timeout-ac 0)

# --- USB selective suspend off ---
[void](Invoke-PowerCfg 'USB selective suspend off (AC)' /setacvalueindex SCHEME_CURRENT 2a737f69-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0)
[void](Invoke-PowerCfg 'USB selective suspend off (DC)' /setdcvalueindex SCHEME_CURRENT 2a737f69-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0)

# --- PCIe Link State Power Management off ---
[void](Invoke-PowerCfg 'PCIe link power saving off (AC)' /setacvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0)
[void](Invoke-PowerCfg 'PCIe link power saving off (DC)' /setdcvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0)

[void](Invoke-PowerCfg 'Apply plan changes' /setactive SCHEME_CURRENT)

# --- Fast Startup and hibernation off: clean boots ---
try {
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -Value 0 -Type DWord -ErrorAction Stop
    Write-Host '  OK      Fast Startup off'
} catch {
    Write-Host "  FAILED  Fast Startup off ($($_.Exception.Message))"
    $failures++
}
[void](Invoke-PowerCfg 'Hibernation off' /hibernate off)

# --- Verify ---
$active = Get-ActiveScheme
if ($target -and $active -ne $target) {
    Write-Host "  FAILED  Active plan is $active, expected $target"
    $failures++
}

Write-Host ''
if ($failures -gt 0) {
    Write-Host "$failures setting(s) failed."
    exit 1
}
Write-Host 'Done. High performance plan active (5% minimum / 100% maximum CPU), no sleep, no USB/PCIe power saving, clean boots.'
exit 0
