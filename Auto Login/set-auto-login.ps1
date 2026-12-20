#Requires -Version 5.1
<#
.SYNOPSIS
  Used by enable-auto-login.bat: asks for the password, checks it, then turns on auto-login with
  Sysinternals Autologon, which saves the password encrypted (LSA secret) instead of in plain text.
  Any plain-text DefaultPassword left in the registry by older versions is removed.
  Reads the account from env WL_USERNAME / WL_DOMAIN.
  Exit codes: 0 = enabled, 2 = password rejected, 3 = registry/verify failed, 4 = Autologon not available.
  Nothing is saved for 2 or 4.
#>
$u = $env:WL_USERNAME
$d = $env:WL_DOMAIN
. (Join-Path $PSScriptRoot 'lsa-secret.ps1')

Add-Type -Namespace SetupTools -Name Logon -MemberDefinition @'
[DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern bool LogonUser(string user, string domain, string password, int logonType, int provider, out IntPtr token);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@

# Quote one argument so CreateProcess/argv parsing gives it back unchanged (spaces, quotes, backslashes).
function ConvertTo-ProcessArg([string]$s) {
    if ($s -and $s -notmatch '[\s"]') { return $s }
    $out = '"'; $bs = 0
    foreach ($ch in $s.ToCharArray()) {
        if ($ch -eq '\') { $bs++; continue }
        if ($ch -eq '"') { $out += ('\' * ($bs * 2 + 1)) + '"' }
        else { $out += ('\' * $bs) + $ch }
        $bs = 0
    }
    return $out + ('\' * ($bs * 2)) + '"'
}

# Find Autologon: next to this script, in the SetupTools tools folder, or download it from Microsoft.
function Get-AutologonExe {
    $arch = $env:PROCESSOR_ARCHITEW6432; if (-not $arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    if ($arch -eq 'ARM64') { $name = 'Autologon64a.exe'; $url = 'https://live.sysinternals.com/ARM64/Autologon64a.exe' }
    else                   { $name = 'Autologon64.exe';  $url = 'https://live.sysinternals.com/Autologon64.exe' }

    $toolsDir = Join-Path $env:ProgramData 'SetupTools\Tools'
    foreach ($p in @((Join-Path $PSScriptRoot $name), (Join-Path $toolsDir $name))) {
        if ((Test-Path $p) -and (Test-MicrosoftSigned $p)) { return $p }
    }

    Write-Host "Downloading Sysinternals Autologon from Microsoft..."
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
        $dest = Join-Path $toolsDir $name
        $tmp = "$dest.download"
        (New-Object Net.WebClient).DownloadFile($url, $tmp)
        if (-not (Test-MicrosoftSigned $tmp)) {
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
            Write-Host 'Downloaded Autologon is not signed by Microsoft; deleted it.' -ForegroundColor Red
            return $null
        }
        Move-Item $tmp $dest -Force
        return $dest
    } catch {
        Write-Host "Could not download Autologon: $($_.Exception.Message)" -ForegroundColor Red
        return $null
    }
}

function Test-MicrosoftSigned([string]$path) {
    $sig = Get-AuthenticodeSignature -FilePath $path
    return ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -match 'O=Microsoft Corporation')
}

# Check the password before saving it: a typo here is the most common reason auto-login "doesn't work".
$plain = $null
for ($attempt = 1; $attempt -le 3; $attempt++) {
    $secure = Read-Host 'Password' -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }

    $token = [IntPtr]::Zero
    if ([SetupTools.Logon]::LogonUser($u, $d, $plain, 2, 0, [ref]$token)) {   # 2 = interactive logon
        [void][SetupTools.Logon]::CloseHandle($token)
        Write-Host 'Password OK.' -ForegroundColor Green
        break
    }
    $err = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    if ($err -eq 1327 -and -not $plain) {
        # Blank password: Windows refuses it for this check but allows it for console/auto logon.
        Write-Host 'Blank password: accepted for auto-login.' -ForegroundColor Yellow
        break
    }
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

$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
try {
    if ($plain) {
        $exe = Get-AutologonExe
        if (-not $exe) {
            Write-Host 'Auto-login NOT enabled (the password is never saved in plain text).' -ForegroundColor Red
            Write-Host "Offline PC: copy Autologon64.exe from https://download.sysinternals.com/files/AutoLogon.zip into '$PSScriptRoot' and run again."
            exit 4
        }
        Write-Host 'Saving the password encrypted with Sysinternals Autologon...'
        $psi = New-Object Diagnostics.ProcessStartInfo $exe
        $psi.Arguments = (@($u, $d, $plain) | ForEach-Object { ConvertTo-ProcessArg $_ }) -join ' '
        $psi.Arguments += ' /accepteula'
        $psi.UseShellExecute = $false
        $proc = [Diagnostics.Process]::Start($psi)
        $psi.Arguments = $null
        if (-not $proc.WaitForExit(120000)) { Write-Host 'Autologon is still open (close its window if it shows one).' -ForegroundColor Yellow }
    } else {
        # Blank password: nothing to protect. Auto-login works without any stored password.
        Set-ItemProperty -Path $k -Name AutoAdminLogon -Value '1' -Type String -ErrorAction Stop
        Set-ItemProperty -Path $k -Name DefaultUserName -Value $u -Type String -ErrorAction Stop
        Set-ItemProperty -Path $k -Name DefaultDomainName -Value $d -Type String -ErrorAction Stop
        Clear-LsaSecret 'DefaultPassword' | Out-Null
    }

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
    if ($v.AutoAdminLogon -ne '1' -or $v.DefaultUserName -ne $u) {
        throw 'Auto-login values are not set (Group Policy may be overriding them).'
    }
    if ($null -ne $v.DefaultPassword) { throw 'A plain-text DefaultPassword is still in the registry.' }
    if ($plain) {
        $saved = Get-LsaSecret 'DefaultPassword'
        if ($saved -ne $plain) { throw 'The encrypted password was not saved (Autologon did not finish).' }
        Write-Host 'Password saved encrypted (LSA secret). No plain-text copy in the registry.' -ForegroundColor Green
    }
} catch {
    Write-Host "Auto-login setup failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 3
} finally {
    $plain = $null; $saved = $null
}
exit 0
