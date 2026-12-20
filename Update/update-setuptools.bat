@echo off
:: Update SetupTools from the public GitHub repo (no GitHub account or GitHub Desktop needed).
:: Keeps your config.json. See update-setuptools.ps1. No admin needed (unless the folder is protected).
setlocal

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update-setuptools.ps1"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
