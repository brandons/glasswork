#!/bin/zsh
# Installs "Glasswork Helper.app" (a background helper) and runs it at login.
# It serves the system appearance to the theme and restores the theme and icon after Spotify updates.
# Usage: install.sh            install or update
#        install.sh uninstall  remove the helper
set -euo pipefail
here=${0:A:h}
app="$HOME/Applications/Glasswork Helper.app"
label="local.spicetify.glasswork"
plist="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true

if [[ "${1:-}" == "uninstall" ]]; then
  rm -rf "$app" "$plist"
  echo "Glasswork helper removed."
  exit 0
fi

rm -rf "$app"
mkdir -p "${app:h}" "$HOME/Library/LaunchAgents"
# Releases include the app already built, signed with Developer ID and notarized, so it's copied as it is. A clone of
# the repository builds it here and signs it with the developer identity in the keychain, if there is one.
if [[ -d "$here/Glasswork Helper.app" ]]; then
  ditto "$here/Glasswork Helper.app" "$app"
else
  [[ -x "$here/glasswork-helper" ]] || "$here/build.sh"
  "$here/bundle.sh" "${app:h}"
fi

cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$app/Contents/MacOS/glasswork-helper</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "gui/$(id -u)" "$plist"
sleep 1
echo "Glasswork helper running; system appearance: $(curl -s http://127.0.0.1:47391/mode)"
