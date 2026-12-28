#!/bin/sh
# Installs what tools/build-app.sh built, or updates an older version. Never starts the app and never
# touches the config.
usage='Usage: tools/install.sh [OPTION]...

  --from DIR      the build (default build/)
  --prefix DIR    put everything below DIR (the options below still win)
  --app-dir DIR   folder for Bloodspace.app (default ~/Applications)
  --bin-dir DIR   folder for the bloodspace command (default /opt/homebrew/bin, or ~/.local/bin if
                  you have no Homebrew that you may write to)
  --zsh-dir DIR   folders for the shell completion (default: those that Homebrew sets up, or below
  --bash-dir DIR  ~/.local/share)
  --fish-dir DIR
  --force         replace files at these places that this script did not install
  --dry-run       only show what would be done'
program=install
root=$(cd "$(dirname "$0")/.." && pwd -P) || exit 1
. "$root/tools/install-lib.sh"

from=$root/build prefix='' app_dir='' bin_dir='' zsh_dir='' bash_dir='' fish_dir='' force='' dry_run=''
while [ $# -gt 0 ]; do
  case $1 in
    -h | --help) say "$usage"; exit ;;
    --force) force=1; shift; continue ;;
    --dry-run) dry_run=1; shift; continue ;;
    --from | --prefix | --app-dir | --bin-dir | --zsh-dir | --bash-dir | --fish-dir) [ -n "${2-}" ] || die "$1 needs a folder" ;;
    *) die "unknown option '$1'
$usage" ;;
  esac
  path=$(absolute "$2") || exit 1
  case $1 in
    --from) from=$path ;; --prefix) prefix=$path ;; --app-dir) app_dir=$path ;; --bin-dir) bin_dir=$path ;;
    --zsh-dir) zsh_dir=$path ;; --bash-dir) bash_dir=$path ;; --fish-dir) fish_dir=$path ;;
  esac
  shift 2
done

use_prefix "$prefix"
homebrew=/opt/homebrew
if [ -n "$prefix" ]; then
  base=$prefix apps=$prefix/Applications bash_default=$prefix/share/bash-completion/completions
elif [ -w "$homebrew/bin" ]; then
  # Commands that Bloodspace starts find programs here by default, unlike in ~/.local/bin.
  base=$homebrew apps=$HOME/Applications bash_default=$homebrew/etc/bash_completion.d
else
  base=$HOME/.local apps=$HOME/Applications bash_default=$HOME/.local/share/bash-completion/completions
fi
# Not /Applications: only administrators can write there, and the permission and the login item
# belong to one user anyway.
app=${app_dir:-$apps}/Bloodspace.app
client=${bin_dir:-$base/bin}/bloodspace
zsh=${zsh_dir:-$base/share/zsh/site-functions}/_bloodspace
bash=${bash_dir:-$bash_default}/bloodspace
fish=${fish_dir:-$base/share/fish/vendor_completions.d}/bloodspace.fish

# Calls a function with the source and the target of each file.
each_file() {
  "$1" "$from/bin/bloodspace" "$client" && "$1" "$from/completion/zsh/_bloodspace" "$zsh" &&
    "$1" "$from/completion/bash/bloodspace" "$bash" && "$1" "$from/completion/fish/bloodspace.fish" "$fish"
}

# MARK: Checks that change nothing

is_our_app "$from/Bloodspace.app" || die "there is no build in $from. Run tools/build-app.sh first"
codesign --verify --strict --deep "$from/Bloodspace.app" || die "the app in $from is damaged. Run tools/build-app.sh again"
version=$(plutil -extract CFBundleShortVersionString raw -o - "$from/Bloodspace.app/Contents/Info.plist")
hash=$(plutil -extract BloodspaceGitHash raw -o - "$from/Bloodspace.app/Contents/Info.plist")
BLOODSPACE_SOCKET=/nonexistent/socket "$from/bin/bloodspace" --version 2>/dev/null </dev/null |
  grep -qF "client version: $version $hash" || die "the app and the client in $from don't fit together. Run tools/build-app.sh again"

