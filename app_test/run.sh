#!/bin/bash
# Tests how the app ends, with real processes: the real host and watchdog around a fake core. Shows nothing on
# screen and moves no window. Usage: app_test/run.sh [build option, such as --dev or --asan]...
cd "$(dirname "$0")/.." || exit 2
export PATH="$HOME/.blood/bin:$PATH"
out=$(mktemp -d) || exit 2
trap 'rm -rf "$out"' EXIT
# Otherwise it waits a second at each exit, as long as the host waits for the core here.
export TSAN_OPTIONS=atexit_sleep_ms=0
program=$out/app_test log=$out/log world=$out/world lock=$out/socket.restoring
failed=0
: >"$log"
fail() { echo "FAILED: $case: $*" >&2; tail -40 "$log" | sed 's/^/  | /' >&2; failed=1; }

blood build app_test.main "$@" -o "$program" >"$out/build.log" 2>&1 || { cat "$out/build.log" >&2; exit 1; }

# eventually COMMAND...: waits until the command succeeds, at most 10 seconds.
eventually() {
  for _ in $(seq 200); do "$@" && return; sleep 0.05; done
  return 1
}
logged() { grep -qF -- "$1" "$log"; }
expect() { for text; do eventually logged "$text" || fail "no '$text' in the output"; done; }
refuse() { for text; do ! logged "$text" || fail "'$text' in the output"; done; }
# The watchdog has the lock until it is done.
unlocked() { /usr/bin/lockf -k -t 0 "$lock" true 2>/dev/null; }

# Of the sanitizers, about the case before.
no_reports() { ! grep -qE 'Sanitizer|runtime error:' "$log" || fail "a sanitizer found something"; }
# start NAME MODE [VARIABLE=VALUE]...: starts the app in the background.
start() {
  no_reports
  case=$1 mode=$2
  shift 2
  rm -f "$world"
  : >"$log"
  env "$@" "$program" "$mode" "$world" "$out/socket" >>"$log" 2>>"${stderr:-$log}" 5>&- &
  app=$!
  # So that a hanging app ends the test.
  (sleep 30; kill -KILL "$app") >/dev/null 2>&1 5>&- &
  limit=$!
}
# finish STATUS: waits for the end of the app.
finish() {
  wait "$app" 2>/dev/null
  got=$?
  kill "$limit" 2>/dev/null
  wait "$limit" 2>/dev/null
  [ "$got" = "$1" ] || fail "status $got instead of $1"
  refuse "unknown mode"
}
restored() { expect "restorer: restore on 1 screens within 3000 ms" "restorer: done"; }
# The app told the watchdog that its windows are fine. Its stderr comes last.
clean() {
  expect "core: a line on stderr"
  refuse "restorer: restore" "report:"
  [ ! -e "$world" ] || fail "a crash file without a crash"
}
crashed() {
  restored
  eventually [ -e "$world" ]
  [ "$(cat "$world" 2>/dev/null)" = "saved world" ] || fail "the crash file wasn't written"
  expect "core: a line on stderr"
}

start "exit 0" exit-0; finish 0; clean
start "exit 2" exit-2; finish 2; clean; expect "core: can't start"
start "trap" trap; finish 101; crashed
expect "report: ##### Bloodspace Runtime Error ##### |  | Message: blood trap: bounds_check" "restorer: gone 7/1"
refuse "a started program gets the log"
start "trap in a task" trap-in-task; finish 101; crashed; expect "Message: blood trap: bounds_check"

for signal in TERM INT HUP; do
  start "quit with SIG$signal" wait
  expect "core: waiting"
  kill -"$signal" "$app"
  finish 0; clean
  expect "core: got MacEvent.Quit, quitting true"
done
start "quit in a nested loop" nested-loop
expect "core: waiting" "main: in a nested loop"
kill -TERM "$app"
finish 0; clean
start "quit without a watchdog" read-only
expect "core: waiting"
kill -TERM "$app"
finish 0; clean; refuse "watchdog"
# A program that the app started writes to stderr after the app and its watchdog have ended.
start "a program that goes on" child
expect "core: waiting" "child: early"
kill -TERM "$app"
finish 0; clean
eventually unlocked || fail "the watchdog keeps its lock"
refuse "child: late"
expect "child: late" "child: fine"
start "trap while quitting" trap-while-quitting
expect "core: waiting"
kill -TERM "$app"
finish 101; crashed

start "hang" hang
expect "core: waiting"
kill -TERM "$app"
# An impatient user does that again.
sleep 0.2
kill -TERM "$app"
finish 0; restored
expect "The core didn't quit in time"
refuse "report:"
[ ! -e "$world" ] || fail "a crash file, but it was no crash"

start "kill -9" wait APP_TEST_SLOW_RESTORE=1
expect "core: waiting" "restorer: gone 7/1"
kill -KILL "$app"
finish 137
expect "restorer: restore on"
! unlocked || fail "a new app wouldn't wait for the watchdog"
crashed
refuse "report:"
eventually unlocked || fail "the watchdog keeps its lock"

# watchdogs N: whether N of them have heard of all windows.
watchdogs() { [ "$(grep -cF "restorer: found 7/2" "$log")" = "$1" ]; }
start "a watchdog that dies" wait
expect "core: waiting"
for n in 1 2 3 4; do
  eventually watchdogs "$n" || fail "watchdog $n doesn't know the windows"
  dog=$(sed -n 's/^watchdog: pid //p' "$log" | tail -1)
  [ -n "$dog" ] && kill -KILL "$dog"
