#!/bin/zsh
# Builds the Glasswork Helper program for Apple Silicon and Intel Macs into helper/glasswork-helper.
# The release workflow runs this; installs from a release copy the result and need no developer tools.
set -euo pipefail
here=${0:A:h}
out=$(mktemp -d)
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13" "$here/GlassworkHelper.swift" -o "$out/$arch"
done
lipo -create "$out/arm64" "$out/x86_64" -output "$here/glasswork-helper"
rm -rf "$out"
echo "Built $here/glasswork-helper ($(lipo -archs "$here/glasswork-helper"))."
