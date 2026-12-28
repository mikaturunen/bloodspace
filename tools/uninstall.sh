#!/bin/sh
# Removes what tools/install.sh installed and what Bloodspace left behind. Your config stays.
usage='Usage: tools/uninstall.sh [--config] [--dry-run] [--prefix DIR]

  --config      also delete the Bloodspace config (never the one of AeroSpace)
  --dry-run     only show what would be done
  --prefix DIR  remove an installation that was made with --prefix DIR, and nothing outside of DIR'
program=uninstall
root=$(cd "$(dirname "$0")/.." && pwd -P) || exit 1
. "$root/tools/install-lib.sh"

prefix='' config='' dry_run=''
while [ $# -gt 0 ]; do
  case $1 in
    -h | --help) say "$usage"; exit ;;
    --config) config=1 ;;
    --dry-run) dry_run=1 ;;
    --prefix) [ -n "${2-}" ] || die "--prefix needs a folder"; prefix=$(absolute "$2") || exit 1; shift ;;
    *) die "unknown option '$1'
$usage" ;;
  esac
  shift
done
[ -z "$prefix" ] || [ -z "$config" ] || die "--config doesn't work with --prefix, which leaves everything else alone"
use_prefix "$prefix"
[ -z "$prefix" ] || [ -f "$record" ] || die "nothing is installed in $prefix: there is no $record"
[ -f "$record" ] || warn "there is no record of an installation at $record, so the app and the command stay. The rest is cleaned up"

# The only place that changes something.
act() {
  if [ -n "$dry_run" ]; then say "Would run: $*"; else "$@"; fi
}

left=''
leave() { left="$left
  $*"; }

# MARK: Quit

apps=$(recorded app)
app=$(say "$apps" | tail -1)
pids() { running "$app"; }

wait_for_exit() {
  tries=0
  # The app gives its core 10 seconds and restoring the windows 3.
  while [ -n "$(pids)" ] && [ "$tries" -lt 100 ]; do sleep 0.2; tries=$((tries + 1)); done
}
quit_app() {
  client=$(awk -F '\t' '$1 == "file" && $3 ~ /\/bloodspace$/ { print $3; exit }' "$record" 2>/dev/null)
  if [ -x "$client" ]; then
    say "Asking Bloodspace to quit, which puts your windows back"
    # Not waiting for an answer that may never come.
    "$client" quit-server >/dev/null 2>&1 </dev/null &
    wait_for_exit
  fi
  # It has no socket while it waits for the permission. This signal makes it quit just as cleanly.
  # shellcheck disable=SC2046
  [ -z "$(pids)" ] || { kill -TERM $(pids); wait_for_exit; }
}
if [ -n "$(pids)" ]; then
  if [ -n "$dry_run" ]; then
    say "Would ask Bloodspace to quit (process $(pids | tr '\n' ' '))"
  elif [ -n "$prefix" ]; then
    die "Bloodspace is running (process $(pids | tr '\n' ' ')). Quit it in its menu, then try again"
  else
    quit_app
    [ -z "$(pids)" ] || die "Bloodspace still runs (process $(pids | tr '\n' ' ')). Quit it in its menu or in Activity Monitor, then try again. Nothing was removed"
  fi
fi

# After the check above, which says that nothing was removed. A damaged record can name other folders.
[ -n "$dry_run" ] || recorded app | while IFS= read -r a; do
  [ ! -d "${a%/*}" ] || [ "${a##*/}" != Bloodspace.app ] || ! inside_prefix "$a" || repair_app "${a%/*}"
done

# MARK: What macOS keeps about the app

# While the app still exists: macOS lets only the app itself remove its login item, and finds the
# permission through the app.
if [ -z "$prefix" ]; then
  helper=$app/Contents/MacOS/remove-login-item
  if [ -n "$app" ] && may_remove app "$app" && [ -x "$helper" ]; then
    act "$helper" || leave "the login item: remove Bloodspace in System Settings > General > Login Items & Extensions"
  fi
  if [ -n "$app" ] && is_our_app "$app"; then
    act tccutil reset Accessibility bloodspace ||
      leave "the permission: remove Bloodspace in System Settings > Privacy & Security > Accessibility"
  fi
  # Fails if there are none.
  act defaults delete bloodspace 2>/dev/null
fi

# MARK: Recorded files

remove_recorded() {
  # Folders last, the inner ones first.
  while IFS=$tab read -r kind a b; do
    case $kind in
      app)
        exists "$a" || continue
        if may_remove app "$a"; then act rm -rf "$a"; else leave "$a (not the app that was installed)"; fi ;;
      file)
        exists "$b" || continue
        if may_remove file "$b" "$a"; then act rm -f "$b"; else leave "$b (changed since it was installed)"; fi ;;
    esac
  done <"$record"
  act rm -f "$record"
}
remove_dirs() {
  while IFS= read -r dir; do
    [ -n "$dir" ] && may_remove dir "$dir" || continue
    if [ -n "$dry_run" ]; then say "Would remove the folder $dir if it is empty"; else rmdir "$dir" 2>/dev/null; fi
  done <<END
$(say "$dirs" | tail -r)
END
}
dirs=$(recorded dir)
[ ! -f "$record" ] || { remove_recorded; remove_dirs; }

# MARK: What the app wrote

remove_own() {
  exists "$1" || return 0
  # Others can write to /tmp. A link is removed itself, not what it points to.
  if [ -L "$1" ] || [ -O "$1" ]; then act rm -rf "$1"; else leave "$1 (belongs to somebody else)"; fi
  [ -n "$dry_run" ] || ! exists "$1" || leave "$1"
}
if [ -z "$prefix" ]; then
  user=${USER:-${LOGNAME:-}}
  remove_own "/tmp/bloodspace-$user.sock"
  remove_own "/tmp/bloodspace-$user.sock.lock"
  remove_own "/tmp/bloodspace-$user.sock.restoring"
  remove_own "/tmp/bloodspace-$user.world.json"
  # Only the report. The folder has a plain name, so somebody else may keep things in it.
  if [ -d /tmp/bloodspace ] && [ ! -L /tmp/bloodspace ]; then
    remove_own /tmp/bloodspace/bloodspace-runtime-error.txt
    act rmdir /tmp/bloodspace 2>/dev/null || say "This folder stays, because it isn't empty: /tmp/bloodspace"
  fi
  remove_own "$HOME/Library/Caches/bloodspace"
  remove_own "$HOME/Library/Saved Application State/bloodspace.savedState"
  config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/bloodspace
  for file in "$HOME/.bloodspace.toml" "$config_dir/bloodspace.toml"; do
    if [ -n "$config" ]; then remove_own "$file"; else ! exists "$file" || say "Your config stays: $file"; fi
  done
  [ -z "$config" ] || [ ! -d "$config_dir" ] || act rmdir "$config_dir" 2>/dev/null || leave "$config_dir (has other files)"
fi

if [ -n "$left" ]; then
  say "These are left. Remove them yourself if you don't need them:$left"
  exit 1
fi
[ -n "$dry_run" ] || say "Bloodspace is removed."
[ -n "$prefix" ] || say "If System Settings still lists Bloodspace under Login Items or Accessibility, remove it there with '-'."
