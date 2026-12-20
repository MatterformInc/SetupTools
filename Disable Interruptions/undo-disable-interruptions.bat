@echo off
:: Undo disable-interruptions.bat: Windows default sleep / display timeouts on AC
:: (display off 10 min, sleep 30 min, disks 20 min) and tips / suggestions back on.
setlocal
set "RC=0"
powercfg /change monitor-timeout-ac 10 || set "RC=1"
powercfg /change standby-timeout-ac 30 || set "RC=1"
powercfg /change disk-timeout-ac 20 || set "RC=1"
set "CDM=HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
for %%v in (SubscribedContent-338389Enabled SubscribedContent-353694Enabled SubscribedContent-353696Enabled SoftLandingEnabled SystemPaneSuggestionsEnabled) do reg delete "%CDM%" /v %%v /f >nul 2>&1
if "%RC%"=="0" (
    echo Sleep and display timeouts back to Windows defaults; tips and suggestions back on.
) else (
    echo FAILED: some power timeouts could not be set.
)
if not defined SETUPTOOLS_GUI pause
exit /b %RC%
