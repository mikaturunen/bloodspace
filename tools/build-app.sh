#!/bin/sh
# Builds Bloodspace.app, the `bloodspace` client and its shell completion into build/. Never starts the app.
usage='Usage: tools/build-app.sh [--version X] [--out DIR] [--sign IDENTITY]

  --version X      version to show, such as 0.1.0 (default 0.0.0-SNAPSHOT)
  --out DIR        where to put the result (default build/)
  --sign IDENTITY  certificate in your keychain to sign with (default: ad-hoc). With a certificate
                   macOS can keep the Accessibility permission when the app is rebuilt.'
blood=$HOME/.blood/bin/blood
# The system's own tools, whatever the user has installed.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset CDPATH GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

die() { printf 'build-app: %s\n' "$*" >&2; exit 1; }

version=0.0.0-SNAPSHOT out='' identity=-
while [ $# -gt 0 ]; do
  case $1 in
    -h | --help) echo "$usage"; exit ;;
    --version | --out | --sign) [ -n "${2-}" ] || die "$1 needs a value" ;;
    *) die "unknown option '$1'
$usage" ;;
  esac
  case $1 in --version) version=$2 ;; --out) out=$2 ;; --sign) identity=$2 ;; esac
  shift 2
done
printf '%s' "$version" | grep -qE '^[0-9]+(\.[0-9]+){0,2}(-[A-Za-z0-9.]+)?$' ||
  die "'$version' isn't a version such as 1.2.3 or 1.2.3-beta"

root=$(cd "$(dirname "$0")/.." && pwd -P) || exit 1

# Not `uname -m`: under Rosetta that says x86_64 on Apple Silicon too.
{ [ "$(uname -s)" = Darwin ] && [ "$(sysctl -in hw.optional.arm64)" = 1 ]; } ||
  die "Bloodspace runs only on macOS on Apple Silicon"
{ xcode-select -p && xcrun --find clang; } >/dev/null 2>&1 ||
  die "the Xcode command line tools are missing. Install them with: xcode-select --install"
pinned=$(sed -n 's/.*toolchain: "\([^"]*\)".*/\1/p' "$root/workspace.blood")
[ -x "$blood" ] || die "the Blood compiler is missing at $blood. Install version $pinned: https://github.com/anomalyco/blood"
# In the workspace, because the compiler picks its version there.
found=$(cd "$root" && "$blood" --version 2>&1 | sed -n 's/^blood \([^ ]*\).*/\1/p')
[ "$found" = "$pinned" ] ||
  die "Blood $pinned is needed, but '$blood --version' says '${found:-nothing}'. Install it with: blood toolchain install $pinned"
hash=$(git -C "$root" rev-parse HEAD 2>/dev/null) || die "$root must be a git checkout with a commit"
[ -z "$(git -C "$root" status --porcelain)" ] || hash=$hash-dirty

[ -n "$out" ] || out=$root/build
{ mkdir -p "$out" && out=$(cd "$out" && pwd -P); } || die "can't create the output folder"
# The result replaces folders such as bin/, so the folder must be ours.
marker=.bloodspace-build
[ -e "$out/$marker" ] || [ -z "$(ls -A "$out")" ] || die "$out isn't empty and isn't an earlier build"
touch "$out/$marker" || exit 1
tmp=$(mktemp -d) || exit 1
# Next to its target, so that moving it there is a rename.
stage=$(mktemp -d "$out/.stage.XXXXXX") || exit 1
trap 'rm -rf "$tmp" "$stage"' EXIT
trap 'exit 1' HUP INT TERM

src=$tmp/src
mkdir "$src"
(
  cd "$root" || exit 1
  # Without files that are deleted but still in the index.
  git ls-files -co --exclude-standard | while IFS= read -r f; do [ ! -f "$f" ] || printf '%s\n' "$f"; done >"$tmp/files"
  tar -cf - -T "$tmp/files"
) | tar -xf - -C "$src" || die "can't copy the sources"

sed -i '' -e "s/^pub const VERSION: str = .*/pub const VERSION: str = \"$version\"/" \
  -e "s/^pub const GIT_HASH: str = .*/pub const GIT_HASH: str = \"$hash\"/" "$src/common/version.blood"

# Shows the output of a command only if it fails.
quietly() {
  "$@" >"$tmp/log" 2>&1 || { cat "$tmp/log" >&2; die "this step failed: $*"; }
}
compile() { quietly xcrun clang -fobjc-arc -O2 -Wall -Wextra -Werror -mmacosx-version-min=15.0 "$@"; }

cd "$src" || exit 1
grep -q '"bs_core_run"' app/core.blood || die "app/core.blood doesn't export bs_core_run yet"
echo "Building the client"
quietly "$blood" --db "$tmp/store" build cli.main -o "$tmp/bloodspace"
echo "Building the core"
quietly "$blood" --db "$tmp/store" build app --emit staticlib -o "$tmp/libcore.a"
# The archive also has the Objective-C files of `mac`.
test_code=$(nm "$tmp/libcore.a" 2>/dev/null | grep -oE '_bs_test_[a-z_]+|Fake(Ctl|Mac|State|Window)|server_fake' | sort -u)
[ -z "$test_code" ] || die "test code would get into the app:
$test_code"

echo "Building the app"
app=$stage/Bloodspace.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/bin" "$stage/completion"
compile -Imac app/main.m "$tmp/libcore.a" -ObjC -Wl,-dead_strip -o "$app/Contents/MacOS/Bloodspace"
compile tools/login-item.m -framework Foundation -framework ServiceManagement -o "$app/Contents/MacOS/remove-login-item"
cp LICENSE "$app/Contents/Resources/LICENSE"
plist=$app/Contents/Info.plist
cp app/Info.plist "$plist"
quietly plutil -replace CFBundleShortVersionString -string "$version" "$plist"
# macOS wants plain numbers in this one.
quietly plutil -replace CFBundleVersion -string "${version%%-*}" "$plist"
quietly plutil -replace BloodspaceGitHash -string "$hash" "$plist"
quietly plutil -lint "$plist"

cp "$tmp/bloodspace" "$stage/bin/bloodspace"
quietly /usr/bin/python3 -I tools/completion/generate.py "$stage/bin/bloodspace" "$stage/completion"

echo "Signing"
# Inside out. For macOS the helper is the app only with the app's identifier.
quietly codesign --force --sign "$identity" --identifier bloodspace "$app/Contents/MacOS/remove-login-item"
quietly codesign --force --sign "$identity" --identifier bloodspace "$app"
quietly codesign --force --sign "$identity" --identifier bloodspace-cli "$stage/bin/bloodspace"
quietly codesign --verify --strict --deep "$app"
quietly codesign --verify --strict "$stage/bin/bloodspace"

# The substitution above does nothing if a line looks different one day.
BLOODSPACE_SOCKET=/nonexistent/socket "$stage/bin/bloodspace" --version 2>/dev/null | grep -qF "version: $version $hash" ||
  die "the client doesn't show version $version $hash"

for part in Bloodspace.app bin completion; do
  rm -rf "${out:?}/$part"
  # `mv` would move it into a folder that is still there.
  { [ ! -e "$out/$part" ] && mv "$stage/$part" "$out/$part"; } || die "can't replace $out/$part"
done
echo "Built $version ($hash) in $out"
