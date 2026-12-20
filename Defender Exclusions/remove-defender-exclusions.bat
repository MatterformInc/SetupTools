@echo off
:: Undo defender-exclusions-unreal-touchdesigner.bat: removes the Unreal / TouchDesigner exclusions.
:: Extra paths added from the GUI Options are removed by the GUI's Undo.
:: Run as Administrator.
setlocal
net session >nul 2>&1
if errorlevel 1 (
    echo This script needs Administrator rights. Right-click and choose "Run as administrator".
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0defender-exclusions.ps1" -Undo
set "RC=%errorlevel%"
if not defined SETUPTOOLS_GUI pause
exit /b %RC%
