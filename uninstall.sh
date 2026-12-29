#!/bin/zsh
# Removes Glasswork and returns Spotify to stock: the helper, the icon, the theme, and Spicetify's changes.
# Spicetify itself stays installed; remove it with `brew uninstall spicetify-cli` or `rm -rf ~/.spicetify`.
set -euo pipefail
here=${0:A:h}
spotify=/Applications/Spotify.app
support="$HOME/Library/Application Support/Glasswork"
path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)

"$here/helper/install.sh" uninstall
launchctl bootout "gui/$(id -u)/local.spicetify.glasswork.update" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.spicetify.glasswork.update.plist"
"$here/icon/install.sh" restore

# The window frame option renames one switch in Spotify's binary; rename it back and sign the app again.
binary="$spotify/Contents/MacOS/Spotify"
if LC_ALL=C grep -q "duo-nodark-mode" "$binary"; then
  osascript -e 'quit app "Spotify"' 2>/dev/null || true
  LC_ALL=C perl -0777 -pi -e 's/duo-nodark-mode\0/force-dark-mode\0/' "$binary"
  identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/ { print $2; exit }')
  codesign --force --sign "${identity:--}" "$spotify"
fi
rm -rf "$support/original-binary"

if command -v spicetify >/dev/null; then
  spicetify restore || true
  [[ $(spicetify config current_theme 2>/dev/null) == Glasswork ]] && spicetify config current_theme "" >/dev/null
fi
themes="$HOME/.config/spicetify/Themes"
[[ -L "$themes/Glasswork" ]] && rm "$themes/Glasswork"

# An install from a release lives in Application Support; a clone of the repository is left alone.
[[ $here == "$support/app" ]] && rm -rf "$here"

echo "Glasswork is removed. Spotify is back to its own look."
echo "For a copy of Spotify with Apple's original signature, reinstall it from https://www.spotify.com/download"
