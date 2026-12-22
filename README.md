# Glasswork

A Spicetify theme that brings Liquid Glass and other macOS aesthetics to Spotify.

![Glasswork in dark and light mode](screenshots/artist-split.jpg)

## Install

### macOS

```sh
curl -fsSL https://raw.githubusercontent.com/brandons/glasswork/main/install.sh | zsh
```

Needs the Spotify app from spotify.com. Installs Spicetify if you don't have it.

### Windows

Glasswork is made on a Mac and hasn't been tested on Windows yet. In PowerShell, install Spicetify if you
don't have it, then put the theme in Spicetify's Themes folder and apply it:

```powershell
iwr -useb https://raw.githubusercontent.com/spicetify/cli/main/install.ps1 | iex
iwr https://github.com/brandons/glasswork/releases/latest/download/glasswork.tar.gz -OutFile "$env:TEMP\glasswork.tar.gz"
tar -xzf "$env:TEMP\glasswork.tar.gz" -C $env:TEMP
Remove-Item -Recurse -Force "$env:APPDATA\spicetify\Themes\Glasswork" -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$env:APPDATA\spicetify\Themes" | Out-Null
Move-Item "$env:TEMP\glasswork\theme" "$env:APPDATA\spicetify\Themes\Glasswork"
spicetify config current_theme Glasswork color_scheme Base inject_theme_js 1 inject_css 1 replace_colors 1
spicetify backup apply
```

Needs the Spotify app from spotify.com, not the Microsoft Store version. Light mode doesn't follow
Windows automatically, so the toolbar gets a light and dark button instead. The extras below are
macOS only.

### Spicetify Marketplace

Glasswork is also in the Spicetify Marketplace, on macOS and Windows. That installs the theme alone,
without Glasswork Helper, so light mode won't follow your Mac automatically and the theme needs
`spicetify backup apply` after Spotify updates. The script above adds the helper.

## Features

- Light mode that follows your macOS system appearance
- Glass toolbar buttons and glass music player
- Floating or docked player
- Mac-style menus, switches and system font
- Finder shortcuts: ⌘[ / ⌘] for back and forward, ⌃⌘S to toggle the sidebar
- Hide podcasts, audiobooks, promos, Smart Shuffle, DJ and Jam
- Missing lyrics filled in from [LRCLIB](https://lrclib.net)
- Optional compact layout and macOS accent color

Everything can be turned on or off in Settings > Theme.

![Albums scrolling under the glass sidebars, toolbar and player](screenshots/shelves-split.jpg)
![Album page in light mode](screenshots/album-light.jpg)
![Theme settings in dark mode](screenshots/settings-dark.jpg)

## Extras

- **Glasswork Helper**: a small macOS login item. Optional but needed for automatic light/dark switching and for
  reapplying the theme after Spotify updates.
- **App icon**: macOS 26 style icon. The original is backed up and restored if you turn it off.
- **Window frame follows light and dark mode**: Spotify's window and title bar are set to dark by default. This changes the app and re-signs it (ad-hoc, no developer account needed). Spotify may ask for
  keychain access once.

macOS may ask you to allow Glasswork Helper under Privacy & Security > App Management.

## Update

On macOS:

```sh
zsh ~/Library/Application\ Support/Glasswork/app/update.sh
```

On Windows, run the Windows install commands again.

## Uninstall

On macOS:

```sh
zsh ~/Library/Application\ Support/Glasswork/app/uninstall.sh
```

On Windows, in PowerShell:

```powershell
spicetify config current_theme " "
spicetify apply
Remove-Item -Recurse -Force "$env:APPDATA\spicetify\Themes\Glasswork"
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
a release.

## License

MIT
