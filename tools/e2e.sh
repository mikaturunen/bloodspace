#!/bin/sh
# Runs the real client against the server on a fake macOS (server_fake). Usage: tools/e2e.sh
# Every server has its own socket and home in a temporary directory, so neither a running Bloodspace
# nor the user's config is touched, and several runs can go on at once.
cd "$(dirname "$0")/.." || exit 2
export PATH="$HOME/.blood/bin:$PATH"
# $TMPDIR is almost too long for the path of a socket.
dir=$(mktemp -d /tmp/bs.XXXXXX) || exit 2
server=
subscriber=
stop() { [ -z "$1" ] || { kill -9 "$1"; wait "$1"; } 2>/dev/null; }
trap 'stop "$subscriber"; stop "$server"; rm -rf "$dir"' EXIT
trap 'exit 130' INT TERM

cli=$dir/bloodspace
fake=$dir/server_fake
# build <entry> <file>: Blood refuses a build while another one of the same checkout runs, so runs of
# this script take turns.
build() {
  lockf -k tools/e2e.sh blood build "$1" -o "$2" >"$dir/build" 2>&1 || { cat "$dir/build" >&2; exit 2; }
}
build cli.main "$cli"
build server_fake.main "$fake"

unset BLOODSPACE_WINDOW_ID BLOODSPACE_WORKSPACE AEROSPACE_WINDOW_ID AEROSPACE_WORKSPACE
count=0
failures=0
checks=0

# until_true <command>...: waits until it succeeds, for at most 20 seconds.
until_true() {
  tries=0
  until "$@" >/dev/null 2>&1; do
    tries=$((tries + 1))
    [ "$tries" -lt 400 ] || return 1
    sleep 0.05
  done
}

ok() { checks=$((checks + 1)); echo "ok   $1"; }
bad() {
  checks=$((checks + 1))
  failures=$((failures + 1))
  echo "FAIL $1"
}

# new_home: a home and a socket for the next server.
new_home() {
  count=$((count + 1))
  home=$dir/$count
  mkdir "$home"
  export BLOODSPACE_SOCKET="$home/s"
}

# start <argument>...: starts a server with the current home and waits until it's ready.
start() {
  env -i HOME="$home" USER=e2e PATH=/usr/bin:/bin BLOODSPACE_SOCKET="$BLOODSPACE_SOCKET" \
    FAKE_RUNNING="$running" "$fake" "$@" >"$home/out" 2>"$home/err" </dev/null &
  server=$!
  until_true "$cli" list-modes || { echo "The server doesn't start:" >&2; cat "$home/err" >&2; exit 2; }
}

# try_start <argument>...: runs a server that should end by itself. Sets $code, $out and $err.
try_start() {
  env -i HOME="$home" USER=e2e PATH=/usr/bin:/bin BLOODSPACE_SOCKET="$BLOODSPACE_SOCKET" \
    FAKE_RUNNING="$running" FAKE_CONTROL="$home/other.ctl" perl -e 'alarm 20; exec @ARGV' "$fake" "$@" \
    >"$dir/out" 2>"$dir/err" </dev/null
  code=$?
  out=$(cat "$dir/out")
  err=$(cat "$dir/err")
}
running=

# run <argument>...: runs the client. Sets $code, $out and $err. A hanging client is killed.
run() {
  perl -e 'alarm 20; exec @ARGV' "$cli" "$@" >"$dir/out" 2>"$dir/err" </dev/null
  code=$?
  out=$(cat "$dir/out")
  err=$(cat "$dir/err")
}

show() {
  echo "  exit code: $code"
  printf '  stdout: %.500s\n  stderr: %.500s\n' "$out" "$err"
}

# expect <name> <exit code> <stdout>: compares the last run.
expect() {
  if [ "$code" = "$2" ] && [ "$out" = "$3" ]; then ok "$1"; else bad "$1"; show; fi
}

# expect_error <name> <exit code> <part of stderr>
expect_error() {
  case $err in *"$3"*) found=1 ;; *) found= ;; esac
  if [ "$code" = "$2" ] && [ -n "$found" ]; then ok "$1"; else bad "$1"; show; fi
}

# same <name> <expected> <actual>
same() {
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1"; echo "  expected: $2"; echo "  actual:   $3"; fi
}

# ctl <word>...: a command for server_fake/control.blood. Prints the answer.
ctl() { echo "$*" | nc -U "$BLOODSPACE_SOCKET.ctl"; }

windows() { "$cli" list-windows --all --count; }
has_windows() { [ "$(windows)" = "$1" ]; }
focused_window() { "$cli" list-windows --focused --format '%{window-id}'; }
focused_workspace() { "$cli" list-workspaces --focused; }
is_workspace() { [ "$(focused_workspace)" = "$1" ]; }
is_mode() { [ "$("$cli" list-modes --current)" = "$1" ]; }
gone() { ! kill -0 "$server" 2>/dev/null; }

