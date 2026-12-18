# Duo

A Spicetify theme that keeps Spotify's stock layout and type, adds a macOS-style light mode,
and switches with the system appearance.

- `theme/`: the Spicetify theme (`color.ini`, `user.css`, `theme.js`).
- `helper/`: Duo Appearance, a background app that tells the theme the system appearance.
  Without it, Settings > Theme > Appearance still offers Light and Dark.
- `icon/`: the replacement app icon and its installer.
- `tools/cdp.mjs`: drives Spotify over the DevTools protocol for testing. Launch Spotify with
  `--remote-debugging-port=9222`, then `node tools/cdp.mjs eval "<js>"` or `shot out.png`.

## Install

    ./install.sh           # theme + helper
    icon/install.sh        # optional icon

`~/.config/spicetify/Themes/Duo` is a link to `theme/`, so after editing run `spicetify refresh`.
A Spotify update removes the theme and icon; run `spicetify backup apply` and `icon/install.sh` again.
