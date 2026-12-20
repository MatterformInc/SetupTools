@echo off
:: Add Windows Defender exclusions for Unreal Engine and TouchDesigner (fewer scans, less instability).
:: If another antivirus is in charge or Defender refuses, explains why. See defender-exclusions.ps1.
:: Run as Administrator.
setlocal

net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0defender-exclusions.ps1"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
