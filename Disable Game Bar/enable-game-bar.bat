@echo off
:: Undo disable-game-bar.bat: Game Bar, Game Mode and background recording back to Windows defaults.
:: Run as Administrator to also remove the all-users policy.
setlocal
reg delete "HKCU\Software\Microsoft\GameBar" /v AllowAutoGameMode /f >nul 2>&1
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /f >nul 2>&1
reg delete "HKCU\System\GameConfigStore" /v GameDVR_Enabled /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /f >nul 2>&1
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR >nul 2>&1
if not errorlevel 1 (
    echo FAILED: the all-users Game DVR policy is still set ^(run as Administrator^).
    if not defined SETUPTOOLS_GUI pause
    exit /b 1
)
echo Game Bar and Game DVR are back to Windows defaults.
if not defined SETUPTOOLS_GUI pause
exit /b 0