# ends <name> <exit status>: the server ends by itself.
ends() {
  until_true gone || { bad "$1: the server still runs"; stop "$server"; server=; return; }
  wait "$server"
  same "$1" "$2" "$?"
  server=
}

# --- Arguments

new_home
try_start --version
expect "--version" 0 "$("$cli" --version 2>/dev/null | sed -n 's/^.*client version: //p')"
try_start --help
case $out in *USAGE:*--config-path*--read-only*) ok "--help" ;; *) bad "--help"; show ;; esac
try_start --nonsense
expect_error "an unknown argument" 2 "--nonsense"
try_start --config-path "$home/missing.toml"
expect_error "a config that doesn't exist" 2 "missing.toml doesn't exist"
running=bobko.aerospace
try_start
expect_error "AeroSpace runs" 2 "alert: AeroSpace is running"
running=
if [ -e "$BLOODSPACE_SOCKET" ]; then bad "no socket after a refusal"; else ok "no socket after a refusal"; fi
run list-modes
[ "$code" != 0 ] && ok "a client without a server" || { bad "a client without a server"; show; }

# --- Queries

start
same "the socket is private" "srw-------" "$(ls -l "$BLOODSPACE_SOCKET" | cut -c1-10)"
ctl window 1 10 Notes >/dev/null
ctl window 2 20 Mail >/dev/null
ctl window 3 30 Terminal >/dev/null
until_true has_windows 3
run list-windows --all --format '%{window-id} %{app-name} %{window-title}'
expect "list-windows" 0 "10 App 1 Notes
20 App 2 Mail
30 App 3 Terminal"
run list-windows --focused --json
case $code$out in 0*'"window-id"'*30*) ok "list-windows --json" ;; *) bad "list-windows --json"; show ;; esac
run list-apps --format '%{app-pid} %{app-bundle-id}'
expect "list-apps" 0 "1 test.app1
2 test.app2
3 test.app3"
run list-workspaces --focused
expect "list-workspaces" 0 1
run list-monitors --count
expect "list-monitors" 0 1
run list-modes
expect "list-modes" 0 "main
service"
run list-exec-env-vars
[ "$code" = 0 ] && ok "list-exec-env-vars" || { bad "list-exec-env-vars"; show; }
run config --get mode.main.binding.alt-1
expect "config --get" 0 "workspace 1"
run config --config-path
expect_error "config --config-path without a config" 2 "There is no config file"
run debug-windows --window-id 10
[ "$code" = 0 ] && ok "debug-windows" || { bad "debug-windows"; show; }
run echo -- hello
expect "echo" 0 hello
run test '%{workspace}' = 1
expect "test" 0 ""
run no-such-command
[ "$code" != 0 ] && ok "an unknown command" || { bad "an unknown command"; show; }

# --- Commands that change something

run focus left
expect "focus" 0 ""
same "focus moves" 20 "$(focused_window)"
run move left
expect "move" 0 ""
same "move swaps the windows" "20 10 30" \
  "$("$cli" list-windows --workspace 1 --format '%{window-id} %{window-x}' >/dev/null 2>&1; ctl frames | sort -n -k3 | cut -d' ' -f2 | tr '\n' ' ' | sed 's/ $//')"
run layout accordion
expect "layout" 0 ""
run list-windows --focused --format '%{window-parent-container-layout}'
expect "layout changes" 0 h_accordion
run layout tiles
run workspace 2
expect "workspace" 0 ""
same "workspace changes" 2 "$(focused_workspace)"
run workspace-back-and-forth
same "workspace-back-and-forth" 1 "$(focused_workspace)"
run move-node-to-workspace 3
expect "move-node-to-workspace" 0 ""
run list-windows --workspace 3 --format '%{window-id}'
expect "the window is there" 0 20
printf 'a\nb\n' | "$cli" workspace --stdin next
same "workspace --stdin next" a "$(focused_workspace)"
run workspace 1
ctl close 1 10 >/dev/null
until_true has_windows 2 && ok "a closed window disappears" || bad "a closed window disappears"
ctl quit-app 3 >/dev/null
until_true has_windows 1 && ok "a quit app disappears" || bad "a quit app disappears"
ctl screens 1920 1280 >/dev/null
two_monitors() { [ "$("$cli" list-monitors --count)" = 2 ]; }
until_true two_monitors && ok "a second screen" || bad "a second screen"
run enable off
run workspace 5
expect_error "a disabled server refuses" 2 "server is disabled"
run enable on
expect "enable on" 0 ""

# --- Hotkeys

