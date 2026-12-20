#!/bin/zsh
# Builds the Duo Appearance program for Apple Silicon and Intel Macs into helper/duo-appearance.
# The release workflow runs this; installs from a release copy the result and need no developer tools.
set -euo pipefail
here=${0:A:h}
out=$(mktemp -d)
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13" "$here/DuoAppearance.swift" -o "$out/$arch"
done
lipo -create "$out/arm64" "$out/x86_64" -output "$here/duo-appearance"
rm -rf "$out"
echo "Built $here/duo-appearance ($(lipo -archs "$here/duo-appearance"))."
