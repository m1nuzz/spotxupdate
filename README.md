# spotxupdate

[SpotX](https://github.com/SpotX-Official/SpotX) installer for the Spotify desktop client on Windows.

## Install SpotX

```
iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx.ps1 | iex
```

Or download and run [spotx.ps1](spotx.ps1) / [spotx.bat](spotx.bat).

## Install SpotX + Spicetify

SpotX first, then [Spicetify](https://github.com/spicetify/cli) + [Marketplace](https://github.com/spicetify/marketplace) via [spicetify-easy-install](https://github.com/m1nuzz/spicetify-easy-install).

```
iwr -useb https://raw.githubusercontent.com/m1nuzz/spotxupdate/main/spotx-spicetify.ps1 | iex
```

Or download and run [spotx-spicetify.ps1](spotx-spicetify.ps1) / [spotx-spicetify.bat](spotx-spicetify.bat).

Notes:

- Close Spotify before running.
- Order matters: SpotX must run first, Spicetify last.
- If Spotify shows a black window, quit Spotify and re-run.
