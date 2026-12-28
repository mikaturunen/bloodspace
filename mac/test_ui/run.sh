#!/bin/sh
# Tests the Objective-C UI and the host in app/main.m. Shows nothing on screen: no menu bar item, no
# window, no alert. Set BS_TEST_PICTURES to a folder to get pictures of what is drawn.
cd "$(dirname "$0")/../.." || exit 2
export PATH="$HOME/.blood/bin:$PATH"
out=$(mktemp -d) || exit 2
trap 'rm -rf "$out"' EXIT

flags="-fobjc-arc -g -Wall -Wextra -Werror -Imac"
frameworks="-framework AppKit -framework ApplicationServices -framework Carbon -framework IOKit
  -framework ServiceManagement -framework UniformTypeIdentifiers"
ui="mac/shim_ui.m mac/shim_ui_app.m mac/shim_ui_label.m mac/shim_ui_windows.m mac/test_ui/stubs.m"
failed=0
fail() { echo "FAILED: $*" >&2; failed=1; }

(cd mac/test_ui/core && blood build core --emit staticlib -o "$out/libcore.a" >"$out/build.log" 2>&1) ||
  { cat "$out/build.log" >&2; exit 1; }

# host_case MODE STATUS SIGNAL TEXT...: runs the host with a core in MODE, sends SIGNAL (or none)
# once the core waits, and expects the exit status and every TEXT in the output.
host_case() {
  mode=$1 want=$2 signal=$3
  shift 3
  rm -f "$out/world"
  "$out/host" "$mode" "$out/world" 2>"$out/log" &
  pid=$!
  (sleep 20; kill -KILL "$pid") 2>/dev/null &
  watchdog=$!
  if [ "$signal" != none ]; then
    while kill -0 "$pid" 2>/dev/null && ! grep -q waiting "$out/log"; do sleep 0.05; done
    # Again while the host waits for the core, because an impatient user does that too.
    kill -"$signal" "$pid"
    sleep 0.2
    kill -"$signal" "$pid" 2>/dev/null
  fi
  wait "$pid"
  got=$?
  kill "$watchdog" 2>/dev/null
  wait "$watchdog" 2>/dev/null
  [ "$got" = "$want" ] || { fail "$mode/$signal: status $got, not $want"; cat "$out/log" >&2; }
  for text in "$@"; do
    grep -q -- "$text" "$out/log" || { fail "$mode/$signal: no '$text' in the output"; cat "$out/log" >&2; }
  done
  # Only a trap leaves the file.
  case $mode in
    trap*) [ "$(cat "$out/world" 2>/dev/null)" = "saved world" ] || fail "$mode/$signal: the crash file wasn't written" ;;
    *) [ ! -e "$out/world" ] || fail "$mode/$signal: a crash file without a crash" ;;
  esac
  ! grep -q unreachable "$out/log" || fail "$mode/$signal: the core went on after a trap"
}

for sanitizer in "" "-fsanitize=address,undefined -fno-sanitize-recover=all"; do
  echo "== ${sanitizer:-no sanitizer}"
  # shellcheck disable=SC2086
  clang $flags $sanitizer $ui mac/shim_ui_crash.m mac/test_ui/test_ui.m $frameworks -o "$out/test_ui" &&
    clang $flags $sanitizer -DBS_QUIT_LIMIT=1 $ui mac/test_ui/crash_stub.m app/main.m "$out/libcore.a" $frameworks -o "$out/host" ||
    exit 1
  "$out/test_ui" || fail "test_ui"
  host_case exit-0 0 none
  host_case exit-2 2 none
  host_case trap 1 none "host: restore all windows" "The core trapped" "host: crash report: Message:"
  host_case trap-in-task 1 none "host: restore all windows" "The core trapped"
  host_case wait 0 TERM "core: got 0 0 0 -"
  host_case wait 0 INT "core: got 0 0 0 -"
  host_case trap-while-quitting 1 TERM "core: got 0 0 0 -" "host: restore all windows"
  host_case hang 0 TERM "core: got 0 0 0 -" "didn't quit in time" "host: restore all windows"
done
[ "$failed" = 0 ] && echo "ok: mac/test_ui"
exit "$failed"
