#!/bin/zsh
# Packages a release: everything an install needs, with Glasswork Helper already built, as dist/glasswork.tar.gz.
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
cp "$root/helper/glasswork-helper" "$stage/glasswork/helper/"
mkdir -p "$root/dist"
tar -czf "$root/dist/glasswork.tar.gz" -C "$stage" glasswork
rm -rf "$stage"
echo "Packaged $root/dist/glasswork.tar.gz"