check_file() {
  [ -f "$1" ] || die "$1 is missing. Run tools/build-app.sh again"
  exists "$2" || return 0
  { [ -f "$2" ] && [ ! -L "$2" ]; } || die "$2 is in the way: it isn't a plain file"
  [ -z "$force" ] || return 0
  [ -f "$record" ] && grep -qxF "file$tab$(hash_of "$2")$tab$2" "$record" ||
    die "$2 exists, and this script didn't install it or it was changed since. Remove it, or use --force to replace it"
}
each_file check_file
! exists "$app" || is_our_app "$app" || die "$app is in the way: it isn't Bloodspace"
if [ -n "$prefix" ]; then
  for target in "$app" "$client" "$zsh" "$bash" "$fish"; do
    case $target in "$prefix"/*) ;; *) die "$target isn't below the prefix, so tools/uninstall.sh --prefix couldn't remove it" ;; esac
  done
fi

old_apps=$(recorded app)
refuse_running() {
  local pids
  set -- "$app"
  while IFS= read -r old; do [ -z "$old" ] || set -- "$@" "$old"; done <<END
$old_apps
END
  pids=$(running "$@" | tr '\n' ' ')
  [ -z "$pids" ] || die "Bloodspace is running (process ${pids% }). Quit it in its menu or with 'bloodspace quit-server', then try again"
}
refuse_running

if [ -n "$dry_run" ]; then
  say "Would install Bloodspace $version ($hash):"
  show() { say "  $2"; }
  show '' "$app"
  each_file show
  say "Would write the record $record"
  exit
fi

# MARK: Copies next to the targets

created='' old_record='' record_changed='' files_changed=''
make_dir() {
  [ ! -d "$1" ] || return 0
  make_dir "$(dirname "$1")" && mkdir "$1" || die "can't create the folder $1"
  created="${created}dir$tab$1
"
}
new_app=${app%/*}/.Bloodspace.app.new old_app=${app%/*}/.Bloodspace.app.old
temporary() { say "${1%/*}/.${1##*/}.bloodspace-new"; }
remove_temporary() { rm -f "$(temporary "$2")"; }
finish() {
  status=$?
  trap '' HUP INT TERM
  each_file remove_temporary
  if [ "$status" != 0 ]; then
    # Exchanged already, but something failed later.
    if is_our_app "$old_app" && exists "$app"; then rm -rf "$app"; fi
    repair_app "${app%/*}"
    # With new files in place, the record has to keep both versions.
    if [ -z "$files_changed" ] && [ -n "$record_changed" ]; then
      if [ -n "$old_record" ]; then write_record "$old_record"; else rm -f "$record"; fi
    fi
    # In the reverse order, and only empty ones.
    say "$created" | cut -f 2 | tail -r | while IFS= read -r dir; do [ -z "$dir" ] || rmdir "$dir" 2>/dev/null; done
    warn "the installation did not finish. Fix the problem and run this script again"
  fi
}
trap finish EXIT
trap 'exit 1' HUP INT TERM

make_dir "${app%/*}"
[ ! -L "${app%/*}/.Bloodspace.app.new" ] || die "$new_app is a link"
repair_app "${app%/*}"
cp -R "$from/Bloodspace.app" "$new_app" && codesign --verify --strict --deep "$new_app" || die "can't copy the app to ${app%/*}"
entries="app$tab$app
"
copy() {
  make_dir "$(dirname "$2")"
  cp "$1" "$(temporary "$2")" || die "can't write to $(dirname "$2")"
  entries="${entries}file$tab$(hash_of "$1")$tab$2
"
}
each_file copy
make_dir "$(dirname "$record")"

# write_record TEXT...: in one step, so that there is always a complete record.
write_record() {
  printf '%s' "$@" | sed '/^$/d' | awk '!seen[$0]++' >"$record.new" && mv -f "$record.new" "$record" || die "can't write $record"
}
old_record=$(cat "$record" 2>/dev/null)
old_dirs=$(say "$old_record" | grep "^dir$tab")

# MARK: Exchange

# Until this is done, both versions can be there.
record_changed=1
write_record "$old_record
" "$created" "$entries"
requirement() { codesign -d -r- "$1" 2>/dev/null; }
old_requirement=$(requirement "$app")
refuse_running
if exists "$app"; then mv "$app" "$old_app" || die "can't move the old app away"; fi
{ ! exists "$app" && mv "$new_app" "$app" && is_our_app "$app"; } || die "can't put the new app in its place"
exchange() { mv -f "$(temporary "$2")" "$2" || die "can't write $2"; }
files_changed=1
each_file exchange
rm -rf "$old_app"

# What an earlier installation had at other places.
say "$old_record" | while IFS=$tab read -r kind a b; do
  case $kind in
    app) [ "$a" = "$app" ] || ! may_remove app "$a" || rm -rf "$a" ;;
    file) say "$entries" | cut -f 3 | grep -qxF "$b" || ! may_remove file "$b" "$a" || rm -f "$b" ;;
  esac
done
write_record "$old_dirs
" "$created" "$entries"

# MARK: What the user has to know

say "Installed Bloodspace $version:"
show() { say "  $2"; }
show '' "$app"
each_file show
[ -n "$prefix" ] && exit

say ''
case :$user_path: in
  *:"${client%/*}":*) ;;
  *) say "The folder of the bloodspace command isn't in your PATH. Add this line to ~/.zshrc or ~/.bashrc:
  export PATH=\"${client%/*}:\$PATH\"
Commands in the config need the full path $client, or this folder in [exec.env-vars]." ;;
esac
case $zsh in
  $homebrew/*) say "Completion works in new shells if you use Homebrew's: https://docs.brew.sh/Shell-Completion" ;;
  *) say "For completion in zsh, add this to ~/.zshrc before 'compinit':
  fpath=(\"${zsh%/*}\" \$fpath)
For completion in bash, add this to ~/.bashrc:
  source \"$bash\"" ;;
esac
say "If zsh doesn't complete, delete ~/.zcompdump and open a new shell."
say ''
if [ -z "$old_requirement" ]; then
  say "At the first start macOS asks for the Accessibility permission: System Settings > Privacy & Security > Accessibility."
elif [ "$old_requirement" != "$(requirement "$app")" ]; then
  say "The app's signature changed, so macOS asks for the Accessibility permission again. That happens
after each rebuild, unless you build with your own certificate: tools/build-app.sh --sign NAME."
fi
say "Start it with:
  open \"$app\""
