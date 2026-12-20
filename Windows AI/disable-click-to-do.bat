@echo off
:: Turn off Click to Do (the Windows key + click / screen-content AI actions on Copilot+ PCs).
:: Official policy DisableClickToDo (Windows AI), set for the whole PC and the current user.
:: Pro / Enterprise / Education. Harmless on PCs without Click to Do. Undo: enable-click-to-do.bat.
:: Run as Administrator.
setlocal
set "KEY=SOFTWARE\Policies\Microsoft\Windows\WindowsAI"

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

echo Turning off Click to Do...
reg add "HKLM\%KEY%" /v DisableClickToDo /t REG_DWORD /d 1 /f >nul || goto :fail
reg add "HKCU\%KEY%" /v DisableClickToDo /t REG_DWORD /d 1 /f >nul || goto :fail
gpupdate /force >nul 2>&1

echo Done. Click to Do is off (takes effect after sign-out or restart).
if not defined SETUPTOOLS_GUI pause
exit /b 0

:fail
echo Failed to write the Click to Do policy.
if not defined SETUPTOOLS_GUI pause
exit /b 1
