#Requires -Version 5.1
<#
.SYNOPSIS
  Removes Windows clutter for every user (or restores it with -Undo). Used by disable-windows-clutter.bat.
    - Widgets: the bottom-left taskbar weather/news icon and its hover popup (policy "Allow widgets" off)
    - Search: no AI "search highlights", no web/Bing or cloud results; taskbar search box kept
    - Copilot: turned off (policy)
    - Hints: no lock-screen "fun facts, tips and tricks", tips and suggestions, suggested content in
             Settings, or "Learn about this picture" desktop icon
  Exit code: 0 = all applied, 1 = something failed (see output). Needs Administrator.
#>
param([switch]$Undo)

. (Join-Path $PSScriptRoot '..\Common\user-hives.ps1')

$failures = 0
function Set-Value([string]$Path, [string]$Name, $Value) {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord -ErrorAction Stop
}
function Remove-Value([string]$Path, [string]$Name) {
    if (Test-Path $Path) { Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue }
}

# Machine-wide policies: description, key under HKLM, value name, value when blocking. Undo removes them.
# (Leading commas keep each row as its own array.)
$machine = @(
    ,@('Widgets (taskbar news/weather popup)', 'SOFTWARE\Policies\Microsoft\Dsh',                          'AllowNewsAndInterests',     0)
    ,@('Search highlights (AI/trending)',      'SOFTWARE\Policies\Microsoft\Windows\Windows Search',       'EnableDynamicContentInWSB', 0)
    ,@('Cloud results in search',              'SOFTWARE\Policies\Microsoft\Windows\Windows Search',       'AllowCloudSearch',          0)
    ,@('Web results in search',                'SOFTWARE\Policies\Microsoft\Windows\Windows Search',       'ConnectedSearchUseWeb',     0)
    ,@('Web search',                           'SOFTWARE\Policies\Microsoft\Windows\Windows Search',       'DisableWebSearch',          1)
    ,@('Web suggestions in Start search',      'SOFTWARE\Policies\Microsoft\Windows\Explorer',             'DisableSearchBoxSuggestions', 1)
    ,@('Copilot',                              'SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot',       'TurnOffWindowsCopilot',     1)
)

# Per-user values: key under the user's hive, value name, value when blocking, value on undo ($null = remove).
$cdm = 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$perUser = @(
    ,@('Software\Policies\Microsoft\Windows\Explorer',                 'DisableSearchBoxSuggestions',      1, $null)
    ,@('Software\Policies\Microsoft\Windows\WindowsCopilot',           'TurnOffWindowsCopilot',            1, $null)
    ,@('Software\Microsoft\Windows\CurrentVersion\Search',             'SearchboxTaskbarMode',             2, $null)
    ,@('Software\Microsoft\Windows\CurrentVersion\SearchSettings',     'IsDynamicSearchBoxEnabled',        0, $null)
    ,@($cdm,                                                           'RotatingLockScreenOverlayEnabled', 0, 1)
    ,@($cdm,                                                           'SubscribedContent-338387Enabled',  0, 1)
    ,@($cdm,                                                           'SubscribedContent-338389Enabled',  0, 1)
    ,@($cdm,                                                           'SubscribedContent-338393Enabled',  0, 1)
    ,@($cdm,                                                           'SubscribedContent-353694Enabled',  0, 1)
    ,@($cdm,                                                           'SubscribedContent-353696Enabled',  0, 1)
    ,@($cdm,                                                           'SystemPaneSuggestionsEnabled',     0, 1)
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel', '{2cc5ca98-6485-489a-920e-b3e88a6ccce3}', 1, $null)
)

$verb = if ($Undo) { 'Restoring' } else { 'Removing' }
Write-Host "$verb Windows clutter (widgets, search AI/web, Copilot, tips)..."
Write-Host ''
Write-Host 'Machine'
$widgetsPolicyLocked = $false
foreach ($m in $machine) {
    try {
        $path = "HKLM:\$($m[1])"
        if ($Undo) { Remove-Value $path $m[2] } else { Set-Value $path $m[2] $m[3] }
        Write-Host "  OK      $($m[0])"
    } catch {
        if ($m[2] -eq 'AllowNewsAndInterests' -and -not $Undo) {
            # Some PCs lock this key (PC maker or device management). Fall back to hiding the button per user below.
            $widgetsPolicyLocked = $true
            Write-Host "  INFO    $($m[0]): policy key is locked on this PC; hiding the Widgets button per user instead"
        } else {
            Write-Host "  FAILED  $($m[0]) ($($_.Exception.Message))"
            $failures++
        }
    }
}

Write-Host ''
Write-Host 'Users'
$results = Invoke-ForEachUserHive {
    param($Root, $Name)
    foreach ($v in $perUser) {
        $path = "Registry::$Root\$($v[0])"
        if ($Undo) {
            if ($null -eq $v[3]) { Remove-Value $path $v[1] } else { Set-Value $path $v[1] $v[3] }
        } else {
            Set-Value $path $v[1] $v[2]
        }
    }
}
foreach ($r in $results) {
    if ($r.Ok) { Write-Host "  OK      User: $($r.Name)" }
    else { Write-Host "  FAILED  User: $($r.Name) ($($r.Error))"; $failures++ }
}

# Widgets fallback when the policy key is locked: the taskbar button setting is usually locked too on
# those PCs, so remove the Windows Web Experience Pack (the app behind Widgets) for all users instead.
# It can be reinstalled from the Microsoft Store (the undo script opens its page).
$webExperience = 'MicrosoftWindows.Client.WebExperience'
if ($widgetsPolicyLocked) {
    try {
        foreach ($p in @(Get-AppxPackage -AllUsers -Name $webExperience -ErrorAction Stop)) {
            Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop
        }
        Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $webExperience } |
            ForEach-Object { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction SilentlyContinue | Out-Null }
        if (@(Get-AppxPackage -AllUsers -Name $webExperience -ErrorAction SilentlyContinue).Count -eq 0) {
            Write-Host '  OK      Widgets removed (Windows Web Experience Pack uninstalled for all users)'
        } else { throw 'still installed' }
    } catch {
        Write-Host "  WARN    Could not remove Widgets ($($_.Exception.Message)). Turn it off by hand: Settings > Personalization > Taskbar > Widgets."
    }
}
if ($Undo) {
    # Clean up the per-user button value older versions set, and offer Widgets back if it was removed.
    $adv = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    [void](Invoke-ForEachUserHive { param($Root, $Name) Remove-Value "Registry::$Root\$adv" 'TaskbarDa' })
    if (@(Get-AppxPackage -AllUsers -Name $webExperience -ErrorAction SilentlyContinue).Count -eq 0) {
        Write-Host '  INFO    Widgets app is not installed. Opening its Microsoft Store page so you can reinstall it.'
        Start-Process 'ms-windows-store://pdp/?ProductId=9MSSGKG348SP'
    }
}

& gpupdate /force 2>&1 | Out-Null

Write-Host ''
if ($failures -gt 0) {
    Write-Host "$failures item(s) failed."
    exit 1
}
Write-Host $(if ($Undo) { 'Done. Windows defaults restored (sign out or restart to see everything).' } else { 'Done. Clutter removed for all users (taskbar updates now; sign out or restart for the rest).' })
exit 0
