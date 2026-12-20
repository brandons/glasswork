#!/bin/zsh
# Builds "Duo Appearance.app" (a background helper) and runs it at login.
# It serves the system appearance to the theme and restores the theme and icon after Spotify updates.
# Usage: install.sh            install or update
#        install.sh uninstall  remove the helper
set -euo pipefail
here=${0:A:h}
app="$HOME/Applications/Duo Appearance.app"
label="local.spicetify.duo"
plist="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true

if [[ "${1:-}" == "uninstall" ]]; then
  rm -rf "$app" "$plist"
  echo "Duo helper removed."
  exit 0
fi

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$HOME/Library/LaunchAgents"
swiftc -O "$here/DuoAppearance.swift" -o "$app/Contents/MacOS/duo-appearance"

# The icon the helper restores after Spotify updates, only when icon/install.sh has put it in place.
if [[ -f "$HOME/Library/Application Support/Duo/original-icon/Assets.car" ]] && xcrun -f actool >/dev/null 2>&1; then
  icon=$(mktemp -d)
  xcrun actool "$here/../icon/AppIcon.icon" --compile "$icon" --platform macosx --minimum-deployment-target 11.0 \
    --app-icon AppIcon --output-partial-info-plist "$icon/partial.plist" >/dev/null
  mkdir -p "$app/Contents/Resources"
  cp "$icon/Assets.car" "$app/Contents/Resources/SpotifyAssets.car"
  cp "$icon/AppIcon.icns" "$app/Contents/Resources/SpotifyIcon.icns"
  rm -rf "$icon"
fi

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$label</string>
  <key>CFBundleName</key><string>Duo Appearance</string>
  <key>CFBundleExecutable</key><string>duo-appearance</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
# A real identity keeps the App Management grant across rebuilds; ad-hoc signatures lose it each time.
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/ { print $2; exit }')
codesign --force --sign "${identity:--}" "$app"

cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$app/Contents/MacOS/duo-appearance</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "gui/$(id -u)" "$plist"
sleep 1
echo "Duo helper running; system appearance: $(curl -s http://127.0.0.1:47391/mode)"
