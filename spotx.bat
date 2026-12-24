@echo off
setlocal
title SpotX installer

:: Uses spotx.ps1 next to this file when present, otherwise downloads the
:: latest script from GitHub. The PowerShell script repairs Spicetify-modified
:: files, runs SpotX non-interactively, and restarts Spotify.

set "SCRIPT_URL=https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1"
set "PS=%SYSTEMROOT%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "LOCAL_SCRIPT=%~dp0spotx.ps1"

if exist "%LOCAL_SCRIPT%" goto local
"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "& { $ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $s = Invoke-WebRequest -UseBasicParsing -Uri '%SCRIPT_URL%'; if ($s.Content -is [byte[]]) { $s = [Text.Encoding]::UTF8.GetString($s.Content) } else { $s = [string]$s.Content }; Invoke-Expression $s }"
goto done
:local
"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LOCAL_SCRIPT%"
:done
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo SpotX failed with exit code %RC%. Read the messages above.
if "%RC%"=="0" echo Done.
pause
exit /b %RC%
