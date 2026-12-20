#!/bin/zsh
# Packages a release: everything an install needs, with Duo Appearance already built, as dist/duo.tar.gz.
# Usage: tools/package.sh              packages the last commit (what a tagged release contains)
#        tools/package.sh --worktree   packages the working tree, uncommitted changes included, for testing
# Run helper/build.sh first.
set -euo pipefail
root=${0:A:h:h}
[[ -x "$root/helper/duo-appearance" ]] || { echo "Run helper/build.sh first." >&2; exit 1; }
stage=$(mktemp -d)
tree=HEAD
if [[ ${1:-} == --worktree ]]; then
  index=$(mktemp)
  GIT_INDEX_FILE=$index git -C "$root" read-tree HEAD
  GIT_INDEX_FILE=$index git -C "$root" add -A
  tree=$(GIT_INDEX_FILE=$index git -C "$root" write-tree)
  rm -f "$index"
fi
git -C "$root" archive --format=tar --prefix=duo/ "$tree" | tar -x -C "$stage"
cp "$root/helper/duo-appearance" "$stage/duo/helper/"
mkdir -p "$root/dist"
tar -czf "$root/dist/duo.tar.gz" -C "$stage" duo
rm -rf "$stage"
echo "Packaged $root/dist/duo.tar.gz"
