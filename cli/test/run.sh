#!/bin/sh
# Runs the built client against scripted servers. Usage: cli/test/run.sh [client binary]
# Every server has its own socket in a temporary directory, so a running Bloodspace isn't touched.
cd "$(dirname "$0")/../.." || exit 2
export PATH="$HOME/.blood/bin:$PATH"
dir=$(mktemp -d "${TMPDIR:-/tmp}/cli-test.XXXXXX") || exit 2
server=
stop() { [ -z "$server" ] || { kill "$server"; wait "$server"; } 2>/dev/null; server=; }
trap 'stop; rm -rf "$dir"' EXIT
trap 'exit 130' INT TERM

cli=$1
if [ -z "$cli" ]; then
  cli=$dir/bloodspace
  blood build cli.main -o "$cli" >/dev/null || exit 2
fi
blood build cli.fake_server.main -o "$dir/fake_server" >/dev/null || exit 2

unset BLOODSPACE_WINDOW_ID BLOODSPACE_WORKSPACE AEROSPACE_WINDOW_ID AEROSPACE_WORKSPACE
count=0
failures=0

# serve <script>: starts a server and points the client to it.
serve() {
  stop
  count=$((count + 1))
  export BLOODSPACE_SOCKET="$dir/$count.sock"
  "$dir/fake_server" "$BLOODSPACE_SOCKET" "$1" &
  server=$!
  tries=0
  until [ -S "$BLOODSPACE_SOCKET" ]; do
    tries=$((tries + 1))
    [ "$tries" -lt 250 ] || { echo "The fake server doesn't start" >&2; exit 2; }
    sleep 0.02
  done
}

# run <argument>...: the results are in $code, $dir/out and $dir/err. A hanging client is killed.
run() {
  perl -e 'alarm 20; exec @ARGV' "$cli" "$@" >"$dir/out" 2>"$dir/err" </dev/null
  code=$?
}

# expect <name> <exit code> <stdout> <stderr>: compares the last run, ignoring newlines at the end.
expect() {
  out=$(cat "$dir/out")
  err=$(cat "$dir/err")
  if [ "$code" = "$2" ] && [ "$out" = "$3" ] && [ "$err" = "$4" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: exit code $code instead of $2"
    printf 'stdout: %.500s\nstderr: %.500s\n' "$out" "$err"
    failures=$((failures + 1))
  fi
}

closed='POSIXErrorCode(rawValue: 57): Socket is not connected'

export BLOODSPACE_SOCKET="$dir/none.sock"
run list-modes
expect "no server" 2 "" "Can't connect to Bloodspace server. Is Bloodspace.app running?
The operation couldn’t be completed. (Network.NWError error 2 - No such file or directory)"
run true
expect "true needs no server" 0 "" ""
run false
expect "false needs no server" 1 "" ""

serve ok
run list-modes
expect "answer" 0 hello warning
run workspace next
head -1 "$dir/err" >"$dir/line"
mv "$dir/line" "$dir/err"
expect "implicit stdin" 2 "" \
  "ERROR: Implicit stdin is detected (stdin is not TTY). Implicit stdin was forbidden in AeroSpace v0.20.0."
script -q "$dir/tty" "$cli" workspace next </dev/null >/dev/null 2>&1
code=$?
tr -d '\r\004\b' <"$dir/tty" | grep -o -e hello -e warning >"$dir/out"
: >"$dir/err"
expect "no implicit stdin on a terminal" 0 "hello
warning" ""

serve fail
run list-modes
expect "exit code of the command" 3 "" bad

serve other-version
run list-modes
grep 'server version: ' "$dir/err" >"$dir/line"
mv "$dir/line" "$dir/err"
expect "other server version" 2 "" "  - Bloodspace.app server version: 9.9 abc"

serve protocol
run list-modes
expect "other protocol version" 2 "" "Client SOCKET_PROTOCOL_VERSION: 1
Server SOCKET_PROTOCOL_VERSION: 7

The client and server versions are incompatible. (Potential fix: restart Bloodspace)"

serve long
run list-modes
printf '%s' "$(wc -c <"$dir/out" | tr -d ' ') $(sort -u "$dir/out" | tr '\n' ' ')" >"$dir/sum"
mv "$dir/sum" "$dir/out"
# 100000 lines, an empty line from the newline that the client adds, and nothing else.
expect "answer over 1 MB" 0 "1100001  0123456789 " ""
{ "$cli" list-modes 2>"$dir/err"; echo $? >"$dir/code"; } | head -1 >"$dir/out"
code=$(cat "$dir/code")
expect "head closes stdout" 141 0123456789 ""

serve midway
run list-modes
expect "server closes midway" 2 "" "Failed to read from server socket: $closed"

serve events
run subscribe --all
expect "events" 2 '{"_event":"0"}
{"_event":"1"}
{"_event":"2"}' "runSubscribe error: $closed"

serve endless-events
{ perl -e 'alarm 20; exec @ARGV' "$cli" subscribe --all 2>"$dir/err"; echo $? >"$dir/code"; } |
  head -2 >"$dir/out"
code=$(cat "$dir/code")
expect "head ends a subscription" 141 "{}
{}" ""

serve request
printf 'a\nb' >"$dir/in"
BLOODSPACE_WINDOW_ID=5 AEROSPACE_WINDOW_ID=6 AEROSPACE_WORKSPACE='a "b"' \
  "$cli" workspace --stdin next <"$dir/in" >"$dir/out" 2>"$dir/err"
code=$?
expect "request" 0 \
  '{"args":["workspace","--stdin","next"],"stdin":"a\nb","windowId":5,"workspace":"a \"b\""}' ""

[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
