#!/bin/zsh
# Packages a release: everything an install needs, with Glasswork Helper.app already built and signed, as
# dist/glasswork.tar.gz. In the release workflow the app is signed with Developer ID (GLASSWORK_SIGN_IDENTITY) and
# notarized (tools/notarize.sh, when GLASSWORK_NOTARY_KEY is set); otherwise it's signed with whatever identity
# this Mac has, or ad hoc.
# Usage: tools/package.sh              packages the last commit (what a tagged release contains)
#        tools/package.sh --worktree   packages the working tree, uncommitted changes included, for testing
# Run helper/build.sh first.
set -euo pipefail
root=${0:A:h:h}
[[ -x "$root/helper/glasswork-helper" ]] || { echo "Run helper/build.sh first." >&2; exit 1; }
stage=$(mktemp -d)
tree=HEAD
if [[ ${1:-} == --worktree ]]; then
  index=$(mktemp)
  GIT_INDEX_FILE=$index git -C "$root" read-tree HEAD
  GIT_INDEX_FILE=$index git -C "$root" add -A
  tree=$(GIT_INDEX_FILE=$index git -C "$root" write-tree)
  rm -f "$index"
fi
git -C "$root" archive --format=tar --prefix=glasswork/ "$tree" | tar -x -C "$stage"
# The release tag (GLASSWORK_VERSION, set by the release workflow) goes in VERSION, which the update scripts
# compare with the latest release, and in theme.js, which shows it in Settings > Theme.
version=${GLASSWORK_VERSION:-dev}
print -r -- "$version" > "$stage/glasswork/VERSION"
perl -pi -e "s/^  const VERSION = \"dev\";/  const VERSION = \"$version\";/" "$stage/glasswork/theme/theme.js"
grep -q "^  const VERSION = \"$version\";" "$stage/glasswork/theme/theme.js" || { echo "theme.js has no VERSION line to stamp." >&2; exit 1; }
"$root/helper/bundle.sh" "$stage/glasswork/helper" "${GLASSWORK_SIGN_IDENTITY:-}"
[[ -n ${GLASSWORK_NOTARY_KEY:-} ]] && "$root/tools/notarize.sh" "$stage/glasswork/helper/Glasswork Helper.app"
mkdir -p "$root/dist"
tar -czf "$root/dist/glasswork.tar.gz" -C "$stage" glasswork
rm -rf "$stage"
echo "Packaged $root/dist/glasswork.tar.gz"
