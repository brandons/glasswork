#!/bin/zsh
# Updates Glasswork to the latest release and applies it. Reinstalls Glasswork Helper when it is installed.
# In a clone of the repository, it pulls instead.
set -euo pipefail
repo=${GLASSWORK_REPO:-brandons/glasswork}
here=${0:A:h}
path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
if [[ -d $here/.git ]]; then
  git -C "$here" pull --ff-only
else
  print -P "%B==>%b Downloading the latest Glasswork"
  tmp=$(mktemp -d)
  curl -fsSL "${GLASSWORK_DOWNLOAD:-https://github.com/$repo/releases/latest/download/glasswork.tar.gz}" | tar -xz -C "$tmp"
  rm -rf "$here"
  mv "$tmp/glasswork" "$here"
  rm -rf "$tmp"
fi
spicetify refresh
[[ -d "$HOME/Applications/Glasswork Helper.app" ]] && "$here/helper/install.sh"
echo "Glasswork is up to date. Quit and reopen Spotify to load it."
