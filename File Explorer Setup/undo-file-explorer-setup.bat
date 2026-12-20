@echo off
:: Undo file-explorer-setup.bat: hide file extensions again and unpin Startup from Quick Access.
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0file-explorer-setup.ps1" -Undo
set "RC=%errorlevel%"
if not defined SETUPTOOLS_GUI (taskkill /f /im explorer.exe >nul 2>&1 & start explorer.exe)
if not defined SETUPTOOLS_GUI pause
exit /b %RC%
