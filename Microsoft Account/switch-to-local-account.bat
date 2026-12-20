@echo off
:: Make the signed-in user an offline (local) account instead of a Microsoft account.
:: Checks the account; if it's a Microsoft account, opens Settings > Accounts > Your info and explains
:: the "Sign in with a local account instead" steps. No admin needed. Changes nothing by itself.
setlocal

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0switch-to-local-account.ps1"
set "RC=%errorlevel%"

if not defined SETUPTOOLS_GUI pause
exit /b %RC%
