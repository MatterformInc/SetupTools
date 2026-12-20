@echo off
:: Undo show-safety.bat: Windows defaults for Store updates, restart notices, active hours, maintenance and scans.
:: Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0show-safety.ps1" -Undo
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
