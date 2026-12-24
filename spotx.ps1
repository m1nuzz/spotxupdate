# SpotX-only installer/updater for the Spotify desktop client on Windows.
#
# Delegates to spotx-spicetify.ps1 in SpotX-only mode. That script stops
# Spotify, restores pristine files when the client was patched or modified by
# Spicetify, runs SpotX non-interactively, verifies the patch, and restarts
# Spotify. Safe to re-run from stock, SpotX-only, or Spicetify-applied state.
#
# Usage (PowerShell):
#   iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1 | iex

& {
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $wrapperUrl = 'https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1'
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri ($wrapperUrl + '?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -TimeoutSec 60
        if ($response.Content -is [byte[]]) {
            $code = [System.Text.Encoding]::UTF8.GetString($response.Content)
        }
        else {
            $code = [string]$response.Content
        }
    }
    catch {
        throw "Could not download the SpotX updater: $($_.Exception.Message)"
    }
    if ([string]::IsNullOrWhiteSpace($code)) { throw 'Downloaded an empty SpotX updater script.' }

    $env:SPOTXUPDATE_SPOTX_ONLY = '1'
    try {
        Invoke-Expression $code
    }
    finally {
        Remove-Item Env:\SPOTXUPDATE_SPOTX_ONLY -ErrorAction SilentlyContinue
    }
}
