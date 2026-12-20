# Glasswork

A Spotify theme for macOS that makes the desktop app look and behave like a Mac app. Every change is an
option in Spotify's **Settings > Theme**.

Glasswork is a [Spicetify](https://spicetify.app) theme. It isn't in the Spicetify Marketplace or any app
store; you install it from this repository.

## What Glasswork changes

### Light mode that follows macOS

- Spotify gets a real light mode, built from the light colors Spotify ships but never uses on the desktop.
  Artwork, photo headers and the mini player keep their own colors.
- **Appearance** offers Automatic, Light and Dark. Automatic follows macOS as it switches, with Glasswork
  Helper installed.
- Optionally, Spotify's window frame and traffic-light buttons follow light and dark mode too, instead
  of always staying dark (see [Window frame](#window-frame-follows-light-and-dark-mode)).
- Optionally, a Glasswork app icon with light and dark versions replaces Spotify's in the Dock and
  Finder.

### Mac style

**Style** chooses between Mac and Spotify. Spotify keeps Spotify's layout with Glasswork's light mode and
the options below. Mac, the default, changes the whole window:

- **Toolbar:** a transparent toolbar the page scrolls under, as in Music and Finder. The back, forward
  and Home buttons and the search field are Liquid Glass-style controls. The page's own buttons sit
  together in one group, and toolbar buttons show no tooltips.
- **Sidebars:** the library and the right panel sit beside the page as blurred glass sidebars, with
  content visible through them. The page runs underneath both, and the right panel opens and closes
  from one toolbar button, like an inspector.
- **Library:** a Messages-style sidebar with a glass search field. Spotify's type chips and sort
  orders become one filter menu, and the chosen type shows as a token in the search field, as in Finder
  and Mail. Rows have large artwork with a semibold title. Your account sits at the bottom of the
  sidebar.
- **Player:** a floating glass bar over the bottom of the page. **Player > Docked** keeps it along the
  bottom edge, still as glass, and moves the account button back to the toolbar's right corner.
- **Menus and controls:** the macOS system font, Mac-style menus, switches and pop-up buttons, and the
  arrow cursor instead of a pointing hand.
- **Buttons on pages:** card and Home shortcut play buttons are small dark glass circles, as in Music.
  Page headers have a labeled Play capsule beside glass controls.
- **Scrolling:** rows that scroll sideways end cleanly, without the dark shading Spotify draws over
  artwork at their edges.
- **Keyboard:** ⌘[ and ⌘] go back and forward, and ⌃⌘S shows or hides the sidebar, as in Finder and Music.
- **Remote playback:** when music plays on another device, the devices button turns the accent color
  and its tooltip names the device, instead of Spotify's blue banner under the player.

### Appearance options

- **Accent color:** Spotify green, or the accent color chosen in macOS.
- **Density:** Compact gives smaller page headers and single-line library rows with small artwork.

### Home

- Hide podcasts and shows, audiobooks, and promotions such as announcement banners and Meet DJ. When only
  music is left, Home opens on Music and the All chip goes away.

### Now Playing

- **Expand lyrics:** the Now Playing sidebar opens the whole lyrics card for each song instead of a short
  preview.
- **Simplify Now Playing:** shows only the song and the queue.

### Playback and social

- **Fill in missing lyrics:** when Spotify has no lyrics for a song, Glasswork looks it up on
  [LRCLIB](https://lrclib.net), a free lyrics database, and shows the lines in Spotify's own lyrics
  view. This sends the song's title and artist to lrclib.net.
- **Hide Smart Shuffle and DJ:** shuffle switches between on and off, and DJ entry points go away.
- **Hide Jam and friend activity**, and **Hide Spotify Studio**.

### Speed

- Artists and albums start loading when the pointer rests on them, so they open sooner.
- Artwork appears at once instead of fading in.

## Install

You need macOS and Spotify from [spotify.com](https://www.spotify.com/download) in `/Applications`.
Open Spotify and sign in once first. You don't need developer tools or an Apple developer account.

Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/brandons/glasswork/main/install.sh | zsh
```

The installer downloads the latest release into `~/Library/Application Support/Glasswork`, then:

1. Installs [Spicetify](https://spicetify.app) if you don't have it, after asking. Glasswork is a
   Spicetify theme and can't work without it.
2. Applies the theme. Spotify restarts with Glasswork.
3. Asks about three optional extras, explaining each one first:
   - **Glasswork Helper** (recommended), a small background app that starts at login. It lets
     **Appearance > Automatic** follow macOS light and dark mode, and it puts Glasswork back after
     Spotify updates itself. The next two extras need it.
   - **App icon**: Glasswork's icon, with light and dark versions, replaces Spotify's in the Dock and
     Finder. Spotify's own icon is saved, and turning the option off restores it.
   - **Window frame follows light and dark mode**, described [below](#window-frame-follows-light-and-dark-mode).

Then open Spotify's **Settings > Theme** to choose the Mac or Spotify style and change any option,
including the extras.

To skip the questions, add `-s -- --theme-only` (theme only) or `-s -- --helper --icon --window`
(everything) after `zsh`.

macOS may ask you to allow Glasswork Helper to modify apps (System Settings > Privacy & Security > App
Management). It needs that to put the theme and icon back after Spotify updates.

### Window frame follows light and dark mode

Spotify always draws its window frame and traffic-light buttons dark, even in light mode. This option
fixes that by renaming one setting inside Spotify's program. Before it changes anything, it explains
what will happen:

- Spotify quits and reopens.
- Glasswork Helper edits the Spotify app, then signs it again on your Mac, because macOS won't open an
  edited app otherwise. It uses an Apple certificate if you have one; otherwise an ad-hoc signature,
  which needs no developer account or tools.
- Spotify may ask once for access to your keychain. Choose Always Allow.

After Spotify updates, Glasswork Helper makes the change again. Turning the option off undoes it.

## Update

```sh
zsh ~/Library/Application\ Support/Glasswork/app/update.sh
```

This downloads the latest release and applies it. Quit and reopen Spotify to load it.

## After Spotify updates

A Spotify update replaces the app and removes the theme. With Glasswork Helper installed, Glasswork comes
back on its own the next time Spotify opens. Without it, run:

```sh
spicetify backup apply
```

If Spicetify reports that its backup is out of date, run `spicetify restore backup apply` instead.

## Uninstall

```sh
zsh ~/Library/Application\ Support/Glasswork/app/uninstall.sh
```

This removes Glasswork Helper, restores Spotify's icon, undoes the window frame change, and removes the
theme. Spicetify stays installed; remove it with `brew uninstall spicetify-cli` or `rm -rf ~/.spicetify`.
For a copy of Spotify with its original signature, reinstall it from spotify.com.

## Notes

- Only the window frame option signs Spotify again. With an Apple Development or Developer ID
  certificate on your Mac, Glasswork signs with it, which keeps Spotify's keychain access across
  updates; with an ad-hoc signature, Spotify may ask again after an update.
- Glasswork is tested with Spotify 1.3.14 and Spicetify 2.46.7. Spotify changes its app often, so a new
  version can break parts of the theme until Glasswork is updated.

## Development

Clone the repository and run the installer from it; Spicetify then loads the theme from your clone, and
`./update.sh` pulls instead of downloading. Installing Glasswork Helper from a clone compiles it, which
needs the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/brandons/glasswork.git
cd glasswork
./install.sh
```

- `theme/`: the Spicetify theme (`color.ini`, `user.css`, `theme.js`). Edit it, then run
  `spicetify refresh`.
- `helper/`: Glasswork Helper, its build script and its installer.
- `icon/`: the app icon, compiled ahead of time into `icon/compiled` by `icon/build.sh` (needs Xcode).
- `install.sh`, `update.sh`, `uninstall.sh`: the scripts above.
- `tools/check.sh`: the checks GitHub runs on every push. `--worktree` includes uncommitted changes.
- `tools/package.sh`: builds `dist/glasswork.tar.gz`, the release download.
- `tools/cdp.mjs`: drives Spotify over the DevTools protocol. Launch Spotify with
  `--remote-debugging-port=9222`, then run `node tools/cdp.mjs eval "<js>"`, `shot out.png`,
  `click x y` or `hover x y`.

Pushing a version tag (`git tag v1.0.1 && git push origin v1.0.1`) runs the checks and publishes a
release; installs and updates download the latest one.

## License

[MIT](LICENSE)
