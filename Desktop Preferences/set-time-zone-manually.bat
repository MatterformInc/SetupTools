@echo off
:: Undo set-time-zone-automatically.bat: turns off "Set time zone automatically".
:: Location services and clock sync are left on (other apps may use them).
:: Run as Administrator.
setlocal
net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)
sc stop tzautoupdate >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Services\tzautoupdate" /v Start /t REG_DWORD /d 4 /f >nul
if errorlevel 1 (
    echo FAILED: could not turn off automatic time zone.
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)
echo Automatic time zone is off. Set it in Settings ^> Time ^& language. Location services are unchanged.
if not defined SETUPTOOLS_GUI pause
exit /b 0
