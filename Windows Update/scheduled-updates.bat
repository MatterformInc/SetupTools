@echo off
:: Scheduled update window: updates install and the PC restarts ONLY at the given time, every day or on
:: one weekday. Alternative to disable-auto-updates.bat (manual-only). Undo: enable-auto-updates.bat.
:: Usage: scheduled-updates.bat [HH:MM] ["Every day" | Sunday ... Saturday]   (default 04:00, Every day)
:: Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

if "%~1"=="" (set "T=04:00") else (set "T=%~1")
if "%~2"=="" (set "D=Every day") else (set "D=%~2")
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scheduled-updates.ps1" -Time "%T%" -Day "%D%"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
