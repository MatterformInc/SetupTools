@echo off
:: Undo enable-dark-mode.bat: Windows and apps back to light mode (the Windows default).
setlocal
set "PERS=HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
reg add "%PERS%" /v AppsUseLightTheme /t REG_DWORD /d 1 /f >nul
reg add "%PERS%" /v SystemUsesLightTheme /t REG_DWORD /d 1 /f >nul
echo Light mode set.
if not defined SETUPTOOLS_GUI pause
exit /b 0
