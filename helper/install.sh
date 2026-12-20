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
mkdir -p "$app/Contents/MacOS" "$HOME/Library/LaunchAgents"
# Releases include the program already built (helper/build.sh); a clone of the repository compiles it here.
if [[ -x "$here/glasswork-helper" ]]; then
  cp "$here/glasswork-helper" "$app/Contents/MacOS/glasswork-helper"
else
  swiftc -O "$here/GlassworkHelper.swift" -o "$app/Contents/MacOS/glasswork-helper"
fi

# Glasswork's app icon, which the helper installs when Settings > Theme > App icon is on. It's compiled ahead of
# time (icon/build.sh), so no Xcode is needed here.
mkdir -p "$app/Contents/Resources"
cp "$here/../icon/compiled/Assets.car" "$app/Contents/Resources/SpotifyAssets.car"
cp "$here/../icon/compiled/AppIcon.icns" "$app/Contents/Resources/SpotifyIcon.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$label</string>
  <key>CFBundleName</key><string>Glasswork Helper</string>
  <key>CFBundleExecutable</key><string>glasswork-helper</string>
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
