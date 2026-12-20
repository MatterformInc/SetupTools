@echo off
:: File Explorer setup (current user): show file extensions and pin the Startup folder to
:: Quick Access. No admin needed. See file-explorer-setup.ps1.
setlocal

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0file-explorer-setup.ps1"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
