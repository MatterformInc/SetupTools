@echo off
:: Enable Windows Auto-Login
:: WARNING: This stores your password in the registry in plain text.
:: Only use on a trusted, physically secure PC. Run as Administrator.
::
:: Works on both Windows Home and Pro. Home cannot join a domain (always Local).
:: If it doesn't work: use Local vs Domain correctly, run as Admin,
:: and on domain PCs enter the exact domain name (ask IT if unsure).

setlocal enabledelayedexpansion

:: Check for admin rights
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo This script must be run as Administrator.
    echo Right-click the file and choose "Run as administrator"
    pause
    exit /b 1
)

echo ============================================
echo    Windows Auto-Login Setup
echo ============================================
echo.
echo Your password is saved encrypted ^(LSA secret^),
echo not in plain text. Administrators on this PC
echo can still recover it,
echo so use only on a trusted machine.
echo.
echo Password is entered in the next step so special
echo characters ^(%% ^! ^& etc.^) are stored correctly.
echo.

set "WL_USERNAME="
set "WL_DOMAIN="

:: Default to the account signed in at the screen (not the admin account used to elevate).
set "CUR_USER="
set "CUR_DOMAIN="
for /f "tokens=1,2 delims=\" %%a in ('powershell -NoProfile -Command "(Get-CimInstance Win32_ComputerSystem).UserName" 2^>nul') do (
    set "CUR_DOMAIN=%%a"
    set "CUR_USER=%%b"
)
if not defined CUR_USER (
    set "CUR_USER=%USERNAME%"
    set "CUR_DOMAIN=%USERDOMAIN%"
)
echo Auto-login account: %CUR_DOMAIN%\%CUR_USER% ^(signed in now^)
set "TYPED_USER="
set /p "TYPED_USER=Press Enter to use it, or type a different username: "
if not defined TYPED_USER (
    set "WL_USERNAME=%CUR_USER%"
    set "WL_DOMAIN=%CUR_DOMAIN%"
    goto :have_account
)
set "WL_USERNAME=%TYPED_USER%"

echo.
:: Different account: work out Local vs Domain (Windows Home is never domain-joined)
set "ACCT_TYPE="
set "PART_OF_DOMAIN="
for /f %%a in ('powershell -NoProfile -Command "(Get-CimInstance Win32_ComputerSystem).PartOfDomain" 2^>nul') do set "PART_OF_DOMAIN=%%a"
if /i "%PART_OF_DOMAIN%"=="True" (
    echo This PC is joined to a domain. Is %WL_USERNAME% a DOMAIN account?
    echo   Local  = local account on this PC only
    echo   Domain = your work/school domain account
    echo.
    set /p "ACCT_TYPE=Type L for Local, D for Domain [D]: "
    if "!ACCT_TYPE!"=="" set "ACCT_TYPE=D"
) else (
    set "ACCT_TYPE=L"
)
if /i "%ACCT_TYPE%"=="D" (
    set /p "WL_DOMAIN=Enter domain name (e.g. CONTOSO or company.net): "
    if "!WL_DOMAIN!"=="" (
        echo Domain cannot be empty for domain accounts.
        pause
        exit /b 1
    )
) else (
    rem Local account: use computer name as domain (required by Winlogon)
    set "WL_DOMAIN=%COMPUTERNAME%"
)

:have_account
echo Using %WL_DOMAIN%\%WL_USERNAME%

echo.
echo If asked, enter your Windows password...
echo.
:: Checks the password, then saves it encrypted. Exit 0 = ok, 2 = password rejected, 3 = setup failed.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-auto-login.ps1"
set "RC=%errorlevel%"
if "%RC%"=="2" goto :done
if not "%RC%"=="0" goto :reg_fail

echo.
echo Auto-login has been ENABLED.
echo Restart your PC to test. You will log in automatically.
goto :done

:reg_fail
if "%RC%"=="0" set "RC=1"
echo.
echo Auto-login setup failed. Common causes:
echo   - Not run as Administrator (right-click ^> Run as administrator)
echo   - Domain name or username wrong for domain-joined PCs
echo   - Microsoft account: use your actual Windows password, not PIN
echo   - Group Policy may block auto-logon on some work PCs
echo   - Works on both Windows Home and Pro; edition is not the cause
echo   - Passwords with %% ^! ^& etc. are now handled correctly
goto :done

:done

echo.
pause
:: Report the real result (pause would otherwise make every run exit 0 = "success").
exit /b %RC%
