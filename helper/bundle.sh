#!/bin/zsh
# Puts "Glasswork Helper.app" together from the built program (helper/build.sh) and the compiled icon, and signs it.
# Usage: bundle.sh <folder to put the app in> [signing identity]
# A Developer ID identity adds the hardened runtime and a secure timestamp, which notarization needs. With no identity
# it uses the first Developer ID or Apple Development identity in the keychain, or signs ad hoc if there is none.
set -euo pipefail
here=${0:A:h}
dest=$1 identity=${2:-}
app="$dest/Glasswork Helper.app"
[[ -x "$here/glasswork-helper" ]] || { echo "Run helper/build.sh first." >&2; exit 1; }
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$here/glasswork-helper" "$app/Contents/MacOS/glasswork-helper"
# Glasswork's app icon, which the helper puts on Spotify when Settings > Theme > App icon is on.
cp "$here/../icon/compiled/Assets.car" "$app/Contents/Resources/SpotifyAssets.car"
cp "$here/../icon/compiled/AppIcon.icns" "$app/Contents/Resources/SpotifyIcon.icns"
version=${GLASSWORK_VERSION:-0}
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.spicetify.glasswork</string>
  <key>CFBundleName</key><string>Glasswork Helper</string>
  <key>CFBundleExecutable</key><string>glasswork-helper</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${version#v}</string>
  <key>CFBundleVersion</key><string>${version#v}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
if [[ -z $identity ]]; then
  identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/ { print $2; exit }')
fi
if [[ $identity == "Developer ID Application"* ]]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
else
  codesign --force --sign "${identity:--}" "$app"
fi
echo "Built $app, signed by ${identity:-an ad hoc signature}."
