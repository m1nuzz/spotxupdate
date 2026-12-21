# spotxupdate

[SpotX](https://github.com/SpotX-Official/SpotX) installer for the Spotify desktop client on Windows. Two variants: SpotX alone, and SpotX + Spicetify.

## Install SpotX

In PowerShell:

```
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; iwr -useb 'https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1' | iex
```

Or download and run [spotx.ps1](spotx.ps1) or [spotx.bat](spotx.bat).

Manual one-liner (upstream SpotX command):

```
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $p='-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on -start_spoti'; iex "& { $(try { iwr -useb 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1' } catch { $p+=' -m'; iwr -useb 'https://spotx-official.github.io/run.ps1' }) } $p"
```

## Install SpotX + Spicetify

Installs SpotX first, then [Spicetify](https://github.com/spicetify/cli) + [Marketplace](https://github.com/spicetify/marketplace) via [spicetify-easy-install](https://github.com/m1nuzz/spicetify-easy-install).

In PowerShell:

```
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; iwr -useb 'https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1' | iex
```

Or download and run [spotx-spicetify.ps1](spotx-spicetify.ps1) or [spotx-spicetify.bat](spotx-spicetify.bat).

Manual one-liner:

```
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $p='-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on'; iex "& { $(try { iwr -useb 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1' } catch { $p+=' -m'; iwr -useb 'https://spotx-official.github.io/run.ps1' }) } $p"; Get-Process Spotify -ErrorAction SilentlyContinue | Stop-Process -Force; iex (irm -useb 'https://raw.githubusercontent.com/m1nuzz/spicetify-easy-install/main/install.ps1')
```

Notes:

- Order matters. SpotX rewrites `xpui`, so it must run first: running it after Spicetify wipes the Spicetify patch.
- Close Spotify before running. Both steps patch client files and fail while the app is open.
- `-start_spoti` is dropped in the combined variant, because Spicetify needs Spotify closed.
- After a Spotify update, re-run the whole command. Re-running is safe: SpotX reapplies, Spicetify restores pristine files and applies again.
- If Spotify shows a black window, quit Spotify and re-run.
