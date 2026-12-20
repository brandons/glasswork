#!/bin/zsh
# Installs Duo: Spicetify (if needed), the theme, and optionally the helper and the app icon.
# Usage: ./install.sh                 asks about the optional parts
#        ./install.sh --helper --icon installs everything without asking
#        ./install.sh --theme-only    theme only, no questions
set -euo pipefail
here=${0:A:h}
spotify=/Applications/Spotify.app
want_helper="" want_icon=""
for arg in "$@"; do
  case $arg in
    --helper) want_helper=yes ;;
    --icon) want_icon=yes ;;
    --theme-only) want_helper=no want_icon=no ;;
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

[[ $(uname) == Darwin ]] || fail "Duo is a theme for Spotify on macOS."
[[ -d $spotify ]] || fail "Spotify isn't in /Applications. Install it from https://www.spotify.com/download and open it once."
[[ -d "$HOME/Library/Application Support/Spotify" ]] ||
  fail "Open Spotify and sign in once before installing Duo, so it creates its settings."

path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
if ! command -v spicetify >/dev/null; then
  say "Duo needs Spicetify, which applies themes to Spotify."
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
[[ -L "$themes/Duo" ]] || rm -rf "$themes/Duo"
ln -sfn "$here/theme" "$themes/Duo"
spicetify config current_theme Duo color_scheme Base inject_theme_js 1 inject_css 1 replace_colors 1 >/dev/null

say "Applying the theme (Spotify restarts)"
spicetify backup apply 2>/dev/null || spicetify apply 2>/dev/null || spicetify restore backup apply

# The icon goes first, so the helper build includes it and puts it back after Spotify updates.
if [[ -z $want_icon ]]; then
  print "\nOptional: Duo's app icon, with light and dark variants. It replaces the icon inside Spotify.app."
  print "Needs Xcode 26 or later."
  ask "Install the app icon?" && want_icon=yes || want_icon=no
fi
if [[ $want_icon == yes ]]; then
  if xcrun -f actool >/dev/null 2>&1; then
    say "Installing the app icon"
    "$here/icon/install.sh"
  else
    print -P "%F{yellow}Skipped the icon:%f it needs Xcode (actool). Install Xcode, then run icon/install.sh."
  fi
fi

if [[ -z $want_helper ]]; then
  print "\nOptional: Duo Appearance, a small background app that:"
  print "  - lets Appearance > Automatic follow macOS light and dark mode"
  print "  - reapplies the theme (and icon) automatically after Spotify updates itself"
  print "It starts at login. It never edits Spotify's program or signs it again unless you turn on"
  print "Settings > Theme > Light window frame, which explains each step before it runs."
  print "Needs the Xcode Command Line Tools (xcode-select --install)."
  ask "Install Duo Appearance?" && want_helper=yes || want_helper=no
fi
if [[ $want_helper == yes ]]; then
  if command -v swiftc >/dev/null; then
    say "Installing Duo Appearance"
    "$here/helper/install.sh"
  else
    print -P "%F{yellow}Skipped Duo Appearance:%f run xcode-select --install, then helper/install.sh."
  fi
fi

print
say "Done. In Spotify, open Settings > Theme to pick a preset and adjust each option."
print "Keep this folder where it is: Spicetify loads the theme from it. To update later, run ./update.sh."
