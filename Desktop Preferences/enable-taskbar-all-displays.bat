@echo off
:: Undo disable-taskbar-all-displays.bat: show the taskbar on all displays again.
setlocal
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v MMTaskbarEnabled /t REG_DWORD /d 1 /f >nul
echo Taskbar shown on all displays.
if not defined SETUPTOOLS_GUI (
    taskkill /f /im explorer.exe >nul 2>&1
    start explorer.exe
)
if not defined SETUPTOOLS_GUI pause
exit /b 0
