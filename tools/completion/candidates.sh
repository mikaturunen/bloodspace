# What can follow the words typed so far. The same code runs in bash, in zsh and, for fish, in sh.
# Call it in a subshell, because it changes shell options. `generate.py` fills in the two tables.
#
# `_bloodspace_usage COMMAND` prints one line per form of the command: its flags, " : " and its
# arguments. After a flag's `=` comes its value. A value or argument is a list such as `on|off` or
# `focused|<workspace>`, where `<...>` is looked up or anything. `+` stands for one or more, and `?`
# for a value that may be missing.

_bloodspace_commands() {
  cat <<'END'
@COMMANDS@
END
}

_bloodspace_usage() {
  case $1 in
@USAGE@
  esac
}

# Never prints an error, such as the one about a server that isn't running. Window titles can hold
# control characters.
_bloodspace_ask() {
  command bloodspace "$@" 2>/dev/null </dev/null | LC_ALL=C tr -d '\000-\010\013-\037\177'
}

_bloodspace_lookup() {
  case $1 in
    '<window-id>') _bloodspace_ask list-windows --all --format '%{window-id}%{tab}%{app-name} - %{window-title}' | grep '^[0-9]' ;;
    '<pid>') _bloodspace_ask list-apps --format '%{app-pid}%{tab}%{app-name}' | grep '^[0-9]' ;;
    '<app-bundle-id>') _bloodspace_ask list-apps --format '%{app-bundle-id}%{tab}%{app-name}' ;;
    '<monitor>') _bloodspace_ask list-monitors --format '%{monitor-id}%{tab}%{monitor-name}' ;;
    '<workspace>') _bloodspace_ask list-workspaces --monitor all --empty no ;;
    '<mode>') _bloodspace_ask config --get mode --keys ;;
    '<binding>')
      _bloodspace_ask config --get mode --keys | while IFS= read -r mode; do
        _bloodspace_ask config --get "mode.$mode.binding" --keys
      done ;;
    '<config-key>') _bloodspace_ask config --major-keys ;;
  esac
}

# Adds each choice of a list such as `on|off` to `found`.
_bloodspace_add() {
  local choice IFS='|'
  for choice in $1; do
    case $found in *" $choice "*) ;; *) found="$found$choice " ;; esac
  done
}

# _bloodspace_follow FORM WORDS...: adds what can come next, if the words fit this form.
_bloodspace_follow() {
  local flags=" ${1%% : *} " args=" ${1#* : }" value='' plain='' arg='' word='' used=' '
  shift
  for word; do
    if [ -z "$plain" ]; then
      case $word in
        --)
          plain=1 value=''
          args=${args# --}
          continue ;;
        -[0-9]*) ;;
        -?*)
          case $flags in
            *" $word "*) value='' ;;
            *" $word="*) value=${flags#*" $word="} value=${value%% *} ;;
            *) return ;;
          esac
          used="$used$word "
          continue ;;
      esac
    fi
    case $value in
      '') ;;
      *[+*]) value="${value%?}*"; continue ;;
      *\?) [ "$word" != "${value%?}" ] || { value=''; continue; }; value='' ;;
      *) value=''; continue ;;
    esac
    arg=${args# } arg=${arg%% *}
    case $arg in
      '') return ;;
      *'<'*) ;;
      *) case "|${arg%+}|" in *"|$word|"*) ;; *) return ;; esac ;;
    esac
    case $arg in *+) ;; *) args=${args#" $arg"} ;; esac
  done
  case $value in ?*) _bloodspace_add "${value%[+*?]}" ;; esac
  # A flag that needs a value gets nothing else.
  case $value in '' | *[*?]) ;; *) return ;; esac
  arg=${args# } arg=${arg%% *}
  _bloodspace_add "${arg%+}"
  [ -z "$plain" ] || return
  for word in $flags; do
    word=${word%%=*}
    # The parser refuses a repeated flag.
    case $used in *" $word "*) ;; *) _bloodspace_add "$word" ;; esac
  done
}

# _bloodspace_candidates CURRENT WORDS...: prints lines with a value and maybe a tab and a
# description. The words are those between the program and the current one.
_bloodspace_candidates() {
  [ -z "${ZSH_VERSION-}" ] || emulate -L sh
  set -f
  local current="$1" found=' ' form='' choice=''
  shift
  if [ $# = 0 ]; then
    _bloodspace_commands
    return
  fi
  local command="$1"
  shift
  while IFS= read -r form; do
    [ -z "$form" ] || _bloodspace_follow "$form" "$@"
  done <<END
$(_bloodspace_usage "$command")
END
  # Doesn't ask the server for values when a flag is typed.
  case $current in
    -*) ;;
    *) for choice in $found; do
        case $choice in
          '<'*) _bloodspace_lookup "$choice" ;;
          --?*) ;;
          *) printf '%s\n' "$choice" ;;
        esac
      done ;;
  esac
  case $current in
    '' | -*) for choice in $found; do case $choice in --?*) printf '%s\n' "$choice" ;; esac; done ;;
  esac
}
