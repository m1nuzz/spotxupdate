# SpotX + Spicetify installer/updater for the Spotify desktop client on Windows.
#
# 1) SpotX patches the client (ads, podcasts, update blocking, new theme).
# 2) Spicetify patches the already patched client (themes, extensions) and
#    installs Marketplace via spicetify-easy-install.
#
# Order matters: SpotX rewrites xpui, so running it after Spicetify would
# wipe the Spicetify patch. Spicetify must always run last.
# Spotify must be closed during both steps.
#
# The script is non-interactive and safe to re-run on every state:
#   - stock Spotify installation,
#   - Spicetify already applied (Apps\xpui folder, no Apps\xpui.spa),
#   - SpotX already applied without a usable pristine xpui backup.
# Before SpotX runs, a Spicetify-applied client is normalized and, when the
# original xpui.spa is not available, pristine files for the installed
# Spotify version are restored from the official installer (cached in
# %LOCALAPPDATA%\spotxupdate\pristine). SpotX itself refuses to patch otherwise.
#
# Usage (PowerShell):
#   iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1 | iex

& {
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    # Line for changing spotx parameters, each parameter should be separated by a space.
    # -start_spoti is intentionally not used: Spicetify needs Spotify closed.
    # -defender_exclusions_off and -no_pause keep SpotX fully non-interactive.
    $spotxParams = '-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on -defender_exclusions_off -no_pause'

    $spotxUrl = 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1'
    $spotxMirrorUrl = 'https://spotx-official.github.io/run.ps1'
    $spicetifyUrl = 'https://raw.githubusercontent.com/m1nuzz/spicetify-easy-install/main/install.ps1'
    $versionsManifestUrl = 'https://raw.githubusercontent.com/LoaderSpot/table/main/table/versions.json'
    $versionsManifestMirrorUrl = 'https://loaderspot.github.io/table/table/versions.json'
    $installerDownloadBase = 'https://loadspot.amd64fox1.workers.dev/download'
    $installerSizeMB = 50

    $spotifyDir = Join-Path $env:APPDATA 'Spotify'
    $spotifyExe = Join-Path $spotifyDir 'Spotify.exe'
    $appsDir = Join-Path $spotifyDir 'Apps'
    $cacheRoot = Join-Path $env:LOCALAPPDATA 'spotxupdate\pristine'

    function Write-Step {
        param([string]$Text)
        Write-Host ''
        Write-Host "=== $Text ===" -ForegroundColor Cyan
    }

    function Add-CacheBust {
        param([string]$Url)
        $sep = if ($Url.Contains('?')) { '&' } else { '?' }
        return $Url + $sep + 't=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }

    function Get-RemoteText {
        param([string]$Url, [int]$Retries = 2)
        $last = $null
        for ($i = 0; $i -le $Retries; $i++) {
            try {
                $response = Invoke-WebRequest -UseBasicParsing -Uri $Url -TimeoutSec 60
                if ($response.Content -is [byte[]]) {
                    return [System.Text.Encoding]::UTF8.GetString($response.Content)
                }
                return [string]$response.Content
            }
            catch {
                $last = $_
                if ($i -lt $Retries) { Start-Sleep -Seconds 2 }
            }
        }
        throw "Could not download $Url : $($last.Exception.Message)"
    }

    function Invoke-ChildPowerShell {
        param(
            [Parameter(Mandatory = $true)][string]$ScriptPath,
            [string[]]$Arguments = @(),
            [int]$TimeoutMinutes = 20,
            [string]$FailureMessage = 'PowerShell child process failed'
        )
        $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argLine = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $ScriptPath + '"'
        foreach ($a in $Arguments) {
            if ($a -match '[\s"]') { $argLine += ' "' + ($a -replace '"', '\"') + '"' } else { $argLine += ' ' + $a }
        }
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exe
        $psi.Arguments = $argLine
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        # Close the child's stdin right after start so a prompt in SpotX or
        # Spicetify gets EOF instead of reading keystrokes from the console.
        $psi.RedirectStandardInput = $true
        # When the wrapper runs inside PowerShell 7, this process inherits
        # PowerShell 7 module paths. A Windows PowerShell 5.1 child would then
        # load PowerShell 7's Microsoft.PowerShell.Archive (which needs a .NET
        # overload that .NET Framework lacks) and Expand-Archive -Force fails.
        # Give the child the standard Windows PowerShell module path instead.
        $winModulePath = @(
            (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Modules'),
            (Join-Path $env:ProgramFiles 'WindowsPowerShell\Modules'),
            (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\Modules')
        ) -join ';'
        $psi.EnvironmentVariables['PSModulePath'] = $winModulePath
        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        $null = $proc.Start()
        try { $proc.StandardInput.Close() } catch { }
        try {
            # Read both pipes asynchronously so a chatty child cannot deadlock.
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errTask = $proc.StandardError.ReadToEndAsync()
            if (-not $proc.WaitForExit($TimeoutMinutes * 60 * 1000)) {
                try { $proc.Kill() } catch { }
                throw "$FailureMessage (timed out after $TimeoutMinutes minutes)"
            }
            $proc.WaitForExit()
            $stdout = $outTask.GetAwaiter().GetResult()
            $stderr = $errTask.GetAwaiter().GetResult()
            if (-not [string]::IsNullOrWhiteSpace($stdout)) { Write-Host $stdout.TrimEnd() }
            if (-not [string]::IsNullOrWhiteSpace($stderr)) { Write-Host $stderr.TrimEnd() }
            return $proc.ExitCode
        }
        finally {
            $proc.Dispose()
        }
    }

    function Stop-Spotify {
        $deadline = (Get-Date).AddSeconds(15)
        do {
            $procs = @(Get-Process -Name 'Spotify' -ErrorAction SilentlyContinue)
            if ($procs.Count -eq 0) { return }
            foreach ($p in $procs) {
                try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch { }
            }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)
        if (@(Get-Process -Name 'Spotify' -ErrorAction SilentlyContinue).Count -gt 0) {
            throw 'Could not stop Spotify. Close Spotify and run the script again.'
        }
    }

    function Get-SpotifyArch {
        $arch = $env:PROCESSOR_ARCHITEW6432
        if ([string]::IsNullOrWhiteSpace($arch)) { $arch = $env:PROCESSOR_ARCHITECTURE }
        switch ($arch.ToUpperInvariant()) {
            'ARM64' { return 'arm64' }
            'AMD64' { return 'x64' }
            default { return 'x86' }
        }
    }

    function Test-ZipReadable {
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
        $zip = $null
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
            if ($zip.Entries.Count -eq 0) { return $false }
            foreach ($entry in $zip.Entries) {
                $stream = $entry.Open()
                try { $stream.CopyTo([System.IO.Stream]::Null) } finally { $stream.Dispose() }
            }
            return $true
        }
        catch { return $false }
        finally { if ($null -ne $zip) { $zip.Dispose() } }
    }

    # Returns 'Patched' for a SpotX-patched xpui.spa, 'Pristine' for an untouched
    # Spotify archive, 'Missing' when the file is absent and 'Invalid' otherwise.
    # Current SpotX appends "// Patched by SpotX" to xpui.js, older SpotX builds
    # did not always add that marker, so spotx-helper entries are checked too.
    function Get-SpaKind {
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return 'Missing' }
        $zip = $null
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
            $index = $zip.GetEntry('index.html')
            if ($null -eq $index -or $index.Length -eq 0) { return 'Invalid' }
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName.StartsWith('spotx-helper/', [System.StringComparison]::OrdinalIgnoreCase)) { return 'Patched' }
            }
            $jsEntry = $zip.GetEntry('xpui.js')
            if ($null -ne $jsEntry) {
                $reader = New-Object System.IO.StreamReader($jsEntry.Open())
                try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
                if ($text -match 'patched by spotx') { return 'Patched' }
                return 'Pristine'
            }
            if ($null -ne $zip.GetEntry('xpui-snapshot.js')) { return 'Pristine' }
            return 'Invalid'
        }
        catch { return 'Invalid' }
        finally { if ($null -ne $zip) { $zip.Dispose() } }
    }

    function Test-StockForSpotX {
        param([string]$SpotifyDir)
        $apps = Join-Path $SpotifyDir 'Apps'
        if (Test-Path -LiteralPath (Join-Path $apps 'xpui')) { return $false }
        if (Test-Path -LiteralPath (Join-Path $apps 'login')) { return $false }
        if ((Get-SpaKind (Join-Path $apps 'xpui.spa')) -ne 'Pristine') { return $false }
        if (-not (Test-ZipReadable (Join-Path $apps 'login.spa'))) { return $false }
        foreach ($bak in @(
                (Join-Path $apps 'xpui.bak'),
                (Join-Path $SpotifyDir 'Spotify.bak'),
                (Join-Path $SpotifyDir 'Spotify.dll.bak'),
                (Join-Path $SpotifyDir 'chrome_elf.dll.bak'))) {
            if (Test-Path -LiteralPath $bak) { return $false }
        }
        return $true
    }

    # Verifies that a downloaded installer or extracted binary is signed by
    # Spotify AB. Guards against a tampered version manifest pointing at a
    # different executable.
    function Test-SpotifySignature {
        param([string]$Path)
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        }
        catch { return $false }
        if ($sig.Status -ne 'Valid' -or $null -eq $sig.SignerCertificate) { return $false }
        return ($sig.SignerCertificate.Subject -match 'O=Spotify AB')
    }

    function Get-PristineSnapshotName {
        param([string]$Arch)
        if ($Arch -eq 'arm64') { return 'v8_context_snapshot.arm64.bin' }
        return 'v8_context_snapshot.bin'
    }

    function Test-CacheComplete {
        param([string]$CacheDir, [string]$Version, [string]$Arch)
        $metaPath = Join-Path $CacheDir 'meta.json'
        if (-not (Test-Path -LiteralPath $metaPath -PathType Leaf)) { return $false }
        try {
            $meta = Get-Content -LiteralPath $metaPath -Raw | ConvertFrom-Json
        }
        catch { return $false }
        if ([string]$meta.version -ne $Version -or [string]$meta.arch -ne $Arch) { return $false }
        $snapshot = Get-PristineSnapshotName $Arch
        foreach ($name in @('Spotify.exe', 'Spotify.dll', 'chrome_elf.dll', 'xpui.spa', 'login.spa', $snapshot)) {
            $p = Join-Path $CacheDir $name
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return $false }
            if ((Get-Item -LiteralPath $p).Length -le 0) { return $false }
        }
        if ((Get-SpaKind (Join-Path $CacheDir 'xpui.spa')) -ne 'Pristine') { return $false }
        if (-not (Test-ZipReadable (Join-Path $CacheDir 'login.spa'))) { return $false }
        return $true
    }

    # Returns a folder with pristine Spotify files for the installed version.
    # Uses the local cache when possible; otherwise downloads the official
    # Spotify installer for that exact version and extracts the needed files.
    function Get-PristineCache {
        param([string]$Version, [string]$Arch, [string]$TempDir)
        $cacheDir = Join-Path $cacheRoot ("{0}-{1}" -f $Version, $Arch)
        if (Test-CacheComplete -CacheDir $cacheDir -Version $Version -Arch $Arch) {
            Write-Host "Using cached pristine Spotify $Version files."
            return $cacheDir
        }

        Write-Host "Resolving official Spotify $Version installer..."
        $manifest = $null
        foreach ($url in @($versionsManifestUrl, $versionsManifestMirrorUrl)) {
            try {
                $manifest = (Get-RemoteText (Add-CacheBust $url)) | ConvertFrom-Json
                break
            }
            catch { }
        }
        if ($null -eq $manifest) {
            throw 'Could not load the Spotify versions manifest. Check the network connection and run the script again.'
        }
        $prop = $manifest.PSObject.Properties[$Version]
        if ($null -eq $prop) {
            $prop = @($manifest.PSObject.Properties | Where-Object { [string]$_.Value.fullversion -like "$Version.*" } |
                    Sort-Object { [version]([string]$_.Value.fullversion -replace '\.g[0-9a-f]+$', '') } -Descending) | Select-Object -First 1
        }
        if ($null -eq $prop) {
            throw "Spotify version $Version was not found in the versions manifest."
        }
        $fullVersion = [string]$prop.Value.fullversion
        if ($fullVersion -notmatch '^\d+\.\d+\.\d+\.\d+\.g[0-9a-f]+$') {
            throw "Invalid Spotify full version '$fullVersion' in the versions manifest."
        }
        $urls = @()
        $winAsset = $null
        if ($prop.Value.win) { $winAsset = $prop.Value.win.PSObject.Properties[$Arch] }
        if ($winAsset -and $winAsset.Value -and $winAsset.Value.url) { $urls += [string]$winAsset.Value.url }
        $urls += "$installerDownloadBase/spotify_installer-$fullVersion-$Arch.exe"
        $urls = @($urls | Select-Object -Unique)

        $installerPath = Join-Path $TempDir 'SpotifySetup.exe'
        $clientDir = Join-Path $TempDir 'client'
        $snapshotName = Get-PristineSnapshotName $Arch
        $extractError = $null
        $extracted = $false

        foreach ($url in $urls) {
            try {
                Write-Host "Downloading Spotify installer ($fullVersion-$Arch)..."
                if (Test-Path -LiteralPath $installerPath) { Remove-Item -LiteralPath $installerPath -Force }
                if (Test-Path -LiteralPath $clientDir) { Remove-Item -LiteralPath $clientDir -Recurse -Force }
                $wc = New-Object System.Net.WebClient
                try {
                    $wc.Headers.Add('User-Agent', 'Mozilla/5.0')
                    $wc.DownloadFile($url, $installerPath)
                }
                finally { $wc.Dispose() }
                $installerSize = (Get-Item -LiteralPath $installerPath).Length
                if ($installerSize -lt ($installerSizeMB * 1MB)) {
                    throw "Downloaded installer is too small ($installerSize bytes)."
                }
                if (-not (Test-SpotifySignature $installerPath)) {
                    throw 'Downloaded installer does not have a valid Spotify AB signature.'
                }
                Write-Host 'Extracting installer...'
                $extract = Start-Process -FilePath $installerPath -ArgumentList ('/extract "{0}"' -f $clientDir) -Wait -PassThru -WindowStyle Hidden
                if ($extract.ExitCode -ne 0) { throw "Installer extraction failed with exit code $($extract.ExitCode)." }
                $extractedExe = Join-Path $clientDir 'Spotify.exe'
                if (-not (Test-Path -LiteralPath $extractedExe -PathType Leaf)) { throw 'Extracted client has no Spotify.exe.' }
                foreach ($signedFile in @('Spotify.exe', 'Spotify.dll', 'chrome_elf.dll')) {
                    if (-not (Test-SpotifySignature (Join-Path $clientDir $signedFile))) {
                        throw "Extracted $signedFile does not have a valid Spotify AB signature."
                    }
                }
                $extractedVersion = (Get-Item -LiteralPath $extractedExe).VersionInfo.FileVersion
                if ($extractedVersion -ne $Version) { throw "Extracted Spotify version mismatch: expected $Version, got $extractedVersion." }
                foreach ($rel in @('Apps\xpui.spa', 'Apps\login.spa', 'Spotify.dll', 'chrome_elf.dll', $snapshotName)) {
                    $p = Join-Path $clientDir $rel
                    if (-not (Test-Path -LiteralPath $p -PathType Leaf) -or (Get-Item -LiteralPath $p).Length -eq 0) {
                        throw "Extracted installer is missing $rel."
                    }
                }
                if ((Get-SpaKind (Join-Path $clientDir 'Apps\xpui.spa')) -ne 'Pristine') { throw 'Extracted xpui.spa is not pristine.' }
                if (-not (Test-ZipReadable (Join-Path $clientDir 'Apps\login.spa'))) { throw 'Extracted login.spa is not a valid archive.' }
                $extracted = $true
                break
            }
            catch {
                $extractError = $_
                Write-Host "Installer attempt failed: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        if (-not $extracted) {
            throw "Could not obtain pristine Spotify files: $($extractError.Exception.Message)"
        }

        # Stage the files and write meta.json last, so an interrupted copy is
        # never treated as a valid cache entry.
        $stageDir = $cacheDir + '.tmp'
        if (Test-Path -LiteralPath $stageDir) { Remove-Item -LiteralPath $stageDir -Recurse -Force }
        $null = New-Item -ItemType Directory -Path $stageDir -Force
        $copies = @(
            @('Spotify.exe', 'Spotify.exe'),
            @('Spotify.dll', 'Spotify.dll'),
            @('chrome_elf.dll', 'chrome_elf.dll'),
            @($snapshotName, $snapshotName),
            @('Apps\xpui.spa', 'xpui.spa'),
            @('Apps\login.spa', 'login.spa')
        )
        foreach ($pair in $copies) {
            Copy-Item -LiteralPath (Join-Path $clientDir $pair[0]) -Destination (Join-Path $stageDir $pair[1]) -Force
        }
        foreach ($sig in @('Spotify.exe.sig', 'Spotify.dll.sig', 'libcef.dll.sig')) {
            $sigSrc = Join-Path $clientDir $sig
            if (Test-Path -LiteralPath $sigSrc -PathType Leaf) {
                Copy-Item -LiteralPath $sigSrc -Destination (Join-Path $stageDir $sig) -Force
            }
        }
        $meta = [ordered]@{
            version     = $Version
            arch        = $Arch
            fullversion = $fullVersion
            snapshot    = $snapshotName
            sourceUrl   = $urls[0]
            createdUtc  = (Get-Date).ToUniversalTime().ToString('o')
        }
        [System.IO.File]::WriteAllText((Join-Path $stageDir 'meta.json'), ($meta | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))

        if (-not (Test-Path -LiteralPath $cacheRoot)) { $null = New-Item -ItemType Directory -Path $cacheRoot -Force }
        if (Test-Path -LiteralPath $cacheDir) { Remove-Item -LiteralPath $cacheDir -Recurse -Force }
        Move-Item -LiteralPath $stageDir -Destination $cacheDir
        Remove-Item -LiteralPath $installerPath -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $clientDir -Recurse -Force -ErrorAction SilentlyContinue

        if (-not (Test-CacheComplete -CacheDir $cacheDir -Version $Version -Arch $Arch)) {
            throw 'Stored pristine Spotify cache failed validation.'
        }
        Write-Host "Cached pristine Spotify files in $cacheDir."
        return $cacheDir
    }

    function Repair-SpotifyForSpotX {
        param([string]$SpotifyDir, [string]$CacheDir, [string]$Arch)
        $apps = Join-Path $SpotifyDir 'Apps'
        $snapshotName = Get-PristineSnapshotName $Arch
        Stop-Spotify

        # Remove Spicetify-applied folders (restore-state cleanup) so SpotX does
        # not hit its "Spicetify detected" prompt or the broken file layout check.
        foreach ($name in @('xpui', 'login')) {
            $dir = Join-Path $apps $name
            if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
        }
        # Drop stale SpotX backups so SpotX has to create fresh ones from the
        # pristine files restored below.
        foreach ($bak in @(
                (Join-Path $apps 'xpui.bak'),
                (Join-Path $SpotifyDir 'Spotify.bak'),
                (Join-Path $SpotifyDir 'Spotify.dll.bak'),
                (Join-Path $SpotifyDir 'chrome_elf.dll.bak'),
                (Join-Path $SpotifyDir 'Spotify.exe.bak'))) {
            if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue }
        }
        $copies = @(
            @('xpui.spa', (Join-Path $apps 'xpui.spa')),
            @('login.spa', (Join-Path $apps 'login.spa')),
            @('Spotify.exe', (Join-Path $SpotifyDir 'Spotify.exe')),
            @('Spotify.dll', (Join-Path $SpotifyDir 'Spotify.dll')),
            @('chrome_elf.dll', (Join-Path $SpotifyDir 'chrome_elf.dll')),
            @($snapshotName, (Join-Path $SpotifyDir $snapshotName)),
            @('Spotify.exe.sig', (Join-Path $SpotifyDir 'Spotify.exe.sig')),
            @('Spotify.dll.sig', (Join-Path $SpotifyDir 'Spotify.dll.sig')),
            @('libcef.dll.sig', (Join-Path $SpotifyDir 'libcef.dll.sig'))
        )
        foreach ($pair in $copies) {
            $src = Join-Path $CacheDir $pair[0]
            if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
            $dst = $pair[1]
            if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Force }
            Copy-Item -LiteralPath $src -Destination $dst -Force
        }
        if ((Get-SpaKind (Join-Path $apps 'xpui.spa')) -ne 'Pristine') {
            throw 'Failed to restore a pristine xpui.spa for SpotX.'
        }
    }

    function Invoke-SpotXRun {
        param([string]$TempDir)
        $params = @($spotxParams -split '\s+' | Where-Object { $_ })
        $storeSpotify = $null
        try { $storeSpotify = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue } catch { }
        if ($storeSpotify -and ($params -notcontains '-confirm_uninstall_ms_spoti')) {
            Write-Host 'Microsoft Store Spotify detected: it will be removed to avoid conflicts.' -ForegroundColor Yellow
            $params += '-confirm_uninstall_ms_spoti'
        }

        $loader = $null
        try {
            $loader = Get-RemoteText (Add-CacheBust $spotxUrl)
        }
        catch {
            Write-Host 'SpotX primary URL failed, using mirror...' -ForegroundColor Yellow
            if ($params -notcontains '-m') { $params += '-m' }
            $loader = Get-RemoteText (Add-CacheBust $spotxMirrorUrl)
        }
        $loaderPath = Join-Path $TempDir 'spotx-run.ps1'
        [System.IO.File]::WriteAllText($loaderPath, $loader, (New-Object System.Text.UTF8Encoding($true)))

        $code = Invoke-ChildPowerShell -ScriptPath $loaderPath -Arguments $params -TimeoutMinutes 20 -FailureMessage 'SpotX did not finish'
        if ($code -ne 0) { throw "SpotX exited with code $code." }
    }

    # SpotX exits with code 0 even when it stops on a missing backup or a
    # broken file, so the patch state is verified from the files themselves.
    function Test-SpotXPatch {
        param([string]$SpotifyDir, [version]$SpotifyVersion)
        $apps = Join-Path $SpotifyDir 'Apps'
        $problems = @()
        $spaKind = Get-SpaKind (Join-Path $apps 'xpui.spa')
        if ($spaKind -ne 'Patched') { $problems += "Apps\xpui.spa is '$spaKind' (expected SpotX-patched)" }
        $bakKind = Get-SpaKind (Join-Path $apps 'xpui.bak')
        if ($bakKind -ne 'Pristine') { $problems += "Apps\xpui.bak is '$bakKind' (expected pristine)" }
        $requiredBaks = @('Spotify.bak')
        if ($SpotifyVersion -ge [version]'1.2.70.253') {
            $requiredBaks += 'Spotify.dll.bak', 'chrome_elf.dll.bak'
        }
        foreach ($bak in $requiredBaks) {
            if (-not (Test-Path -LiteralPath (Join-Path $SpotifyDir $bak) -PathType Leaf)) { $problems += "$bak is missing" }
        }
        return $problems
    }

    function Reset-SpicetifyBackup {
        # Spicetify's saved Backup may hold an xpui.spa patched by an older SpotX
        # run. Clearing it lets spicetify-easy-install snapshot the freshly
        # SpotX-patched files in its backup step, so SpotX updates reach the
        # final Spicetify-applied state.
        $backupDir = Join-Path $env:APPDATA 'spicetify\Backup'
        if (Test-Path -LiteralPath $backupDir) {
            Remove-Item -LiteralPath $backupDir -Recurse -Force
        }
    }

    function Invoke-SpicetifyRun {
        param([string]$TempDir)
        $scriptPath = Join-Path $TempDir 'spicetify-easy-install.ps1'
        $text = Get-RemoteText (Add-CacheBust $spicetifyUrl)
        [System.IO.File]::WriteAllText($scriptPath, $text, (New-Object System.Text.UTF8Encoding($true)))
        # The installer fetches the Spicetify release, Marketplace, and config
        # files from GitHub. Retry once on a transient failure; its own
        # restore/backup/apply flow tolerates a partial previous attempt.
        $codes = @()
        for ($attempt = 1; $attempt -le 2; $attempt++) {
            $code = Invoke-ChildPowerShell -ScriptPath $scriptPath -Arguments @() -TimeoutMinutes 15 -FailureMessage 'Spicetify installation did not finish'
            $codes += $code
            if ($code -eq 0) { return }
            if ($attempt -lt 2) {
                Write-Host "Spicetify installation failed with exit code $code; retrying..." -ForegroundColor Yellow
                Stop-Spotify
                Reset-SpicetifyBackup
                Start-Sleep -Seconds 3
            }
        }
        throw "Spicetify installation failed with exit code $($codes -join ', ')."
    }

    function Test-FinalState {
        param([string]$SpotifyDir)
        $apps = Join-Path $SpotifyDir 'Apps'
        $xpuiDir = Join-Path $apps 'xpui'
        $problems = @()
        if (-not (Test-Path -LiteralPath (Join-Path $xpuiDir 'xpui.js') -PathType Leaf)) { $problems += 'Apps\xpui\xpui.js is missing' }
        if (-not (Test-Path -LiteralPath (Join-Path $xpuiDir 'index.html') -PathType Leaf)) { $problems += 'Apps\xpui\index.html is missing' }
        if (-not (Test-Path -LiteralPath (Join-Path $xpuiDir 'spotx-helper') -PathType Container)) { $problems += 'SpotX helper files are missing in Apps\xpui' }
        $marketplace = Join-Path $env:APPDATA 'spicetify\CustomApps\marketplace\manifest.json'
        if (-not (Test-Path -LiteralPath $marketplace -PathType Leaf)) { $problems += 'Marketplace files are missing in spicetify user data' }
        return $problems
    }

    Write-Host ''
    $spotXOnlyMode = ($env:SPOTXUPDATE_SPOTX_ONLY -eq '1')
    Remove-Item Env:\SPOTXUPDATE_SPOTX_ONLY -ErrorAction SilentlyContinue
    $stepTotal = if ($spotXOnlyMode) { 2 } else { 3 }
    if ($spotXOnlyMode) {
        Write-Host '=== SpotX installer/updater (SpotX only) ===' -ForegroundColor Cyan
    }
    else {
        Write-Host '=== SpotX + Spicetify installer/updater ===' -ForegroundColor Cyan
    }
    if (-not (Test-Path -LiteralPath $spotifyExe -PathType Leaf)) {
        throw "Spotify was not found at $spotifyExe. Install Spotify first."
    }

    $installedVersion = (Get-Item -LiteralPath $spotifyExe).VersionInfo.FileVersion
    $installedVersionParsed = $null
    if (-not [version]::TryParse($installedVersion, [ref]$installedVersionParsed)) {
        throw "Could not determine the installed Spotify version (got '$installedVersion')."
    }
    Write-Host "Spotify $installedVersion at $spotifyDir"

    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('spotxupdate-' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $tempDir -Force
    $scriptFailed = $true
    try {
        Write-Step "1/$stepTotal Preparing Spotify for SpotX"
        Stop-Spotify
        if (Test-StockForSpotX -SpotifyDir $spotifyDir) {
            Write-Host 'Spotify files are stock; no restore needed.'
        }
        else {
            Write-Host 'Spotify is patched, partially patched, or modified by Spicetify.'
            Write-Host 'Restoring pristine files before running SpotX.'
            $arch = Get-SpotifyArch
            $cacheDir = Get-PristineCache -Version $installedVersion -Arch $arch -TempDir $tempDir
            Repair-SpotifyForSpotX -SpotifyDir $spotifyDir -CacheDir $cacheDir -Arch $arch
            Write-Host 'Pristine Spotify files restored.' -ForegroundColor Green
        }

        Write-Step "2/$stepTotal SpotX"
        Stop-Spotify
        Invoke-SpotXRun -TempDir $tempDir
        Stop-Spotify
        $problems = @(Test-SpotXPatch -SpotifyDir $spotifyDir -SpotifyVersion $installedVersionParsed)
        if ($problems.Count -gt 0) {
            throw ("SpotX did not patch Spotify correctly:`n - " + ($problems -join "`n - "))
        }
        Write-Host 'SpotX patch verified.' -ForegroundColor Green

        if (-not $spotXOnlyMode) {
            Write-Step "3/$stepTotal Spicetify + Marketplace"
            Stop-Spotify
            Reset-SpicetifyBackup
            Invoke-SpicetifyRun -TempDir $tempDir
            $problems = @(Test-FinalState -SpotifyDir $spotifyDir)
            if ($problems.Count -gt 0) {
                throw ("Spicetify did not finish correctly:`n - " + ($problems -join "`n - "))
            }
            $spicetifyExe = Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe'
            $spicetifyVersion = ''
            if (Test-Path -LiteralPath $spicetifyExe -PathType Leaf) {
                try { $spicetifyVersion = ((& $spicetifyExe -v 2>$null | Out-String).Trim()) } catch { }
                if ($spicetifyVersion -match 'v?(\d+\.\d+\.\d+)') { $spicetifyVersion = $Matches[1] }
            }
            Write-Host ''
            Write-Host '=== Done ===' -ForegroundColor Green
            Write-Host "SpotX: patched Spotify $installedVersion"
            if ($spicetifyVersion) { Write-Host "Spicetify: v$spicetifyVersion with Marketplace" }
            Write-Host 'If Spotify is not open yet, start it from the Start menu. Marketplace is in the Spotify sidebar.'
        }
        else {
            Write-Host ''
            Write-Host '=== Done ===' -ForegroundColor Green
            Write-Host "SpotX: patched Spotify $installedVersion"
            try {
                Start-Process -FilePath $spotifyExe -WorkingDirectory $spotifyDir
                Write-Host 'Spotify started.'
            }
            catch {
                Write-Host "Could not start Spotify ($($_.Exception.Message)). Start it from the Start menu." -ForegroundColor Yellow
            }
        }
        $scriptFailed = $false
    }
    finally {
        if ($scriptFailed) {
            Write-Host ''
            Write-Host "Temporary files kept for troubleshooting: $tempDir" -ForegroundColor Yellow
        }
        else {
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
