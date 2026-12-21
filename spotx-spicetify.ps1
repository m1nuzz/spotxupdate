# SpotX + Spicetify installer for the Spotify desktop client on Windows.
#
# 1) SpotX patches the client (ads, podcasts, update blocking, new theme).
# 2) Spicetify patches the already patched client (themes, extensions) and
#    installs Marketplace via spicetify-easy-install.
#
# Order matters: SpotX rewrites xpui, so running it after Spicetify would
# wipe the Spicetify patch. Spicetify must always run last.
# Spotify must be closed during both steps.
#
# Usage (PowerShell):
#   [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; iwr -useb 'https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1' | iex

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Get-RemoteScriptText {
    param([string]$Url)
    $response = Invoke-WebRequest -UseBasicParsing -Uri $Url
    if ($response.Content -is [byte[]]) {
        return [System.Text.Encoding]::UTF8.GetString($response.Content)
    }
    return [string]$response.Content
}

# Line for changing spotx parameters, each parameter should be separated by a space
# -start_spoti is intentionally not used: Spicetify needs Spotify closed
$spotxParams = '-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on'

$spotxUrl = 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1'
$spotxMirrorUrl = 'https://spotx-official.github.io/run.ps1'
$spicetifyUrl = 'https://raw.githubusercontent.com/m1nuzz/spicetify-easy-install/main/install.ps1'

Write-Host ''
Write-Host '=== [1/2] SpotX ===' -ForegroundColor Cyan
Get-Process -Name Spotify -ErrorAction SilentlyContinue | Stop-Process -Force

Write-Host 'Downloading SpotX installer...' -NoNewline
try {
    try {
        $loader = Get-RemoteScriptText -Url $spotxUrl
    } catch {
        Write-Host ' primary failed, using mirror...' -NoNewline
        $spotxParams += ' -m'
        $loader = Get-RemoteScriptText -Url $spotxMirrorUrl
    }
    Write-Host ' OK' -ForegroundColor Green
} catch {
    Write-Host ' ERROR' -ForegroundColor Red
    throw "Could not download the SpotX installer: $($_.Exception.Message)"
}

try {
    Invoke-Expression "& { $loader } $spotxParams"
} catch {
    Write-Host "WARNING: SpotX returned an error: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host 'Continuing with Spicetify.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '=== [2/2] Spicetify + Marketplace ===' -ForegroundColor Cyan
Get-Process -Name Spotify -ErrorAction SilentlyContinue | Stop-Process -Force

$spicetifyScript = Get-RemoteScriptText -Url $spicetifyUrl
Invoke-Expression $spicetifyScript
