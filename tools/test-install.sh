#!/bin/bash
# Builds the app, installs, updates and removes it in a temporary folder, and checks that nothing is
# left and nothing outside changed. Never starts the app. Usage: tools/test-install.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd -P) || exit 2
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
tmp=$(mktemp -d) && tmp=$(cd "$tmp" && pwd -P) || exit 2
sleeper=''
# Stands for the user in the names of files in /tmp.
nobody=bloodspace-test-$$
trap '[ -z "$sleeper" ] || kill "$sleeper" 2>/dev/null; rm -rf "${tmp:?}" "/tmp/bloodspace-$nobody".*' EXIT
trap 'exit 130' INT TERM
real_home=$HOME
prefix="$tmp/a prefix"
mkdir "$prefix"
failures=0
fail() { echo "FAILED: $*" >&2; failures=$((failures + 1)); }
section() { echo "== $*"; }

# run WANTED_STATUS TEXT COMMAND...: checks the exit status and that the output has the text.
run() {
  local want=$1 text=$2 got
  shift 2
  "$@" >"$tmp/out" 2>&1
  got=$?
  [ "$got" = "$want" ] && { [ -z "$text" ] || grep -qF -- "$text" "$tmp/out"; } && return
  fail "status $got instead of $want, or no '$text': $*"
  sed 's/^/  | /' "$tmp/out" >&2
}
install() { HOME=$tmp/home "$repo/tools/install.sh" --from "$tmp/build" "$@"; }
# Without a prefix, it would work on this Mac's real permissions, settings and login items.
uninstall() {
  case " $* " in *' --prefix '* | *' --dry-run '*) ;; *) echo "refusing to run uninstall.sh $*" >&2; exit 2 ;; esac
  HOME=$tmp/home USER=$nobody XDG_CONFIG_HOME='' "$repo/tools/uninstall.sh" "$@"
}
tree() { (cd "$1" && find . -type f -exec shasum {} + -o -type l -print -o -type d -print | sort); }
unchanged() { [ "$(tree "$1")" = "$2" ] || fail "$3 changed something"; }

# Everything of ours in the places that a real installation uses.
outside() {
  find /Applications "$real_home/Applications" "$real_home/.local" /opt/homebrew/bin /opt/homebrew/share/zsh/site-functions \
    /opt/homebrew/etc/bash_completion.d /opt/homebrew/share/fish/vendor_completions.d "$real_home/Library/Preferences" \
    "$real_home/Library/Application Support" "$real_home/Library/LaunchAgents" \
    -maxdepth 3 -iname '*bloodspace*' -prune -exec stat -f '%N %z %m' {} + 2>/dev/null | sort
}
before=$(outside)
mkdir -p "$tmp/home"

section "sources"
repo=$tmp/repo
mkdir "$repo"
(cd "$root" && git ls-files -co --exclude-standard | while IFS= read -r f; do [ ! -f "$f" ] || printf '%s\n' "$f"; done |
  tar -cf - -T -) | tar -xf - -C "$repo" || exit 2
commit() { git -C "$repo" -c user.name=test -c user.email=test@localhost -c core.hooksPath=/dev/null commit -qam "$1"; }
git -C "$repo" init -q && git -C "$repo" add -A && commit first || exit 2

section "build"
build() { "$repo/tools/build-app.sh" "$@"; }
sources=$(tree "$repo")
run 0 "Built 1.2.3" build --version 1.2.3 --out "$tmp/build"
[ "$failures" = 0 ] || exit 1
unchanged "$repo" "$sources" "the build"
app=$tmp/build/Bloodspace.app
layout='Contents
Contents/Info.plist
Contents/MacOS
Contents/MacOS/Bloodspace
Contents/MacOS/remove-login-item
Contents/Resources
Contents/Resources/LICENSE
Contents/_CodeSignature
Contents/_CodeSignature/CodeResources'
[ "$(cd "$app" && find Contents | LC_ALL=C sort)" = "$layout" ] || fail "the app has other files: $(cd "$app" && find Contents)"
cmp -s "$root/LICENSE" "$app/Contents/Resources/LICENSE" || fail "the app lacks the license"
run 0 '' codesign --verify --strict --deep "$app"
run 0 'Identifier=bloodspace' codesign -dv "$app"
run 0 'Identifier=bloodspace' codesign -dv "$app/Contents/MacOS/remove-login-item"
run 0 OK plutil -lint "$app/Contents/Info.plist"
hash=$(git -C "$repo" rev-parse HEAD)
run 0 1.2.3 plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"
run 0 "$hash" plutil -extract BloodspaceGitHash raw "$app/Contents/Info.plist"
[ -z "$(find "$tmp/build" -name '.stage*')" ] || fail "the build leaves its staging folder"
otool -L "$app/Contents/MacOS/Bloodspace" "$tmp/build/bin/bloodspace" | grep "^$(printf '\t')" | grep -vE '/System/Library/|/usr/lib/' &&
  fail "a library that isn't part of macOS"
