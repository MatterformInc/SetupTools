@echo off
:: Undo stop-account-prompts.bat: Microsoft account and "finish setting up" prompts back to Windows defaults.
setlocal
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement" /v ScoobeSystemSettingEnabled /f >nul 2>&1
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-310093Enabled /f >nul 2>&1
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_AccountNotifications /f >nul 2>&1
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\SystemSettings\AccountNotifications" /v EnableAccountNotifications /f >nul 2>&1
echo Account prompts are back to Windows defaults.
if not defined SETUPTOOLS_GUI pause
exit /b 0
