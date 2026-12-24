@echo off
setlocal
title SpotX + Spicetify installer

:: Uses spotx-spicetify.ps1 next to this file when present, otherwise downloads
:: the latest script from GitHub. The PowerShell script is non-interactive and
:: safe to re-run: it repairs pristine Spotify files, runs SpotX, then installs
:: or updates Spicetify + Marketplace.

set "SCRIPT_URL=https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1"
set "PS=%SYSTEMROOT%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "LOCAL_SCRIPT=%~dp0spotx-spicetify.ps1"

if exist "%LOCAL_SCRIPT%" goto local
"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "& { $ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $d = Join-Path ([IO.Path]::GetTempPath()) ('spotx-spicetify-' + [Guid]::NewGuid().ToString('N') + '.ps1'); try { Invoke-WebRequest -UseBasicParsing -Uri '%SCRIPT_URL%' -OutFile $d; & $d } finally { Remove-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue } }"
goto done
:local
"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LOCAL_SCRIPT%"
:done
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo SpotX + Spicetify failed with exit code %RC%. Read the messages above.
if "%RC%"=="0" echo Done.
pause
exit /b %RC%
