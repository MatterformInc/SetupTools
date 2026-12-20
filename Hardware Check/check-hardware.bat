@echo off
:: Read-only hardware health check: CPU microcode (Intel 13th/14th gen), GPU PCIe width / driver /
:: Resizable BAR, RAM speed and kits, SSD health / wear / known firmware bugs / TRIM / free space,
:: hardware errors, crashes, power losses and GPU resets in the last 30 days, power plan.
:: Changes nothing. Run as Administrator to include SSD wear and temperature.
setlocal

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check-hardware.ps1"
set "RC=%errorlevel%"

echo.
if not defined SETUPTOOLS_GUI pause
exit /b %RC%
