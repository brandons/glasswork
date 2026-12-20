#!/bin/zsh
# Compiles AppIcon.icon into icon/compiled (Assets.car and AppIcon.icns), which installs copy as they are.
# Only needed after changing the icon; needs Xcode 26 or later (actool).
set -euo pipefail
here=${0:A:h}
out=$(mktemp -d)
xcrun actool "$here/AppIcon.icon" --compile "$out" --platform macosx --minimum-deployment-target 11.0 \
  --app-icon AppIcon --output-partial-info-plist "$out/partial.plist" >/dev/null
mkdir -p "$here/compiled"
cp "$out/Assets.car" "$out/AppIcon.icns" "$here/compiled/"
rm -rf "$out"
echo "Compiled the icon into $here/compiled."
