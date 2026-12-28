# Shared by install.sh and uninstall.sh. $program is the name for messages.
#
# The record of an installation has one line per item, with tabs between the fields:
#   app PATH, file SHA256 PATH, dir PATH (a folder that the installer created)

user_path=$PATH
# The system's own tools, whatever the user has installed.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset CDPATH BLOODSPACE_SOCKET AEROSPACE_SOCKET
tab=$(printf '\t')

say() { printf '%s\n' "$*"; }
warn() { printf '%s: %s\n' "$program" "$*" >&2; }
die() { warn "$@"; exit 1; }

[ "$(uname -s)" = Darwin ] || die "Bloodspace runs only on macOS"
[ "$(id -u)" != 0 ] || die "run this as yourself, without sudo"
[ -d "${HOME-}" ] || die "HOME isn't a folder"

# absolute PATH: refuses what would be dangerous or can't be written into the record.
absolute() {
  case $1 in
    *"$tab"* | *'
'*) die "a path can't contain a tab or a line break" ;;
    */../* | */.. | ../* | .. | */./* | */. ) die "write '$1' without '.' and '..'" ;;
    /) die "'/' can't be used here" ;;
    /*) say "${1%/}" ;;
    *) say "$PWD/${1%/}" ;;
  esac
}

# use_prefix [DIR]: where the record is.
use_prefix() {
  prefix=$1
  if [ -n "$prefix" ]; then
    record=$prefix/share/bloodspace/installed
  else
    record="$HOME/Library/Application Support/bloodspace/installed"
  fi
}

bundle_id() { plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist" 2>/dev/null; }
is_our_app() { [ -d "$1" ] && [ ! -L "$1" ] && [ "$(bundle_id "$1")" = bloodspace ]; }
hash_of() { shasum -a 256 <"$1" | cut -d ' ' -f 1; }
exists() { [ -e "$1" ] || [ -L "$1" ]; }

# Prints the recorded paths of a kind (app or dir).
recorded() { [ ! -f "$record" ] || awk -F '\t' -v kind="$1" '$1 == kind { print $2 }' "$record"; }

# An app is replaced in two renames. If the installer died between them, this brings the old app back.
repair_app() {
  local dir="$1"
  if is_our_app "$dir/.Bloodspace.app.old" && ! exists "$dir/Bloodspace.app"; then
    mv "$dir/.Bloodspace.app.old" "$dir/Bloodspace.app" && warn "brought back the app that an interrupted update left behind"
  fi
  rm -rf "${dir:?}/.Bloodspace.app.old" "${dir:?}/.Bloodspace.app.new"
}

# running [APP]...: prints the processes that run from one of the apps, however they were started,
# and without a prefix also any other Bloodspace of this user.
running() {
  local app
  {
    for app; do lsof -t -a -d txt -- "$app/Contents/MacOS/Bloodspace" 2>/dev/null; done
    [ -n "$prefix" ] || pgrep -x -U "$(id -u)" Bloodspace
  } | sort -un
}

# inside_prefix PATH: whether a path is below the prefix, also after links in it are followed.
inside_prefix() {
  local real
  [ -n "$prefix" ] || return 0
  real=$(cd -P "$(dirname "$1")" 2>/dev/null && pwd) || return 1
  case $real/ in "$(cd -P "$prefix" && pwd)"/*) ;; *) return 1 ;; esac
}

# may_remove KIND PATH [HASH]: whether the item is still what the installer put there.
may_remove() {
  case $2 in /*/*) ;; *) return 1 ;; esac
  case $2/ in */../*) return 1 ;; esac
  inside_prefix "$2" || return 1
  case $1 in
    app) [ "${2##*/}" = Bloodspace.app ] && is_our_app "$2" ;;
    file) [ -f "$2" ] && [ ! -L "$2" ] && [ "$(hash_of "$2")" = "$3" ] ;;
    dir) [ -d "$2" ] && [ ! -L "$2" ] ;;
  esac
}