done
expect "Bloodspace runs without its watchdog"
kill -0 "$app" || fail "the app ended with its watchdog"
kill -TERM "$app"
finish 0; clean
[ "$(grep "^watchdog: pid" "$log" | sort -u | wc -l)" -eq 4 ] || fail "not 1 watchdog and 3 restarts"
start "a second watchdog" wait
eventually watchdogs 1
kill -KILL "$(sed -n 's/^watchdog: pid //p' "$log")"
eventually watchdogs 2 || fail "no second watchdog"
kill -KILL "$app"
finish 137; crashed
start "a watchdog that can't run" wait APP_TEST_WATCHDOG_DIES=1
expect "core: waiting" "Bloodspace runs without its watchdog"
kill -TERM "$app"
finish 0; clean

dog() { sed -n 's/^watchdog: pid //p' "$log" | tail -1; }
start "a stopped watchdog" flood
expect "core: waiting" "restorer: gone 7/1"
stopped=$(dog)
kill -STOP "$stopped"
kill -TERM "$app"
finish 0
# If it still lives, it takes the end of the app for a crash.
kill -CONT "$stopped" 2>/dev/null
eventually unlocked || fail "the watchdog keeps its lock"
clean
start "a stopped watchdog and a core that hangs" flood-hang
expect "core: waiting" "restorer: gone 7/1"
stopped=$(dog)
kill -STOP "$stopped"
kill -TERM "$app"
finish 0
kill -CONT "$stopped"
restored
start "a layout that is too large" big-file
expect "core: waiting"
kill -TERM "$app"
finish 0; clean
expect "The layout is too large for the watchdog"
start "no file for stderr" trap TMPDIR=/nonexistent
finish 101; crashed
expect "There won't be a report after a crash" "blood trap: bounds_check"
refuse "report:"

# An update replaces the program while it runs.
kept=$program program=$out/replaced
cp "$kept" "$program"
start "the program is gone" wait
expect "core: waiting" "restorer: gone 7/1"
rm "$program"
kill -KILL "$app"
finish 137; crashed
program=$kept

# Nobody reads this pipe, so the watchdog can't get rid of the log.
mkfifo "$out/pipe"
exec 5<>"$out/pipe"
stderr=$out/pipe
start "a thread of the restorer that goes on" big-log APP_TEST_SLOW_RESTORE=1 APP_TEST_MOVES="$out/moves"
stderr=''
expect "core: waiting"
kill -KILL "$app"
finish 137
eventually [ -s "$out/moves" ] || fail "nothing is restored"
eventually unlocked || fail "a full pipe keeps the lock"
moves=$(cat "$out/moves")
sleep 0.3
[ "$(cat "$out/moves")" = "$moves" ] || fail "the old watchdog still moves windows when a new app may start"
exec 5>&-

case="stderr is a pipe that doesn't block"
: >"$log"
/usr/bin/python3 -I - "$program" "$world" "$out/socket" >"$log" 2>&1 <<'END'
import os, signal, subprocess, sys, time
read, write = os.pipe()
os.set_blocking(write, False)
app = subprocess.Popen([sys.argv[1], "big-log", *sys.argv[2:]], stdout=subprocess.PIPE, stderr=write)
os.close(write)
app.stdout.readline()
app.send_signal(signal.SIGTERM)
print("status", app.wait())
time.sleep(0.5)
text = os.fdopen(read, "rb").read()
print("lines", text.count(b" of a long log"))
END
expect "status 0" "lines 5000"

case="kill -9 in a terminal"
: >"$log"
/usr/bin/python3 -I - "$program" "$world" "$out/socket" >"$log" 2>&1 <<'END'
import os, pty, select, signal, subprocess, sys, time
main, terminal = pty.openpty()
app = subprocess.Popen([sys.argv[1], "wait", *sys.argv[2:]], stdin=terminal, stdout=terminal, stderr=terminal)
text, end = b"", time.time() + 10
while time.time() < end:
    if select.select([main], [], [], 0.1)[0]:
        text += os.read(main, 65536)
    if app.poll() is None and b"core: waiting" in text and b"gone 7/1" in text:
        app.kill()
        app.wait()
        # Long enough for a report.
        end = time.time() + 1.5
print(text.decode())
END
restored
refuse "report:"

# watch BYTES: a watchdog whose app sends only so much and dies.
watch() {
  : >"$log"
  head -c "$1" "$out/messages" | "$program" --internal-bloodspace-watchdog "$lock" >>"$log" 2>>"$log"
  got=$?
}
no_reports
"$program" messages "$world" "$out/socket" >"$out/messages"
size=$(wc -c <"$out/messages")
case="all messages"; watch "$size"
[ "$got" = 0 ] || fail "status $got"
refuse "restorer: restore"
case="a message cut in half"; watch $((size - 1))
[ "$got" = 0 ] || fail "status $got"
restored
expect "restorer: found 7/2"
case="nonsense"; : >"$log"
printf 'nonsense' | "$program" --internal-bloodspace-watchdog "$lock" >>"$log" 2>>"$log" && fail "status 0"
expect "doesn't understand"
refuse "restorer: restore"

[ "$failed" = 0 ] && echo "ok: app_test"
exit "$failed"
