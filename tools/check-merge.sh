#!/bin/sh
# Checks that this branch still typechecks once it is merged with another one (default: main).
# Two branches can each be fine and still define the same name. Run it before handing a branch over.
# Only looks at commits, and changes neither branch.
set -eu
other=${1:-main}
root=$(git rev-parse --show-toplevel)
cd "$root"
export PATH="$HOME/.blood/bin:$PATH"
git rev-parse --verify --quiet "$other^{commit}" >/dev/null || {
    echo "check-merge: there is no branch or commit '$other'" >&2
    exit 2
}
if ! tree=$(git merge-tree --write-tree --name-only "$other" HEAD); then
    echo "check-merge: conflicts with '$other'. Merge it into this branch and resolve them:" >&2
    echo "$tree" | sed 1d >&2
    exit 1
fi
dir=$(mktemp -d "${TMPDIR:-/tmp}/bloodspace-merge.XXXXXX")
trap 'rm -rf "$dir"' EXIT
git archive "$tree" | tar -x -C "$dir"
cd "$dir"
if ! blood check; then
    echo "check-merge: '$other' and this branch don't typecheck together." >&2
    echo "Merge '$other' into this branch, then rename or remove what is defined twice." >&2
    exit 1
fi
echo "check-merge: ok with '$other'"
