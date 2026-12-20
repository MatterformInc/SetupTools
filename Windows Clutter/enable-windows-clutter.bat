@echo off
:: Undo disable-windows-clutter.bat: restore Widgets, search, Copilot and tips defaults.
:: Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows-clutter.ps1" -Undo
set "RC=%errorlevel%"

:: Restart Explorer so the taskbar updates now (the GUI does this once at the end).
if not defined SETUPTOOLS_GUI (taskkill /f /im explorer.exe >nul 2>&1 & start explorer.exe)

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
