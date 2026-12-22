#!/bin/zsh
# Notarizes a signed app with Apple and staples the ticket to it, so Gatekeeper accepts it offline.
# Usage: tools/notarize.sh <app>
# Needs an App Store Connect API key: GLASSWORK_NOTARY_KEY (the .p8 file's path), GLASSWORK_NOTARY_KEY_ID and
# GLASSWORK_NOTARY_ISSUER.
set -euo pipefail
app=$1
zip=$(mktemp -d)/app.zip
ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --key "$GLASSWORK_NOTARY_KEY" --key-id "$GLASSWORK_NOTARY_KEY_ID" \
  --issuer "$GLASSWORK_NOTARY_ISSUER" --wait --timeout 30m
xcrun stapler staple "$app"
rm -rf "${zip:h}"