/usr/bin/python3 -I "$repo/tools/completion/test.py" "$tmp/build/bin/bloodspace" "$tmp/build/completion" || fail "shell completion"

section "builds that must fail"
run 1 "unknown option" build --foo
run 1 "isn't a version" build --version 'x"y'
mkdir -p "$tmp/other/bin"
run 1 "isn't empty" build --out "$tmp/other"
run 1 "compiler is missing" env HOME="$tmp/home" "$repo/tools/build-app.sh" --out "$tmp/b"
run 1 "xcode-select --install" env DEVELOPER_DIR=/nonexistent "$repo/tools/build-app.sh" --out "$tmp/b"
# Test code that the app reaches. The rest of the program stays as it is.
sed -i '' 's/^        let hub = /        provide { wm.FakeMac() } { if wm.FakeCtl.crash_file() is .Some(_) { return 1 } }\
&/' "$repo/app/main.blood"
grep -q FakeMac "$repo/app/main.blood" || fail "the test code wasn't planted"
run 1 "test code would get into the app" build --out "$tmp/b"
grep -q '^FakeState$' "$tmp/out" || fail "the build doesn't name the test code"
git -C "$repo" checkout -q app
sed -i '' 's/<string>15.0</<string>14.0</' "$repo/app/Info.plist"
run 1 "isn't built for macOS 14.0" build --out "$tmp/b"
git -C "$repo" checkout -q app
sed -i '' 's/^installed_sdk=.*/installed_sdk=99.0/' "$repo/tools/build-app.sh"
run 1 "older than the installed 99.0" build --out "$tmp/b"
git -C "$repo" checkout -q tools
sed -i '' 's/toolchain: "[^"]*"/toolchain: "0.0.1"/' "$repo/workspace.blood"
run 1 "Blood 0.0.1 is needed" build --out "$tmp/b"
git -C "$repo" checkout -q workspace.blood

section "install"
run 1 "Run tools/build-app.sh" env HOME="$tmp/home" "$repo/tools/install.sh" --from "$tmp/nothing" --prefix "$prefix"
run 1 "without '.' and '..'" install --prefix "$prefix/../x"
run 0 "Would install" install --prefix "$prefix" --dry-run
[ -z "$(ls -A "$prefix")" ] || fail "a dry run installs something"
mkdir -p "$prefix/bin" && echo mine >"$prefix/bin/bloodspace"
run 1 "this script didn't install it" install --prefix "$prefix"
[ "$(tree "$prefix" | wc -l | tr -d ' ')" = 3 ] || fail "a refused installation leaves files: $(tree "$prefix")"
rm -r "${prefix:?}/bin"
run 0 "Installed Bloodspace 1.2.3" install --prefix "$prefix"
for pair in Bloodspace.app:Applications/Bloodspace.app bin/bloodspace:bin/bloodspace \
  completion/zsh/_bloodspace:share/zsh/site-functions/_bloodspace \
  completion/bash/bloodspace:share/bash-completion/completions/bloodspace \
  completion/fish/bloodspace.fish:share/fish/vendor_completions.d/bloodspace.fish; do
  diff -r "$tmp/build/${pair%%:*}" "$prefix/${pair#*:}" >&2 || fail "${pair#*:} isn't what was built"
done
[ "$(find "$prefix" -type f | wc -l | tr -d ' ')" = 10 ] || fail "other files are installed: $(find "$prefix" -type f)"
run 0 '' codesign --verify --strict --deep "$prefix/Applications/Bloodspace.app"
run 0 "SUBCOMMANDS:" "$prefix/bin/bloodspace" --help

