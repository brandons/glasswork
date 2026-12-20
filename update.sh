#!/bin/zsh
# Pulls the latest Duo and applies it. Rebuilds Duo Appearance when it is installed.
set -euo pipefail
here=${0:A:h}
path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
git -C "$here" pull --ff-only
spicetify refresh
[[ -d "$HOME/Applications/Duo Appearance.app" ]] && "$here/helper/install.sh"
echo "Duo is up to date. Quit and reopen Spotify to load it."
