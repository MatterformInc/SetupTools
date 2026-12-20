@echo off
:: Undo disable-click-to-do.bat. Run as Administrator.
setlocal
set "KEY=SOFTWARE\Policies\Microsoft\Windows\WindowsAI"

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

reg delete "HKLM\%KEY%" /v DisableClickToDo /f >nul 2>&1
reg delete "HKCU\%KEY%" /v DisableClickToDo /f >nul 2>&1
gpupdate /force >nul 2>&1

echo Click to Do policy removed (back to Windows default).
if not defined SETUPTOOLS_GUI pause
exit /b 0
