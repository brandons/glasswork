#!/bin/zsh
# Installs Glasswork: Spicetify (if needed), the theme, and optionally the helper and the app icon.
# Usage: ./install.sh                                        asks about each optional part
#        ./install.sh --auto-update --helper --icon --window installs everything without asking
#        ./install.sh --theme-only                           theme only, no questions
#        --no-auto-update                                    skips automatic updates without asking
set -euo pipefail
repo=${GLASSWORK_REPO:-brandons/glasswork}
here=${0:A:h}

# Run on its own (curl -fsSL .../install.sh | zsh), it downloads the latest release into Application
# Support and runs the installer there, reading answers from the keyboard rather than the pipe.
if [[ ! -f ${0:A} || ! -d $here/theme ]]; then
  dest="$HOME/Library/Application Support/Glasswork/app"
  print -P "%B==>%b Downloading the latest Glasswork"
  tmp=$(mktemp -d)
  curl -fsSL "${GLASSWORK_DOWNLOAD:-https://github.com/$repo/releases/latest/download/glasswork.tar.gz}" | tar -xz -C "$tmp"
  mkdir -p "${dest:h}"
  rm -rf "$dest"
  mv "$tmp/glasswork" "$dest"
  rm -rf "$tmp"
  if { : </dev/tty; } 2>/dev/null; then exec zsh "$dest/install.sh" "$@" </dev/tty; else exec zsh "$dest/install.sh" "$@"; fi
fi
spotify=${GLASSWORK_SPOTIFY:-/Applications/Spotify.app}
want_updates="" want_helper="" want_icon="" want_window=""
for arg in "$@"; do
  case $arg in
    --helper) want_helper=yes ;;
    --icon) want_icon=yes ;;
    --window) want_window=yes ;;
    --auto-update) want_updates=yes ;;
    --no-auto-update) want_updates=no ;;
    --theme-only) want_updates=${want_updates:-no} want_helper=no want_icon=no want_window=no ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

say() { print -P "%B==>%b $*"; }
fail() { print -P "%F{red}Error:%f $*" >&2; exit 1; }
ask() {
  [[ -t 0 ]] || return 1
  local reply
  read -r "reply?$1 [y/N] "
  [[ $reply == [yY]* ]]
}
ask_yes() {
  [[ -t 0 ]] || return 1
  local reply
  read -r "reply?$1 [Y/n] "
  [[ $reply != [nN]* ]]
}

[[ $(uname) == Darwin ]] || fail "Glasswork is a theme for Spotify on macOS."
[[ -d $spotify ]] || fail "Spotify isn't in /Applications. Install it from https://www.spotify.com/download and open it once."
[[ -d "$HOME/Library/Application Support/Spotify" ]] ||
  fail "Open Spotify and sign in once before installing Glasswork, so it creates its settings."

path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
if ! command -v spicetify >/dev/null; then
  say "Glasswork needs Spicetify, which applies themes to Spotify."
  if command -v brew >/dev/null; then
    ask "Install it with Homebrew (brew install spicetify-cli)?" || [[ ! -t 0 ]] || fail "Spicetify is required."
    brew install spicetify-cli
  else
    ask "Install it with Spicetify's installer from github.com/spicetify?" || [[ ! -t 0 ]] || fail "Spicetify is required."
    curl -fsSL https://raw.githubusercontent.com/spicetify/cli/main/install.sh | sh
  fi
  command -v spicetify >/dev/null || fail "Spicetify didn't install. See https://spicetify.app/docs/getting-started"
fi

say "Linking the theme into Spicetify"
themes="$HOME/.config/spicetify/Themes"
mkdir -p "$themes"
[[ -L "$themes/Glasswork" ]] || rm -rf "$themes/Glasswork"
ln -sfn "$here/theme" "$themes/Glasswork"
spicetify config current_theme Glasswork color_scheme Base inject_theme_js 1 inject_css 1 replace_colors 1 >/dev/null

if [[ -z $want_updates ]]; then
  print -P "\n%BAutomatic updates%b (recommended)"
  print "A background job checks GitHub for a new Glasswork release twice a day and installs it. Spotify isn't"
  print "restarted; the update loads the next time you open it. Settings > Theme shows which version you have."
  ask_yes "Keep Glasswork up to date automatically?" && want_updates=yes || want_updates=no
