# spotxupdate

[SpotX](https://github.com/SpotX-Official/SpotX) installer/updater for the Spotify desktop client on Windows, with optional [Spicetify](https://github.com/spicetify/cli) + [Marketplace](https://github.com/spicetify/marketplace).

Both scripts are non-interactive and safe to re-run from stock Spotify, a SpotX-patched client, or a Spicetify-applied client. Spotify is closed automatically.

## Install / Update SpotX

Installs or updates SpotX only. Existing Spicetify files are repaired automatically before SpotX runs, then Spotify is started again.

```
iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1 | iex
```

Or download and run [spotx.ps1](spotx.ps1) / [spotx.bat](spotx.bat).

## Install / Update SpotX + Spicetify

Installs or updates SpotX first, then Spicetify + Marketplace via [spicetify-easy-install](https://github.com/m1nuzz/spicetify-easy-install). Spicetify always runs last because SpotX rewrites Spotify's UI files; the Spicetify step then restarts Spotify.

```
iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1 | iex
```

Or download and run [spotx-spicetify.ps1](spotx-spicetify.ps1) / [spotx-spicetify.bat](spotx-spicetify.bat).

## Notes

- Works in Windows PowerShell 5.1 and PowerShell 7, elevated or as a normal user.
- When pristine Spotify files are needed (for example, after Spicetify removed `Apps\xpui.spa`), the script extracts them from the official Spotify installer for the installed version and caches them in `%LOCALAPPDATA%\spotxupdate\pristine`.
- The `.bat` files use the `.ps1` next to them when present; otherwise they download the latest script from GitHub.
