#!/bin/zsh
# Updates Glasswork to the latest release and applies it. Reinstalls Glasswork Helper when it is installed.
# In a clone of the repository, it pulls instead.
# Usage: update.sh             update now
#        update.sh --auto      update only if a newer release is out (what the background job runs)
#        update.sh --enable    turn on automatic updates: a background job checks twice a day
#        update.sh --disable   turn them off
set -euo pipefail
repo=${GLASSWORK_REPO:-brandons/glasswork}
here=${0:A:h}
label=local.spicetify.glasswork.update
plist="$HOME/Library/LaunchAgents/$label.plist"
path=("$HOME/.spicetify" /opt/homebrew/bin /usr/local/bin $path)
mode=${1:-}

# theme.js shows in Settings > Theme whether updates are automatic.
stamp() {
  local updates=manual
  [[ -f $plist ]] && updates=auto
  perl -pi -e "s/^  const UPDATES = \"\\w+\";/  const UPDATES = \"$updates\";/" "$here/theme/theme.js"
}
agent() { [[ -n ${GLASSWORK_NO_LAUNCHCTL:-} ]] || launchctl "$@" 2>/dev/null || true; }

case $mode in
  --enable)
    mkdir -p "${plist:h}" "$HOME/Library/Logs"
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/zsh</string><string>$here/update.sh</string><string>--auto</string></array>
  <key>RunAtLoad</key><true/>
  <key>StartInterval</key><integer>43200</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/Glasswork Update.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/Glasswork Update.log</string>
</dict>
</plist>
PLIST
    agent bootout "gui/$(id -u)/$label"
    agent bootstrap "gui/$(id -u)" "$plist"
    stamp
    spicetify refresh >/dev/null 2>&1 || true
    echo "Automatic updates are on. Glasswork checks for a new release twice a day."
    exit 0 ;;
  --disable)
    agent bootout "gui/$(id -u)/$label"
    rm -f "$plist"
    stamp
    spicetify refresh >/dev/null 2>&1 || true
    echo "Automatic updates are off. Run this script without options to update."
    exit 0 ;;
  --auto | "") ;;
  *) echo "Unknown option: $mode" >&2; exit 2 ;;
esac

if [[ -d $here/.git ]]; then
  [[ $mode == --auto ]] && exit 0
  git -C "$here" pull --ff-only
else
  download=${GLASSWORK_DOWNLOAD:-https://github.com/$repo/releases/latest/download/glasswork.tar.gz}
  if [[ $mode == --auto ]]; then
    # The latest release's tag, from where GitHub redirects /releases/latest.
    latest=${GLASSWORK_LATEST:-$(curl -fsSI "https://github.com/$repo/releases/latest" | awk -F/ 'tolower($0) ~ /^location:/ { print $NF }' | tr -d '\r')}
    [[ -n $latest && $latest != "$(cat "$here/VERSION" 2>/dev/null)" ]] || exit 0
    [[ -n ${GLASSWORK_DOWNLOAD:-} ]] || download="https://github.com/$repo/releases/download/$latest/glasswork.tar.gz"
    echo "$(date '+%Y-%m-%d %H:%M') Updating to Glasswork $latest"
  else
    print -P "%B==>%b Downloading the latest Glasswork"
  fi
  tmp=$(mktemp -d)
  curl -fsSL "$download" | tar -xz -C "$tmp"
  rm -rf "$here"
  mv "$tmp/glasswork" "$here"
  rm -rf "$tmp"
fi
stamp
spicetify refresh
[[ -d "$HOME/Applications/Glasswork Helper.app" ]] && "$here/helper/install.sh" >/dev/null
if [[ $mode == --auto ]]; then
  echo "Updated. It loads the next time Spotify opens."
else
  echo "Glasswork is up to date. Quit and reopen Spotify to load it."
fi