section "update"
echo "// changed" >>"$repo/cli/main.blood"
run 0 "-dirty) in" build --version 1.2.4 --out "$tmp/build"
chmod a-w "$prefix/share/fish/vendor_completions.d"
installed=$(tree "$prefix")
run 1 "did not finish" install --prefix "$prefix"
unchanged "$prefix" "$installed" "an update that failed"
chmod u+w "$prefix/share/fish/vendor_completions.d"
run 0 "Installed Bloodspace 1.2.4" install --prefix "$prefix"
run 0 1.2.4 env BLOODSPACE_SOCKET=/nonexistent/socket "$prefix/bin/bloodspace" --version
[ "$(ls -A "$prefix/Applications")" = Bloodspace.app ] || fail "the update leaves files: $(ls -A "$prefix/Applications")"
# As if the installer was killed between its two renames.
mv "$prefix/Applications/Bloodspace.app" "$prefix/Applications/.Bloodspace.app.old"
mkdir "$prefix/Applications/.Bloodspace.app.new"
run 0 "brought back the app" install --prefix "$prefix"
[ "$(ls -A "$prefix/Applications")" = Bloodspace.app ] || fail "the repair leaves files: $(ls -A "$prefix/Applications")"

section "while the app runs"
# A program that only sleeps takes the place of the app's.
executable=$prefix/Applications/Bloodspace.app/Contents/MacOS/Bloodspace
mv "$executable" "$tmp/executable"
# Not a copy of /bin/sleep: macOS kills that outside of its place.
mkdir "$tmp/sleeper"
echo 'Package { name: "sleeper", entry: "sleeper.main", caps: [.Clock] }' >"$tmp/sleeper/package.blood"
echo 'namespace sleeper
pub fn main() needs { std.sys.Clock } { std.sys.Clock.sleep(std.time.seconds(300)) }' >"$tmp/sleeper/main.blood"
(cd "$tmp/sleeper" && "$real_home/.blood/bin/blood" --db "$tmp/sleeper-store" build sleeper.main -o "$executable") >"$tmp/out" 2>&1 ||
  { cat "$tmp/out" >&2; exit 2; }
ln -s "$prefix" "$tmp/link"
"$tmp/link/Applications/Bloodspace.app/Contents/MacOS/Bloodspace" &
sleeper=$!
sleep 0.3
installed=$(tree "$prefix")
run 1 "Bloodspace is running (process $sleeper)" install --prefix "$prefix"
run 1 "Bloodspace is running (process $sleeper" uninstall --prefix "$prefix"
kill -0 "$sleeper" || fail "the stand-in for the app doesn't run"
unchanged "$prefix" "$installed" "a refused update or removal"
kill "$sleeper"
wait "$sleeper" 2>/dev/null
sleeper=''
mv -f "$tmp/executable" "$executable"

