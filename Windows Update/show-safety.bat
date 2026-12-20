@echo off
:: Show safety for public installs: Store auto-updates off, no update restart notices, active hours max,
:: Windows maintenance + Defender scans moved to one maintenance time, no wake timers.
:: Usage: show-safety.bat [HH:MM]   (maintenance time, default 04:00). Undo: undo-show-safety.bat.
:: Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

if "%~1"=="" (set "T=04:00") else (set "T=%~1")
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0show-safety.ps1" -Time "%T%"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
