# Behaviour

What Bloodspace does, as seen from outside, and where it deliberately differs from AeroSpace. The commands
and config keys are in the [user guide](USER_GUIDE.md).

Everything here comes from the code and from tests on a fake macOS. It hasn't been seen on a real desktop yet.

Text and rules come from [AeroSpace](https://github.com/nikitabobko/AeroSpace), copyright Nikita Bobko, MIT
licence, see [LICENSE](../LICENSE). The comparison is with its commit `fa7f7c0`.

## Windows

- A new window becomes a tile right after the window that was used last on the focused workspace.
- Dialogs float: they keep their own place and size. So do windows without a working fullscreen button, with
  exceptions for some apps. Tooltips, menus and similar popups are left alone. The rules are in
  `wm/window_type.blood`.
- While the left mouse button is down, no new window is taken in. Some apps let you drag a tab out into a new
  window, and it gets its place when you drop it.
- Minimized windows, windows in macOS's own fullscreen and windows of hidden apps leave the layout, and join
  it again when they come back.
- If a title contains half of a character (a lone surrogate), that half is shown as U+FFFD, and the rest stays.
- When a window closes on the focused workspace, the focus goes to the window there that was used last.
- An app that doesn't answer within a second keeps its windows as they are. If its answer comes later and is
  news, Bloodspace looks again and uses it. So the windows of a slow app are managed too, only later.

## Workspaces

- A workspace exists as soon as a command names it. It disappears when it is empty, invisible and not in
  `persistent-workspaces`.
- Every monitor always shows one workspace.
- macOS knows nothing of these workspaces. The windows of invisible ones are moved into a bottom corner of
  their monitor, where one pixel stays on the screen (none for Zoom). It is the corner with the fewest other
  monitors around it.

## Monitors

- The top left corner of a monitor identifies it.
- When a monitor is unplugged, its workspaces move to the main one. They stay there when it comes back, unless
  the config assigns them to it.
- Monitors are numbered from left to right, then from top to bottom.

## Mouse

- Dragging a tile swaps it with the tile under the mouse. On another monitor it is inserted there.
- Resizing a tile changes the tiles next to it.
- A command that waits during a drag doesn't end the drag.
- A click on the empty desktop of another monitor focuses that monitor.

## Commands

- Commands run one after the other. If several wait, those of clients go first, then hotkeys, then the menu.
  A running refresh makes way for them.
- The exit code is 0 for success, 1 if a condition such as `test` is false, and 2 for a failure
  (`common/cmd.blood`).
- The client checks the arguments itself. `--help` and wrong arguments need no running server.
- While Bloodspace is disabled, all windows are visible, hotkeys are off, and only `enable`, `quit-server`
  and `subscribe` work.
- `on-window-detected` compares a title that can't be read as if it were empty. So the pattern `.*` matches it.
- Focus callbacks can change the focus, but that doesn't run them again.

## Config

- The first config is looked for in `~/.bloodspace.toml` and `$XDG_CONFIG_HOME/bloodspace/bloodspace.toml`
  (`~/.config` if the variable isn't set). Two files are an error. If there is none, AeroSpace's files at the
  same places count, and after them the built-in config (`wm/default_config.blood`).
- If a config has errors, a window lists them all. A running server keeps its old config, and a new one starts
  with the built-in config.

## Start and quit

- At the start, apps have ten seconds to answer instead of one, so that the windows of slow ones find their
  old places too.
- The windows stay on their monitors. If the focused workspace has more than three tiles, it
  starts as an accordion.
- Every way to quit does the same: the menu, `quit-server`, logout, and the signals SIGTERM, SIGINT and SIGHUP. A
  second one meanwhile is ignored.
- On quitting, every window goes to about the middle of the main monitor, as in AeroSpace. It gets the size
  that it had when Bloodspace found it, or the last size it had while it floated.
- The next start in the same login session restores the layout. After a crash it asks first.
- After a crash, a force quit or `kill -9`, a second process of the app, the
  [watchdog](ARCHITECTURE.md#the-watchdog), brings the windows back. Each goes to the middle of its own monitor, at the
  size that it had when Bloodspace found it. That works only if macOS lets the watchdog keep the Accessibility
  permission of the dead app, which only a real desktop can show.
- After a crash, the watchdog also opens a report in Console, unless the app was started in a terminal, which shows the
  message itself. A force quit or `kill -9` leaves the layout for the next
  start too, but there is nothing to report.
- The exit status is 0 after quitting, 2 if the app couldn't start, and 101 after a crash.

## Files

| File | Purpose |
|---|---|
| `/tmp/bloodspace-$USER.sock` | The socket. Only the user can open it |
| `/tmp/bloodspace-$USER.sock.lock` | Stops a second server. It stays |
| `/tmp/bloodspace-$USER.sock.restoring` | Makes a new start wait, at most 5 seconds, while the watchdog puts windows back. It stays |
| `/tmp/bloodspace-$USER.world.json` | The layout for the next start, which deletes it |
| `/tmp/bloodspace/bloodspace-runtime-error.txt` | The report of the last crash |

`BLOODSPACE_SOCKET` changes the path of the socket and, with it, of the two files next to it.

## Differences from AeroSpace

Only deliberate differences are listed. Any other difference is a bug.

To add one, add a row to the table of its topic, and a row to [CONFORMANCE.md](CONFORMANCE.md) with the
same file. `tools/check-docs.py` compares the two lists by the files in the last column.

### Names and files

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Config files | `~/.aerospace.toml` and the one below `$XDG_CONFIG_HOME` | Its own two places first, then AeroSpace's, so that its users keep their config | `wm/config_file.blood` |
| Path of the socket | Fixed for each user | `BLOODSPACE_SOCKET` can change it, for tests. The user's name comes from `$USER` or `$LOGNAME` | `common/protocol.blood` |
| Window and workspace for a command | `AEROSPACE_WINDOW_ID` and `AEROSPACE_WORKSPACE` | These work too, but the names with `BLOODSPACE_` win | `common/protocol.blood` |
| File of the saved layout | AeroSpace's own | Its own path. Window ids have an extra `windowId`, and whole numbers are written as `1.0` | `wm/persisted.blood` |

### Config

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Text of TOML syntax errors | Worded by its TOML library | The same form with the line number. Apart from the two commonest mistakes, the reason is worded by Blood's TOML package | `wm/config_parser.blood` |
| Order of the persistent workspaces that config version 1 finds in the bindings | Random | Sorted | `wm/config_parser.blood` |
| A config that isn't readable text | The reason has its own wording | The reason has Blood's wording | `wm/config_apply.blood` |
| Built-in config at the start | Always loaded before the user's | Loaded only if the user's can't be used, so that the login item isn't switched off and on | `wm/config_apply.blood` |
| Title of the message about several config files | Names a path | "Failed to parse the config". The text below lists the files | `wm/config_apply.blood` |
| Accents written as two characters inside scripts and environment variables | Stay as they are | Become one character, like in the whole config, so that names match however they are typed | `wm/config_apply.blood` |
| The config file is replaced or missing | Watched again only after a reload that worked. So it stops after a broken config is saved by renaming | Bloodspace watches whatever file has the path, and looks again every half second while there is none | `mac/watch.blood` |
| Parentheses in a command line | Any depth | At most 100 inside each other, so that no input can crash the app | `wm/shell_parser.blood` |

### Regular expressions

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Error for an invalid one | An unreadable internal error | The reason | `common/regex.blood` |
| `.` | Matches one visible character | Matches one code point. So `^.$` doesn't match an emoji that is made of several | `common/regex.blood` |
| `a**` and lookbehind | Rejected | Accepted. Everything that AeroSpace accepts is meant to work | `common/regex.blood` |

### Commands and the client

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Flags that exclude each other | The error names them in random order | Fixed order | `common/parse_cmd.blood` |
| `test-not --help` | Shows the usage of `test` | Shows the usage of `test-not` | `common/parse_cmd.blood` |
| `"windowId": 1.0` in a request | Accepted | Rejected. No client sends it | `common/protocol.blood` |
| Output that can't be written | Nothing is said | The client prints an error. `subscribe` ends also if the signal SIGPIPE is ignored | `cli/client.blood` |
| `exec-and-forget` when `/bin/bash` can't start | Exit code 2 | Exit code 0 | `wm/mac.blood` |
| `config --config-path` without a config file | Prints a path | An error, because the built-in config isn't a file | `wm/commands/config.blood` |
| `list-exec-env-vars` | Leaves out the variables for the window and workspace | Prints them if the command has them, under both names | `wm/commands/list_exec_env_vars.blood` |
| Messages about states that should be impossible | A long text for its bug tracker | One short sentence | `wm/commands/shared_messages.blood` |
| Names in the output of `debug-windows` | Its own names for nodes, and `file://` addresses | Our names for nodes, plain paths, and `duringBloodspaceStartup`. AeroSpace calls this output unstable | `wm/debug_hook.blood` |

### Windows, layout and focus

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| `swap` of a floating window and a tile | The tile gets the floating window's weight, a placeholder of -2 | It gets the weight 1 | `wm/place_window.blood` |
| A command interrupts the layout after another one | The next refresh moves the windows at its end | The next refresh starts with that layout, so windows get to their place sooner | `wm/session.blood` |
| `focus-follows-mouse` while a refresh waits | The refresh is cancelled | The refresh still runs | `wm/session.blood` |
| Focus changes during the start | Reported to the callbacks a little later | Never reported | `wm/startup.blood` |
| Changes of an app's main window | Noticed only with `experimental-native-tabs` | Always noticed | `mac/ax_app.blood` |
| Position of the mouse in a mouse event | As it was when the event arrived | As it is when the event is handled | `wm/mouse.blood` |
| A window without an id, in an app without a focused window | Counts as the app's focused window | Doesn't. This matters for telling windows from popups | `mac/ax_app.blood`, `wm/window_type.blood` |
| A focus request is cancelled after the window was raised | The app is still activated | It isn't, because a newer request follows | `mac/ax_app.blood` |
| The lock screen is hidden | Causes a refresh | Ignored, like all its notifications. No effect was found | `mac/workspace.blood` |

### Slow apps

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Time limit | One second for each request, and none for the sum | One second for all requests of a read | `mac/ax.blood` |
| An app that hangs | Holds up the refresh with each request | The read ends at its time limit, and the app keeps its windows as they are | `mac/jobs.blood`, `wm/refresh.blood` |
| An app that answers after the time limit | Is waited for | The read goes on in the background. If the windows changed, Bloodspace looks again, and the late answer counts for that look | `mac/jobs.blood` |
| Slow apps at the start | No limit for the sum of the requests | Ten seconds | `wm/session.blood`, `mac/ax.blood` |
| The state of a window can't be read in time | It counts as a normal window, so a minimized one would return to the layout | It stays where it is | `wm/layout_reason.blood` |
| Order in which apps are asked | One task for each app, started one after the other | All apps at once, in one batch | `mac/jobs.blood` |
| The class for tasks that wait for each other, and its tests | Used when several tasks need the same answer | Not needed, because a batch has one lock. The batches have tests of their own | `mac/jobs.blood`, `mac/jobs_tests.blood` |
| A notification that is registered already | Counts as a failure | Counts as success, because it arrives either way | `mac/ax_app.blood` |

### Monitors

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| A monitor gets another size at the same place | Keeps the old size until a monitor is added or removed | Uses the new size | `wm/monitors.blood` |
| The next workspace for a monitor belongs to another monitor | Crashes | Takes the next one that fits | `wm/monitors.blood` |
| macOS reports no monitor, or two at one corner | Crashes on two | Keeps the last ones, and ignores the second one at a corner | `wm/monitors.blood` |
| Monitors change while a command or refresh runs | It asks macOS each time | It works with a copy from its start | `wm/monitors.blood` |
| A monitor is added, removed or changed | Noticed when something else happens | Causes a refresh | `mac/screens.blood` |

### Menu bar and messages

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Item for sponsors | In the menu | Left out, because it asks for money for another project | `mac/ui_menu.blood` |
| An open menu | Follows changes | Shows them when it is opened again | `mac/ui_menu.blood` |
| Editor named in "Open config in ..." | The one for the config file that was found | The one for TOML files in general | `mac/ui_app.blood` |
| Names for which macOS has no symbol, such as `+5` | Asks macOS for a symbol that doesn't exist | Drawn as a box with text | `mac/ui_label.blood` |
| Colour of the label | White in dark mode, black in light mode | Set by macOS to fit the menu bar, except for a label with an emoji | `mac/ui_label.blood` |
| Text in the message window | Can be edited | Can only be read and copied | `mac/ui_windows.blood` |

### Clients and the socket

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| Size of a request | No limit | At most 64 MiB | `server/connection.blood` |
| A subscriber that doesn't read | No limit for what waits | Dropped with more than 1 MiB unread | `server/connection.blood` |
| Number of clients | No limit | At most 160, because macOS allows an app 256 open files. Beyond that, clients that were idle for 5 seconds are dropped | `server/sockets.blood` |
| Requests that wait while the server quits | The connection closes | They get "Bloodspace is quitting" and exit code 2 | `server/sockets.blood` |

### Start, quit and crash

| What | AeroSpace | Bloodspace | Code |
|---|---|---|---|
| A second server, or both apps at once | Not prevented | Bloodspace refuses to start and says why. The file `<socket>.lock` stays | `server/instance.blood` |
| Quitting while an app hangs | Waits for each of its windows, without a limit | Waits at most 3 seconds, and only once for each app. If quitting takes 10 seconds, the app ends and its [watchdog](ARCHITECTURE.md#the-watchdog) puts the windows back | `mac/host.blood`, `mac/ax.blood` |
| Layout after a crash | Saved during the crash | Saved as it was after the last session, because the core can't run after a trap | `mac/watchdog.blood` |
| Windows after a crash | Go to a place that is right only on the main monitor | Go to the middle of their own monitor, at the size they had when they were found | `mac/ax_restore.blood` |
| Crash report | Asks to report it to AeroSpace | Doesn't ask that, because it isn't AeroSpace's bug. It has a stack trace too. Nothing opens if the app runs in a terminal, which shows the message | `mac/crash.blood` |
| SIGHUP, such as from a closed terminal | Ends it without bringing windows back | Quits like SIGTERM | `mac/host.blood` |
| Exit status after a crash | Ended by a signal | 101 | `app_test/run.sh` |
| Start at login | Removes what old versions left | Nothing to remove, because there are no old versions | `mac/ui_app.blood` |
| Monitor with the focus after the start | Random | The main one | `wm/startup.blood` |
