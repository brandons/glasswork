#!/bin/zsh
# Replaces Spotify's app icon with Glasswork's (light and dark variants).
# Usage: install.sh            install (backs up the original once)
#        install.sh restore    put Spotify's original icon back
# A Spotify update restores the stock icon; run this again afterwards.
set -euo pipefail
here=${0:A:h}
res=/Applications/Spotify.app/Contents/Resources
backup="$HOME/Library/Application Support/Glasswork/original-icon"

if [[ "${1:-}" == "restore" ]]; then
  [[ -f "$backup/Assets.car" ]] || { echo "No saved Spotify icon to restore."; exit 0; }
  cp "$backup/Assets.car" "$backup/AppIcon.icns" "$res/"
  rm -rf "$backup"
else
  [[ -f "$backup/Assets.car" ]] || { mkdir -p "$backup"; cp -p "$res/Assets.car" "$res/AppIcon.icns" "$backup/"; }
  cp "$here/compiled/Assets.car" "$here/compiled/AppIcon.icns" "$res/"
fi
touch /Applications/Spotify.app
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Spotify.app
rm -rf "$(getconf DARWIN_USER_CACHE_DIR)com.apple.dock.iconcache"
killall Dock
# Only resources change, so Spotify isn't signed again: it opens with them as it does with Spicetify's changes.