same "a hotkey" ok "$(ctl key alt-2)"
until_true is_workspace 2 && ok "a hotkey changes the workspace" || bad "a hotkey changes the workspace"
same "a hotkey nobody bound" "error: no hotkey 'alt-f12'" "$(ctl key alt-f12)"
ctl key alt-shift-semicolon >/dev/null
until_true is_mode service && ok "a hotkey changes the mode" || bad "a hotkey changes the mode"
run mode main

# --- An app that hangs

run workspace 3
ctl hang 2 on >/dev/null
run list-workspaces --focused
expect "a command while an app hangs" 0 3
ctl hang 2 off >/dev/null

# --- Subscribers

run workspace 1
"$cli" subscribe focused-workspace-changed mode-changed >"$home/events" 2>"$home/events.err" &
subscriber=$!
has_line() { grep -q "$1" "$home/events"; }
until_true has_line '"workspace":"1"' && ok "subscribe sends the state first" || bad "subscribe sends the state first"
run workspace 7
until_true has_line '"workspace":"7"' && ok "subscribe sends events" || { bad "subscribe sends events"; cat "$home/events"; }
"$cli" subscribe --no-send-initial mode-changed >"$home/quiet" 2>/dev/null &
quiet=$!
# Its connection has no sign on the outside, so events are sent until one arrives.
sees_mode() { "$cli" mode service; "$cli" mode main; [ -s "$home/quiet" ]; }
until_true sees_mode && ok "subscribe --no-send-initial" || bad "subscribe --no-send-initial"
case $(head -1 "$home/quiet") in *service*) ok "and nothing before it" ;; *'"main"'*) ok "and nothing before it" ;; *) bad "and nothing before it" ;; esac
kill "$quiet" 2>/dev/null
wait "$quiet" 2>/dev/null
run list-modes --current
expect "a subscriber that left" 0 main

# --- A second server

try_start
expect_error "a second server" 2 "already running"
run list-modes --current
expect "the first one goes on" 0 main

# --- Quitting

run quit-server
expect "quit-server" 0 ""
ends "the server ends" 0
if [ -e "$BLOODSPACE_SOCKET" ]; then bad "the socket is gone"; else ok "the socket is gone"; fi
gone_subscriber() { ! kill -0 "$subscriber" 2>/dev/null; }
until_true gone_subscriber && ok "the subscriber ends" || bad "the subscriber ends"
wait "$subscriber" 2>/dev/null
subscriber=
[ -s "$home/e2e.world.json" ] && ok "the layout is saved" || bad "the layout is saved"

# --- A server that crashed leaves its socket behind

start
kill -9 "$server"
wait "$server" 2>/dev/null
[ -S "$BLOODSPACE_SOCKET" ] && ok "a stale socket" || bad "a stale socket"
rm -f "$BLOODSPACE_SOCKET.ctl"
start
run list-modes --current
expect "a new server replaces it" 0 main
ctl event trap >/dev/null
until_true gone && ok "a trap in the core ends the server" || bad "a trap in the core ends the server"
stop "$server"
server=

# --- A config of its own

new_home
cat >"$home/own.toml" <<'TOML'
config-version = 2
after-startup-command = 'workspace start'
[mode.main.binding]
alt-x = 'workspace x'
[mode.other.binding]
alt-y = 'workspace y'
TOML
start --config-path "$home/own.toml"
run config --config-path
expect "--config-path" 0 "$home/own.toml"
same "after-startup-command" start "$(focused_workspace)"
run list-modes
expect "the modes of the config" 0 "main
other"
ctl key alt-x >/dev/null
until_true is_workspace x && ok "a hotkey of the config" || bad "a hotkey of the config"
echo 'nonsense = [' >>"$home/own.toml"
run reload-config --no-gui
expect "reload-config with an error" 2 "[ERROR] (Line 8) Syntax error: unterminated array."
ctl key alt-x >/dev/null
run list-modes
expect "the old config stays" 0 "main
other"
sed -i '' -e '/nonsense/d' -e 's/other/new/' "$home/own.toml"
run reload-config
expect "reload-config" 0 ""
run list-modes
expect "the new config" 0 "main
new"
ctl quit >/dev/null
ends "Quit from the menu or a signal" 0

# --- Read-only

new_home
start --read-only
ctl window 1 10 Notes >/dev/null
until_true has_windows 1 && ok "--read-only sees windows" || bad "--read-only sees windows"
before=$(ctl frames)
run layout floating
run workspace 2
expect "--read-only runs commands" 0 ""
same "--read-only leaves windows alone" "$before" "$(ctl frames)"
run quit-server
ends "--read-only ends" 0

echo "$((checks - failures)) of $checks passed"
[ "$failures" = 0 ]