section "uninstall"
installed=$(tree "$prefix")
run 0 "Would run: rm -rf $prefix/Applications/Bloodspace.app" uninstall --prefix "$prefix" --dry-run
grep -E 'tccutil|defaults|login-item|/tmp/bloodspace' "$tmp/out" && fail "with a prefix, only the prefix may be touched"
unchanged "$prefix" "$installed" "a dry run"
echo "# mine" >>"$prefix/share/zsh/site-functions/_bloodspace"
run 1 "changed since it was installed" uninstall --prefix "$prefix"
[ "$(find "$prefix" -type f)" = "$prefix/share/zsh/site-functions/_bloodspace" ] || fail "left: $(find "$prefix" -type f)"
run 1 "nothing is installed" uninstall --prefix "$prefix"
rm -r "${prefix:?}/share"
run 0 "Installed" install --prefix "$prefix"
echo keep >"$prefix/bin/other"
run 0 "Bloodspace is removed" uninstall --prefix "$prefix"
[ "$(find "$prefix" -mindepth 1 | sort)" = "$prefix/bin
$prefix/bin/other" ] || fail "left: $(find "$prefix" -mindepth 1)"
rm -r "${prefix:?}/bin"
run 0 "Installed" install --prefix "$prefix"
run 0 "Bloodspace is removed" uninstall --prefix "$prefix"
[ -z "$(ls -A "$prefix")" ] || fail "left: $(find "$prefix" -mindepth 1)"
# A damaged record must not lead to other files.
mkdir -p "$prefix/share/bloodspace" "$tmp/victim/Bloodspace.app/Contents"
ln -s "$tmp/victim" "$prefix/out"
cp "$app/Contents/Info.plist" "$tmp/victim/Bloodspace.app/Contents/"
mkdir "$tmp/victim/.Bloodspace.app.old" "$tmp/victim/.Bloodspace.app.new"
printf 'app\t%s\napp\t%s\n' "$tmp/victim/Bloodspace.app" "$prefix/out/Bloodspace.app" >"$prefix/share/bloodspace/installed"
run 1 "not the app that was installed" uninstall --prefix "$prefix"
[ -d "$tmp/victim/Bloodspace.app" ] || fail "a damaged record deletes an app outside of the prefix"
{ [ -d "$tmp/victim/.Bloodspace.app.old" ] && [ -d "$tmp/victim/.Bloodspace.app.new" ]; } ||
  fail "a damaged record repairs an app outside of the prefix"

section "without a prefix"
# The folders are in the temporary home, and the removal is only a dry run.
home=$tmp/home
places=(--app-dir "$home/Applications" --bin-dir "$home/bin" --zsh-dir "$home/zsh" --bash-dir "$home/bash" --fish-dir "$home/fish")
run 0 "isn't in your PATH" install "${places[@]}"
grep -qF "open \"$home/Applications/Bloodspace.app\"" "$tmp/out" || fail "no word on how to start the app"
grep -qF "Accessibility permission" "$tmp/out" || fail "no word on the permission"
run 0 "Installed" install "${places[@]}" --bin-dir "$home/bin2"
{ [ ! -e "$home/bin/bloodspace" ] && [ -x "$home/bin2/bloodspace" ]; } || fail "a changed folder leaves the old command"
echo x >"$home/.bloodspace.toml"
echo x >"$home/.aerospace.toml"
installed=$(tree "$home")
expected="Would run: $home/Applications/Bloodspace.app/Contents/MacOS/remove-login-item
Would run: tccutil reset Accessibility bloodspace
Would run: defaults delete bloodspace
Would run: rm -rf $home/Applications/Bloodspace.app
Would run: rm -f $home/bin2/bloodspace
Would run: rm -f $home/zsh/_bloodspace
Would run: rm -f $home/bash/bloodspace
Would run: rm -f $home/fish/bloodspace.fish
Would run: rm -f $home/Library/Application Support/bloodspace/installed"
# This Mac may have a crash report of a real Bloodspace.
actions() { grep '^Would run' "$tmp/out" | grep -vE ' /tmp/bloodspace(/bloodspace-runtime-error.txt)?$'; }
run 0 "Your config stays: $home/.bloodspace.toml" uninstall --dry-run
[ "$(actions)" = "$expected" ] || fail "other actions: $(diff <(echo "$expected") <(actions))"
run 0 "Would run" uninstall --dry-run --config
[ "$(actions)" = "$expected
Would run: rm -rf $home/.bloodspace.toml" ] || fail "other actions with --config: $(diff <(echo "$expected") <(actions))"
# What the app leaves in /tmp.
for end in sock sock.lock sock.restoring world.json; do : >"/tmp/bloodspace-$nobody.$end"; done
run 0 "Would run" uninstall --dry-run
for end in sock sock.lock sock.restoring world.json; do
  grep -qF "Would run: rm -rf /tmp/bloodspace-$nobody.$end" "$tmp/out" || fail "this file would stay: /tmp/bloodspace-USER.$end"
done
rm -f "/tmp/bloodspace-$nobody".*
unchanged "$home" "$installed" "a dry run"
run 1 "doesn't work with --prefix" uninstall --config --prefix "$prefix"
loose=$(grep -nE '(^|[^a-z-])(tccutil|defaults|rm) ' "$repo/tools/uninstall.sh" | grep -vE 'act (tccutil|defaults|rm) |^[0-9]+: *#')
[ -z "$loose" ] || fail "uninstall.sh changes something without act, so a dry run would too: $loose"
! grep -nE "(remove_own|rm -rf) /tmp/bloodspace *$" "$repo/tools/uninstall.sh" || fail "uninstall.sh deletes a folder that can have other files"
run 0 "  $home/Applications/Bloodspace.app" install --dry-run

[ "$(outside)" = "$before" ] || fail "something outside of the temporary folder changed: $(diff <(echo "$before") <(outside))"
[ "$failures" = 0 ] && echo "ok: build, install, update, uninstall" && exit
echo "$failures failed"
exit 1
