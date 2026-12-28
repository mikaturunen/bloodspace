#!/bin/sh
# Builds Bloodspace.app, the `bloodspace` client and its shell completion into build/. Never starts the app.
usage='Usage: tools/build-app.sh [--version X] [--out DIR] [--sign IDENTITY]

  --version X      version to show, such as 0.1.0 (default: the tag of this commit, such as
                   v0.1.0, else 0.0.0-SNAPSHOT)
  --out DIR        where to put the result (default build/)
  --sign IDENTITY  certificate in your keychain to sign with (default: ad-hoc). With a certificate
                   macOS can keep the Accessibility permission when the app is rebuilt.'
blood=$HOME/.blood/bin/blood
# The system's own tools, whatever the user has installed.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset CDPATH GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

die() { printf 'build-app: %s\n' "$*" >&2; exit 1; }

version='' out='' identity=-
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
root=$(cd "$(dirname "$0")/.." && pwd -P) || exit 1
if [ -z "$version" ]; then
  tag=$(git -C "$root" describe --tags --exact-match --match 'v[0-9]*' 2>/dev/null)
  [ -z "$tag" ] || [ -n "$(git -C "$root" status --porcelain)" ] || version=${tag#v}
  version=${version:-0.0.0-SNAPSHOT}
fi
printf '%s' "$version" | grep -qE '^[0-9]+(\.[0-9]+){0,2}(-[A-Za-z0-9.]+)?$' ||
  die "'$version' isn't a version such as 1.2.3 or 1.2.3-beta"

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
build() { quietly "$blood" --db "$tmp/store" build "$@"; }

cd "$src" || exit 1
echo "Building the client"
build cli.main -o "$tmp/client"

echo "Building the app"
app=$stage/Bloodspace.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/bin" "$stage/completion"
# With symbols, so that the report after a crash names functions, and for the check below.
# This also writes a folder with debug information next to the program, which stays out of the app.
build app.main --symbols -o "$tmp/Bloodspace"
cp "$tmp/Bloodspace" "$app/Contents/MacOS/Bloodspace"
build login_item.main -o "$app/Contents/MacOS/remove-login-item"
nm "$tmp/Bloodspace" 2>/dev/null >"$tmp/symbols"
# Without names, the next check would find nothing, whatever is in the app.
grep -q 'server_server\.run' "$tmp/symbols" || die "the app has no function names, so it can't be checked for test code"
test_code=$(grep -oE 'Fake[A-Z][A-Za-z]*|(server_fake|app_test)_[a-z_.]+|_bs_(app_)?test_[a-z_]+' "$tmp/symbols" | sort -u)
[ -z "$test_code" ] || die "test code would get into the app:
$test_code"
cp LICENSE "$app/Contents/Resources/LICENSE"
plist=$app/Contents/Info.plist
cp app/Info.plist "$plist"
quietly plutil -replace CFBundleShortVersionString -string "$version" "$plist"
# macOS wants plain numbers in this one.
quietly plutil -replace CFBundleVersion -string "${version%%-*}" "$plist"
quietly plutil -replace BloodspaceGitHash -string "$hash" "$plist"
quietly plutil -lint "$plist"
oldest=$(plutil -extract LSMinimumSystemVersion raw -o - "$plist")
# macOS draws an app the way it did for the SDK that is stamped into it, so an old one changes its look.
installed_sdk=$(xcrun --show-sdk-version) || die "can't find the macOS SDK"
stamp() { otool -l "$1" | awk -v key="$2" '$1 == "cmd" { found = $2 == "LC_BUILD_VERSION" } found && $1 == key { print $2 }'; }
for program in "$tmp/client" "$app/Contents/MacOS/Bloodspace" "$app/Contents/MacOS/remove-login-item"; do
  [ "$(stamp "$program" minos)" = "$oldest" ] ||
    die "${program##*/} isn't built for macOS $oldest, the oldest version that Info.plist allows"
  sdk=$(stamp "$program" sdk)
  [ -n "$sdk" ] && [ "$(printf '%s\n' "$installed_sdk" "$sdk" | sort -V | head -1)" = "$installed_sdk" ] ||
    die "${program##*/} is stamped with the macOS SDK ${sdk:-(none)}, older than the installed $installed_sdk"
done

cp "$tmp/client" "$stage/bin/bloodspace"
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
