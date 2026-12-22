#!/bin/zsh
# Checks everything a release depends on, the same way on a Mac and in CI (.github/workflows):
# syntax of the theme and scripts, the helper build, the release package, and install and update from
# that package in a throwaway home folder with a stand-in Spicetify and Spotify.
# Usage: tools/check.sh              checks the last commit's package
#        tools/check.sh --worktree   includes uncommitted changes
set -euo pipefail
root=${0:A:h:h}
step() { print -P "%B==>%b $*"; }

step "Syntax"
node --check "$root/theme/theme.js"
for script in "$root"/{install,update,uninstall}.sh "$root"/helper/{install,build,bundle}.sh "$root"/icon/{install,build}.sh "$root"/tools/*.sh; do
  zsh -n "$script"
done

step "Glasswork Helper (Apple Silicon and Intel)"
"$root/helper/build.sh"
[[ $(lipo -archs "$root/helper/glasswork-helper") == *arm64* && $(lipo -archs "$root/helper/glasswork-helper") == *x86_64* ]]

step "Release package"
"$root/tools/package.sh" "$@"
contents=$(tar -tzf "$root/dist/glasswork.tar.gz")
for need in install.sh update.sh uninstall.sh install.ps1 uninstall.ps1 theme/user.css theme/theme.js theme/color.ini \
  helper/install.sh "helper/Glasswork Helper.app/Contents/MacOS/glasswork-helper" "helper/Glasswork Helper.app/Contents/Info.plist" \
  icon/install.sh icon/compiled/Assets.car icon/compiled/AppIcon.icns; do
  grep -qx "glasswork/$need" <<<"$contents" || { echo "The package is missing $need." >&2; exit 1; }
done
if grep -q "^glasswork/tools/" <<<"$contents"; then echo "The package includes tools/." >&2; exit 1; fi
unpacked=$(mktemp -d)
tar -xzf "$root/dist/glasswork.tar.gz" -C "$unpacked"
helper_app="$unpacked/glasswork/helper/Glasswork Helper.app"
codesign --verify --strict --deep "$helper_app"
[[ $(lipo -archs "$helper_app/Contents/MacOS/glasswork-helper") == *arm64*x86_64* || $(lipo -archs "$helper_app/Contents/MacOS/glasswork-helper") == *x86_64*arm64* ]]
# Releases must carry an app that Gatekeeper accepts as it is: Developer ID, notarized, ticket stapled.
if [[ -n ${GLASSWORK_REQUIRE_NOTARIZED:-} ]]; then
  codesign -dvv "$helper_app" 2>&1 | grep -q "Authority=Developer ID Application" || { echo "Glasswork Helper isn't signed with Developer ID." >&2; exit 1; }
  xcrun stapler validate "$helper_app"
  spctl --assess --type execute -vv "$helper_app"
fi
rm -rf "$unpacked"

step "Install and update from the package"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
home=$sandbox/home
mkdir -p "$home/.spicetify" "$home/Library/Application Support/Spotify" "$sandbox/Spotify.app"
print '#!/bin/sh\necho "$*" >> "$HOME/spicetify.log"' > "$home/.spicetify/spicetify"
chmod +x "$home/.spicetify/spicetify"
export HOME=$home GLASSWORK_SPOTIFY=$sandbox/Spotify.app GLASSWORK_DOWNLOAD="file://$root/dist/glasswork.tar.gz"
app="$home/Library/Application Support/Glasswork/app"
# As the README's one-line install runs it: the script on standard input, with no folder of its own.
(cd "$sandbox" && zsh -s -- --theme-only <"$root/install.sh" >/dev/null)
link="$home/.config/spicetify/Themes/Glasswork" want="$app/theme"
[[ ${link:A} == ${want:A} ]] || { echo "The theme isn't linked: ${link:A} is not ${want:A}." >&2; exit 1; }
grep -q "config current_theme Glasswork" "$home/spicetify.log"
grep -q "backup apply" "$home/spicetify.log"
touch "$app/left-over"
zsh "$app/update.sh" >/dev/null
[[ ! -e "$app/left-over" && -f "$app/theme/theme.js" ]] || { echo "Update didn't replace the install." >&2; exit 1; }
grep -q "^refresh" "$home/spicetify.log"

step "All checks passed"