fi
if [[ $want_updates == yes ]]; then
  say "Turning on automatic updates"
  zsh "$here/update.sh" --enable >/dev/null
else
  zsh "$here/update.sh" --disable >/dev/null
fi

say "Applying the theme (Spotify restarts)"
spicetify backup apply 2>/dev/null || spicetify apply 2>/dev/null || spicetify restore backup apply

# The extras all run through Glasswork Helper, so it's offered first and the others only with it.
# Each one can be changed later in Spotify's Settings > Theme.
helper_post() { curl -fsS -X POST -H "Origin: https://xpui.app.spotify.com" "http://127.0.0.1:47391/$1" >/dev/null; }
if [[ -z $want_helper ]]; then
  print -P "\n%BGlasswork Helper%b (recommended)"
  print "A small background app that starts at login and stays out of the menu bar. It:"
  print "  - lets Appearance > Automatic follow macOS light and dark mode"
  print "  - puts Glasswork back automatically after Spotify updates itself (otherwise you run 'spicetify backup apply')"
  print "  - makes the two options below possible"
  print "macOS may ask you to allow it to modify apps, because Spotify's updates replace the app."
  [[ -d "$here/helper/Glasswork Helper.app" ]] || print "Needs the Xcode Command Line Tools (xcode-select --install)."
  ask "Install Glasswork Helper?" && want_helper=yes || want_helper=no
fi
if [[ $want_helper == yes ]]; then
  if [[ -d "$here/helper/Glasswork Helper.app" ]] || xcode-select -p >/dev/null 2>&1; then
    say "Installing Glasswork Helper"
    "$here/helper/install.sh"
  else
    print -P "%F{yellow}Skipped Glasswork Helper:%f run xcode-select --install, then ./install.sh again."
    want_helper=no
  fi
fi

if [[ $want_helper == yes ]]; then
  if [[ -z $want_icon ]]; then
    print -P "\n%BApp icon%b"
    print "Replaces Spotify's icon in the Dock and Finder with Glasswork's, which has light and dark versions."
    print "Spotify's own icon is saved, and turning the option off puts it back."
    ask "Use Glasswork's app icon?" && want_icon=yes || want_icon=no
  fi
  if [[ $want_icon == yes ]]; then
    say "Installing the app icon"
    helper_post icon/on || print -P "%F{yellow}Couldn't reach Glasswork Helper;%f turn on Settings > Theme > App icon instead."
  fi

  if [[ -z $want_window ]]; then
    print -P "\n%BWindow frame follows light and dark mode%b"
    print "Spotify always draws its window frame and traffic-light buttons dark, even in light mode."
    print "Glasswork Helper can rename one setting inside the Spotify app so they follow macOS's light and dark"
    print "mode, like other apps. To do that:"
    print "  - Spotify quits and reopens."
    print "  - The Spotify app is edited, then signed again on this Mac, because macOS won't open an edited app"
    print "    otherwise. No developer account or tools are needed."
    print "  - macOS may ask you to allow Glasswork Helper to modify apps, and Spotify may ask once for your"
    print "    Mac password to use its keychain: click Always Allow."
    print "After Spotify updates, Glasswork Helper makes the change again. Turning the option off undoes it."
    ask "Let the window frame follow light and dark mode?" && want_window=yes || want_window=no
  fi
  if [[ $want_window == yes ]]; then
    say "Letting the window frame follow light and dark mode (Spotify quits and reopens)"
    helper_post window/on || print -P "%F{yellow}Couldn't reach Glasswork Helper;%f turn on Settings > Theme > Window frame follows light and dark mode instead."
  fi
fi

print
say "Done. In Spotify, open Settings > Theme to choose the Mac or Spotify style and change any of these options."
if [[ $want_updates == yes ]]; then
  print "Glasswork updates itself. To turn that off, run: zsh \"$here/update.sh\" --disable"
else
  print "To update later, run: zsh \"$here/update.sh\" (add --enable to update automatically)"
fi
