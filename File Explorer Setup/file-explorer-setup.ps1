#Requires -Version 5.1
<#
.SYNOPSIS
  File Explorer setup for the current user:
    - Show file extensions (e.g. "render.bat", not "render")
    - Pin the Startup folder to Quick Access (Home) so startup items are one click away
  Used by file-explorer-setup.bat. No admin needed. Exit code: 0 = done, 1 = something failed.
  -Undo: hide extensions again (Windows default) and unpin Startup from Quick Access.
#>
param([switch]$Undo)

if ($Undo) {
    $failures = 0
    try {
        Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name HideFileExt -Value 1 -Type DWord -ErrorAction Stop
        Write-Host '  OK      File extensions hidden (Windows default)'
    } catch { Write-Host "  FAILED  Hide file extensions ($($_.Exception.Message))"; $failures++ }
    try {
        $startup = [Environment]::GetFolderPath('Startup')
        $shell = New-Object -ComObject Shell.Application
        $item = @($shell.Namespace('shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}').Items() | Where-Object { $_.Path -eq $startup }) | Select-Object -First 1
        if ($item) { $item.InvokeVerb('unpinfromhome'); Write-Host '  OK      Startup folder unpinned from Quick Access' }
        else { Write-Host '  OK      Startup folder was not pinned' }
    } catch { Write-Host "  FAILED  Unpin Startup folder ($($_.Exception.Message))"; $failures++ }
    if ($failures -gt 0) { exit 1 }
    exit 0
}
$failures = 0

# --- Show file extensions ---
try {
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name HideFileExt -Value 0 -Type DWord -ErrorAction Stop
    Write-Host '  OK      File extensions shown'
} catch {
    Write-Host "  FAILED  Show file extensions ($($_.Exception.Message))"
    $failures++
}

# --- Pin the Startup folder to Quick Access ---
# "pintohome" toggles, so only call it when the folder isn't pinned yet.
try {
    $startup = [Environment]::GetFolderPath('Startup')
    $shell = New-Object -ComObject Shell.Application
    $quickAccess = 'shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}'
    $isPinned = { [bool](@($shell.Namespace($quickAccess).Items() | Where-Object { $_.Path -eq $startup }).Count) }

    if (& $isPinned) {
        Write-Host '  OK      Startup folder already pinned to Quick Access'
    } else {
        $shell.Namespace($startup).Self.InvokeVerb('pintohome')
        Start-Sleep -Milliseconds 500
        if (& $isPinned) { Write-Host '  OK      Startup folder pinned to Quick Access' }
        else { throw 'pin did not take effect' }
    }
} catch {
    Write-Host "  FAILED  Pin Startup folder to Quick Access ($($_.Exception.Message)). Pin it by hand: open shell:startup, right-click > Pin to Quick access."
    $failures++
}

if ($failures -gt 0) { exit 1 }
Write-Host 'Done. Open a new File Explorer window to see the changes.'
exit 0
