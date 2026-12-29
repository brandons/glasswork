# Glasswork

A [Spicetify](https://spicetify.app) theme that brings Liquid Glass and other macOS aesthetics to Spotify.

![Glasswork in dark and light mode](screenshots/artist-split.jpg)

## Install

### macOS

```sh
curl -fsSL https://raw.githubusercontent.com/brandons/glasswork/main/install.sh | zsh
```

Needs the Spotify app from spotify.com. Installs Spicetify if you don't have it.

### Windows

In PowerShell:

```powershell
iwr -useb https://raw.githubusercontent.com/brandons/glasswork/main/install.ps1 | iex
```

Needs the Spotify app from spotify.com, not the Microsoft Store version. Installs Spicetify if you
don't have it. Light mode doesn't follow Windows automatically, so the toolbar gets a light and dark
button instead, and the extras below are macOS only. Glasswork is made on a Mac and hasn't been tried
on a Windows PC yet, so open an issue if something looks wrong.

### Spicetify Marketplace

Glasswork is also in the [Spicetify Marketplace](https://github.com/spicetify/marketplace), on macOS and Windows. If you already have Spicetify
and the Marketplace, open it in Spotify, search for Glasswork and click Install. On a Mac that leaves
out Glasswork Helper, so light mode won't follow your Mac automatically and the theme needs
`spicetify backup apply` after Spotify updates; the macOS script above adds the helper. On Windows
you lose nothing.

## Features

- Light mode that follows your macOS system appearance
- Glass toolbar buttons and glass music player
- The floating player is optional: switch Settings > Theme > Player to Docked for a full-width bar
  along the bottom, like Spotify's own
- Mac-style menus, switches and system font
- Finder shortcuts: ⌘[ / ⌘] for back and forward, ⌃⌘S to toggle the sidebar
- Hide podcasts, audiobooks, promos, Smart Shuffle, DJ and Jam
- Missing lyrics filled in from [LRCLIB](https://lrclib.net)
- Optional compact layout and macOS accent color

Everything can be turned on or off in Settings > Theme.

![Albums scrolling under the glass sidebars, toolbar and player](screenshots/shelves-split.jpg)
![The docked player in dark and light mode](screenshots/player-docked-split.jpg)
![Album page in light mode](screenshots/album-light.jpg)
![Theme settings in dark mode](screenshots/settings-dark.jpg)

## Extras

- **Glasswork Helper**: a small macOS login item. Optional but needed for automatic light/dark switching and for
  reapplying the theme after Spotify updates. It comes signed with Developer ID and notarized by Apple.
- **App icon**: macOS 26 style icon. The original is backed up and restored if you turn it off.
- **Window frame follows light and dark mode**: Spotify's window and title bar are set to dark by default. This changes the app and re-signs it (ad-hoc, no developer account needed). Spotify may ask for
  keychain access once.

macOS may ask you to allow Glasswork Helper under Privacy & Security > App Management.

## Update

The installer offers automatic updates, and they're on unless you say no. A background job checks for
a new release twice a day and installs it without restarting Spotify, so it loads the next time you
open Spotify. Settings > Theme shows which version you have and whether a newer one is out.

To update by hand on macOS:

```sh
zsh ~/Library/Application\ Support/Glasswork/app/update.sh
```

Add `--enable` or `--disable` to turn automatic updates on or off. On Windows, run the install line
again; it asks about automatic updates each time. Marketplace installs load the theme from this
repository whenever Spotify starts, so they're always current.

## Uninstall

On macOS:

```sh
zsh ~/Library/Application\ Support/Glasswork/app/uninstall.sh
```

On Windows, in PowerShell:

```powershell
iwr -useb https://raw.githubusercontent.com/brandons/glasswork/main/uninstall.ps1 | iex
```

Spicetify is left installed.

## Notes

- Tested with Spotify 1.3.14 and Spicetify 2.46.7. Spotify updates break themes now and then; open an
  issue if something looks off.
- Without the helper, and on Windows, run `spicetify backup apply` after Spotify updates.
- Not affiliated with Spotify.

## Development

```sh
git clone https://github.com/brandons/glasswork.git
cd glasswork
./install.sh
```

Edit `theme/`, then `spicetify refresh`. `tools/check.sh` runs the CI checks. Tagging `v*` publishes
a release, with Glasswork Helper signed and notarized using the secrets listed in
`.github/workflows/release.yml`. Installing from a clone builds the helper and signs it with your own
developer identity, or ad hoc if you don't have one.

## License

MIT
