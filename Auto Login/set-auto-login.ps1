#Requires -Version 5.1
<#
.SYNOPSIS
  Used by enable-auto-login.bat: turns on auto-login for WL_DOMAIN\WL_USERNAME.
  If the account has no password, it is not asked for. Otherwise the password is checked, then saved
  encrypted as an LSA secret (the same way Sysinternals Autologon does), never in plain text.
  Any plain-text DefaultPassword left in the registry by older versions is removed.
  Exit codes: 0 = enabled, 2 = password rejected (nothing saved), 3 = setup/verify failed.
#>
$u = $env:WL_USERNAME
$d = $env:WL_DOMAIN
. (Join-Path $PSScriptRoot 'lsa-secret.ps1')

Add-Type -Namespace SetupTools -Name Logon -MemberDefinition @'
[DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern bool LogonUser(string user, string domain, string password, int logonType, int provider, out IntPtr token);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@

# Returns 0 if the password is right, otherwise the Windows error (1326 = wrong, 1327 = blank password restriction).
function Test-Password([string]$pw) {
    $token = [IntPtr]::Zero
    if ([SetupTools.Logon]::LogonUser($u, $d, $pw, 2, 0, [ref]$token)) {   # 2 = interactive logon
        [void][SetupTools.Logon]::CloseHandle($token); return 0
    }
    return [Runtime.InteropServices.Marshal]::GetLastWin32Error()
}

# Try no password first: 1327 means the account's password is blank (Windows only allows that at the console).
$plain = $null
$blankCheck = Test-Password ''
if ($blankCheck -eq 0 -or $blankCheck -eq 1327) {
    Write-Host "$d\$u has no password: no password needed." -ForegroundColor Green
    $plain = ''
} else {
    # Check the password before saving it: a typo here is the most common reason auto-login "doesn't work".
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $secure = Read-Host 'Password' -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        try { $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }

        $err = Test-Password $plain
        if ($err -eq 0) { Write-Host 'Password OK.' -ForegroundColor Green; break }
        if ($err -ne 1326) {
            # Not "wrong user name or password" (e.g. logon type restricted by policy): can't verify, so don't block.
            Write-Host "Could not verify the password (Windows error $err). Saving it anyway." -ForegroundColor Yellow
            break
        }
        Write-Host "Wrong user name or password for $d\$u." -ForegroundColor Red
        if ($attempt -lt 3) { Write-Host 'Try again. (Microsoft account: use the account password, not the PIN.)' }
        $plain = $null
    }
    if ($null -eq $plain) {
        Write-Host 'Auto-login NOT enabled: password was not accepted.' -ForegroundColor Red
        exit 2
    }
}

$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
try {
    # Encrypted password (LSA secret). A blank password needs none, so remove any old one.
    if ($plain) { Set-LsaSecret 'DefaultPassword' $plain } else { [void](Clear-LsaSecret 'DefaultPassword') }

    Set-ItemProperty -Path $k -Name AutoAdminLogon -Value '1' -Type String -ErrorAction Stop
    Set-ItemProperty -Path $k -Name DefaultUserName -Value $u -Type String -ErrorAction Stop
    Set-ItemProperty -Path $k -Name DefaultDomainName -Value $d -Type String -ErrorAction Stop
    # Never leave a plain-text copy (older SetupTools versions wrote one here).
    Remove-ItemProperty -Path $k -Name DefaultPassword -ErrorAction SilentlyContinue
    # AutoLogonCount would stop auto-login after N logons; remove it.
    Remove-ItemProperty -Path $k -Name AutoLogonCount -ErrorAction SilentlyContinue

    # Windows 11 "Only allow Windows Hello sign-in" blocks password auto-login; turn it off.
    $pl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device'
    if (-not (Test-Path $pl)) { New-Item -Path $pl -Force | Out-Null }
    Set-ItemProperty -Path $pl -Name DevicePasswordLessBuildVersion -Value 0 -Type DWord -ErrorAction Stop

    # Read back to confirm
    $v = Get-ItemProperty -Path $k
    if ($v.AutoAdminLogon -ne '1' -or $v.DefaultUserName -ne $u -or $v.DefaultDomainName -ne $d) {
        throw 'Auto-login values did not stick (Group Policy may be overriding them).'
    }
    if ($null -ne $v.DefaultPassword) { throw 'A plain-text DefaultPassword is still in the registry.' }
    if ($plain) {
        if ((Get-LsaSecret 'DefaultPassword') -ne $plain) { throw 'The encrypted password did not save.' }
        Write-Host 'Password saved encrypted (LSA secret). No plain-text copy in the registry.' -ForegroundColor Green
    }
} catch {
    Write-Host "Auto-login setup failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 3
} finally {
    $plain = $null
}
exit 0
