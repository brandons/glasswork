#!/bin/zsh
# Updates Duo to the latest release and applies it. Reinstalls Duo Appearance when it is installed.
# In a clone of the repository, it pulls instead.
set -euo pipefail
repo=${DUO_REPO:-brandons/duo}
here=${0:A:h}
path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
if [[ -d $here/.git ]]; then
  git -C "$here" pull --ff-only
else
  print -P "%B==>%b Downloading the latest Duo"
  tmp=$(mktemp -d)
  curl -fsSL "${DUO_DOWNLOAD:-https://github.com/$repo/releases/latest/download/duo.tar.gz}" | tar -xz -C "$tmp"
  rm -rf "$here"
  mv "$tmp/duo" "$here"
  rm -rf "$tmp"
fi
spicetify refresh
[[ -d "$HOME/Applications/Duo Appearance.app" ]] && "$here/helper/install.sh"
echo "Duo is up to date. Quit and reopen Spotify to load it."
