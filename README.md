# Glasswork

A Spotify theme for macOS that makes the desktop app look and behave like a Mac app: a light mode
that follows the system, a Finder-style sidebar, a glass toolbar, Mac menus and controls, and a floating
player. Every change is a switch in Spotify's Settings > Theme, with presets from "Full Apple" to
"Stock Spotify".

Glasswork is a [Spicetify](https://spicetify.app) theme. It isn't in the Spicetify Marketplace or any app
store; you install it from this repository.

## Requirements

- macOS, with Spotify downloaded from [spotify.com](https://www.spotify.com/download) in `/Applications`.
  Open it and sign in once before installing.
- [Spicetify](https://spicetify.app). The installer offers to install it for you (with Homebrew if you
  have it, otherwise with Spicetify's own installer).
- Glasswork Helper, the optional helper, needs the Xcode Command Line Tools (`xcode-select --install`).

## Install

```sh
git clone https://github.com/<owner>/glasswork.git ~/Glasswork
cd ~/Glasswork
./install.sh
```

The installer links the theme into Spicetify, applies it (Spotify restarts), and then asks about two
optional extras:

- **Glasswork Helper**, a small background app that starts at login. It lets Appearance > Automatic follow
  the macOS light and dark setting, and it reapplies Glasswork after Spotify updates itself. Without it, Glasswork
  still works, and Appearance offers Light and Dark.
- **The app icon**, a Glasswork icon for Spotify with light and dark variants. It replaces the icon inside
  Spotify.app.

Neither one edits Spotify's program or signs it again. macOS may ask you to allow Glasswork Helper to
modify apps, because it puts the theme and icon back after Spotify updates (System Settings > Privacy &
Security > App Management).

To skip the questions, use `./install.sh --theme-only`, or `./install.sh --helper --icon` for everything.

Keep the folder where you cloned it: Spicetify loads the theme from there.

### Window frame follows light and dark mode (optional)

Spotify always draws its window frame and traffic-light buttons dark, even in light mode. With Glasswork
Appearance installed, **Settings > Theme > Window frame follows light and dark mode** fixes that by renaming one setting
inside Spotify's program. Before it changes anything, it explains what will happen:

- Spotify quits and reopens.
- Glasswork Helper edits the Spotify app, then signs it again on your Mac, because macOS won't open an
  edited app otherwise. This uses an Apple certificate if you have one; otherwise an ad-hoc signature,
  which needs no developer account or tools.
- macOS may ask you to allow Glasswork Helper to modify apps, and Spotify may ask once for your keychain.

After Spotify updates, Glasswork Helper makes the change again. Turning the setting off undoes it.

After installing, open Spotify's **Settings > Theme**. Pick a preset, then adjust any option.

## Update

```sh
cd ~/Glasswork
./update.sh
```

This pulls the latest version and applies it. Quit and reopen Spotify to load it.

## After Spotify updates

A Spotify update replaces the app and removes the theme. With Glasswork Helper installed, Glasswork comes back on
its own the next time Spotify opens. Without it, run:

```sh
spicetify backup apply
```

If Spicetify reports that its backup is out of date, run `spicetify restore backup apply` instead.

## Uninstall

```sh
cd ~/Glasswork
./uninstall.sh
```

This removes Glasswork Helper, restores Spotify's icon, undoes the window frame change, and removes the theme. Spicetify stays
installed; remove it with `brew uninstall spicetify-cli` or `rm -rf ~/.spicetify`. For a copy of Spotify
with its original signature, reinstall it from spotify.com.

## Notes

- Only the window frame option signs Spotify again. That can make Spotify ask once for access to its
  keychain item. With an Apple Development or Developer ID certificate on your Mac, Glasswork signs with it,
  which keeps that access across Spotify updates; without one, it uses an ad-hoc signature.
- Glasswork is tested with Spotify 1.3.14 and Spicetify 2.46.7. Spotify changes its app often, so a new
  version can break parts of the theme until Glasswork is updated.

## Repository

- `theme/`: the Spicetify theme (`color.ini`, `user.css`, `theme.js`).
- `helper/`: Glasswork Helper and its installer.
- `icon/`: the app icon and its installer.
- `install.sh`, `update.sh`, `uninstall.sh`: the scripts above.
- `tools/cdp.mjs`: drives Spotify over the DevTools protocol for development. Launch Spotify with
  `--remote-debugging-port=9222`, then run `node tools/cdp.mjs eval "<js>"`, `shot out.png`,
  `click x y` or `hover x y`.

While working on the theme, edit the files in `theme/` and run `spicetify refresh`.
