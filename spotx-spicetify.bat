@echo off
setlocal

:: SpotX + Spicetify installer for the Spotify desktop client on Windows.
::
:: 1) SpotX patches the client (ads, podcasts, update blocking, new theme).
:: 2) Spicetify patches the already patched client (themes, extensions) and
::    installs Marketplace.
::
:: Order matters: SpotX rewrites xpui, so running it after Spicetify would
:: wipe the Spicetify patch. Spicetify must always run last.
:: Spotify must be closed during both steps.

:: Line for changing spotx parameters, each parameter should be separated by a space
:: -start_spoti is intentionally not used: Spicetify needs Spotify closed
set param=-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on

set url='https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1'
set url2='https://spotx-official.github.io/run.ps1'
set tls=[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12;
set spicetify='https://raw.githubusercontent.com/m1nuzz/spicetify-easy-install/main/install.ps1'

title SpotX + Spicetify installer

echo ============================================================
echo  [1/2] SpotX
echo ============================================================
taskkill /IM Spotify.exe /F >nul 2>&1
%SYSTEMROOT%\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile ^
-Command %tls% $p='%param%'; """ & { $(try { iwr -useb %url% } catch { $p+= ' -m'; iwr -useb %url2% })} $p """" | iex
if errorlevel 1 echo WARNING: SpotX returned an error. Continuing with Spicetify.

echo.
echo ============================================================
echo  [2/2] Spicetify + Marketplace
echo ============================================================
taskkill /IM Spotify.exe /F >nul 2>&1
%SYSTEMROOT%\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& { iwr -useb %spicetify% | iex }"
if errorlevel 1 (
    echo.
    echo Spicetify installation failed. Read the messages above.
    echo If Spotify shows a black window: quit Spotify, run this file again.
    pause
    exit /b 1
)

echo.
echo Done. Start Spotify from the Start menu.
echo Marketplace is in the Spotify sidebar.
pause
exit /b 0
