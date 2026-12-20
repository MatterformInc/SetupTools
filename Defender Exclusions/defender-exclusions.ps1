#Requires -Version 5.1
<#
.SYNOPSIS
  Adds Windows Defender exclusions for Unreal Engine and TouchDesigner (fewer scans and file locks).
  Used by defender-exclusions-unreal-touchdesigner.bat. Explains the real reason when Defender refuses.
  Exit code: 0 = added (or Defender not in charge, nothing to do), 1 = failed.
  -Undo: removes the same exclusions.
#>
param([switch]$Undo)
$processes = 'UE4Editor.exe', 'UE5Editor.exe', 'UnrealEditor.exe', 'UnrealEditor-Cmd.exe', 'UnrealHeaderTool.exe',
             'ShaderCompileWorker.exe', 'TouchDesigner.exe', 'TouchDesigner099.exe'
$paths = 'C:\Program Files\Epic Games', 'C:\Program Files\Unreal Engine', 'C:\Program Files\Derivative'
$extensions = '.uasset', '.umap'

if ($Undo) { Write-Host 'Removing Defender exclusions for Unreal and TouchDesigner...' }
else { Write-Host 'Adding Defender exclusions for Unreal and TouchDesigner...' }

# Is Defender the antivirus in charge? With another antivirus installed (McAfee, Norton, ...) Defender
# runs passive or off and refuses changes; the exclusions then belong in that antivirus instead.
$status = Get-MpComputerStatus -ErrorAction SilentlyContinue
if (-not $status) {
    Write-Host 'WARN: Windows Defender is not running on this PC (another antivirus is probably installed).'
    Write-Host '      Add the Unreal / TouchDesigner exclusions in that antivirus instead.'
    exit 0
}
if ($status.AMRunningMode -and $status.AMRunningMode -ne 'Normal') {
    Write-Host "WARN: Defender is in '$($status.AMRunningMode)' mode, so another antivirus is in charge."
    Write-Host '      Add the Unreal / TouchDesigner exclusions in that antivirus instead (or uninstall it to use Defender).'
    exit 0
}

$failed = 0
$firstError = $null
function Add-Exclusion([string]$Kind, [string]$Value) {
    try {
        $params = @{ $Kind = $Value; ErrorAction = 'Stop' }
        if ($Undo) { Remove-MpPreference @params } else { Add-MpPreference @params }
    } catch {
        $script:failed++
        if (-not $script:firstError) { $script:firstError = $_.Exception.Message }
    }
}
foreach ($p in $processes)  { Add-Exclusion 'ExclusionProcess'   $p }
foreach ($p in $paths)      { Add-Exclusion 'ExclusionPath'      $p }
foreach ($e in $extensions) { Add-Exclusion 'ExclusionExtension' $e }

$total = $processes.Count + $paths.Count + $extensions.Count
if ($failed -eq 0 -and $Undo) {
    Write-Host "Done. $total exclusions removed."
    exit 0
}
if ($failed -eq 0) {
    Write-Host "Done. $total exclusions added. Add your own project/cache paths under Options in the GUI."
    exit 0
}

Write-Host "FAILED: $failed of $total exclusions could not be added: $firstError"
$managed = (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -ErrorAction SilentlyContinue)
if ($status.IsTamperProtected -or $managed) {
    Write-Host '  Defender settings on this PC look managed (Tamper Protection or an organisation policy).'
    Write-Host '  If the PC is managed by IT / Intune, exclusions must be added there.'
}
Write-Host '  Otherwise add them by hand: Windows Security > Virus & threat protection > Manage settings > Exclusions.'
exit 1
