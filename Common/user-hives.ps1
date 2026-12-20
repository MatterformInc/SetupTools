#Requires -Version 5.1
<#
.SYNOPSIS
  Shared helper: run a block of registry changes against every user's registry (HKCU) at once.
  Dot-source it, then call:  Invoke-ForEachUserHive { param($Root, $Name) ... }
  $Root is the hive root to write under (e.g. "HKEY_USERS\S-1-5-21-..."), $Name is the user's folder name.
  Covers every existing user profile (people, not service accounts under C:\Windows) (signed-in users directly, others by loading their NTUSER.DAT)
  and the Default profile that new users are copied from. Needs Administrator.
  Returns one result per profile: @{ Name; Ok; Error }.
#>
function Invoke-ForEachUserHive([scriptblock]$Action) {
    $targets = New-Object System.Collections.ArrayList
    foreach ($p in Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { -not $_.Special -and $_.LocalPath -and $_.LocalPath -notlike "$env:windir\*" }) {
        [void]$targets.Add(@{ Name = (Split-Path $p.LocalPath -Leaf); Sid = $p.SID; Hive = (Join-Path $p.LocalPath 'NTUSER.DAT') })
    }
    [void]$targets.Add(@{ Name = 'Default profile (new users)'; Sid = 'Default'; Hive = (Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT') })

    foreach ($t in $targets) {
        $result = @{ Name = $t.Name; Ok = $true; Error = $null }
        try {
            if ($t.Sid -ne 'Default' -and (Test-Path "Registry::HKEY_USERS\$($t.Sid)")) {
                & $Action "HKEY_USERS\$($t.Sid)" $t.Name          # signed in: hive already loaded
            } else {
                if (-not (Test-Path $t.Hive)) { throw 'no NTUSER.DAT' }
                $mount = "SetupTools_$($t.Sid)"
                & reg.exe load "HKU\$mount" $t.Hive 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'could not load the profile (in use?)' }
                try { & $Action "HKEY_USERS\$mount" $t.Name }
                finally { [gc]::Collect(); [gc]::WaitForPendingFinalizers(); & reg.exe unload "HKU\$mount" 2>&1 | Out-Null }
            }
        } catch {
            $result.Ok = $false
            $result.Error = $_.Exception.Message
        }
        [pscustomobject]$result
    }
}
