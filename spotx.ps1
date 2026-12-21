# SpotX installer for the Spotify desktop client on Windows.
#
# Usage (PowerShell):
#   [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; iwr -useb 'https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1' | iex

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
$spotxParams = '-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on -start_spoti'

$spotxUrl = 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1'
$spotxMirrorUrl = 'https://spotx-official.github.io/run.ps1'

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

# Same invocation as the official one-liner: the script text is executed and
# $spotxParams is passed to it as separate arguments.
Invoke-Expression "& { $loader } $spotxParams"
