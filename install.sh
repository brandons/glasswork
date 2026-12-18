#!/bin/zsh
# Links the theme into Spicetify, applies it, and installs the appearance helper.
set -euo pipefail
here=${0:A:h}
themes="$HOME/.config/spicetify/Themes"
mkdir -p "$themes"
[[ -L "$themes/Duo" ]] || rm -rf "$themes/Duo"
ln -sfn "$here/theme" "$themes/Duo"
spicetify config current_theme Duo color_scheme Base inject_theme_js 1
spicetify backup apply 2>/dev/null || spicetify apply
"$here/helper/install.sh"
