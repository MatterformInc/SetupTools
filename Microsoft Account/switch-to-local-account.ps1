#Requires -Version 5.1
<#
.SYNOPSIS
  Make sure the signed-in Windows user is an offline (local) account, not a Microsoft account.
  Used by switch-to-local-account.bat. Changes nothing by itself.

  Windows has no supported command to convert a Microsoft account to a local one, so if the user is
  a Microsoft account this opens Settings > Accounts > Your info, where Windows offers
  "Sign in with a local account instead", and prints what to do.
  Output: OK when already local; a WARN line when the switch still has to be done (GUI shows yellow).
#>
$name = $env:USERNAME
$user = Get-LocalUser -Name $name -ErrorAction SilentlyContinue

if (-not $user) {
    # Domain / Entra ID (work) accounts aren't local users; leave those to IT.
    Write-Host "Account '$env:USERDOMAIN\$name' is not a local Windows user (domain or work account). Nothing to do here."
    exit 0
}

if ("$($user.PrincipalSource)" -ne 'MicrosoftAccount') {
    Write-Host "OK: '$name' is already an offline (local) account."
    exit 0
}

Write-Host "WARN: '$name' signs in with a Microsoft account. Switch it to an offline (local) account:"
Write-Host '  1. In the Settings window that just opened (Accounts > Your info), click'
Write-Host '     "Sign in with a local account instead".'
Write-Host '  2. Confirm with your current PIN or password.'
Write-Host '  3. Keep the same user name, set a password, then click "Sign out and finish".'
Write-Host '  Files, apps and settings stay as they are; only the sign-in changes.'
Write-Host '  If Auto Login is used on this PC, run it again afterwards with the new password.'
Start-Process 'ms-settings:yourinfo'
exit 0
