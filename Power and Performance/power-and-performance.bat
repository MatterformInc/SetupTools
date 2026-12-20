@echo off
:: Power settings for always-on installation PCs (see power-and-performance.ps1 for the full list):
:: High performance plan (verified), 5% min / 100% max CPU on AC, never sleep, no USB/PCIe power
:: saving, Fast Startup and hibernation off. Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0power-and-performance.ps1"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
