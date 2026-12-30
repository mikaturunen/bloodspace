# Behaviour

What Bloodspace does, as seen from outside. The commands and config keys are in the
[user guide](USER_GUIDE.md). When a change alters something described here, change this document with it.

Everything here comes from the code and from tests on a fake macOS. The [checklist for a real
desktop](LIVE_RUN.md) isn't done yet.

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

- A tile that is alone on its workspace is centered at `single-window-max-width-percent` of the width. What is dropped or
  floats beside it counts as left or right of it.
- `single-window-full-width` gives such a tile the full width inside the outer gaps, on its workspace only. That ends with
  the next use of the command, when another tile is there at the end of a command line or refresh, and when the window
  closes or goes to another workspace. A new window that `on-window-detected` floats or sends away at once doesn't end it. It is
  never saved for the next start.

- The active window has a frame if its workspace shows at least two windows, tiles and floating ones together. A tile enlarged by
  `fullscreen` has none; a floating window keeps it. Clicks go through the frame. It follows the window while that moves, is
  covered by whatever covers the window, stays below the menu bar, and isn't shown in the `--read-only` mode or while disabled.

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

- With `key-mapping.alt = 'right'` or `'left'`, a press with only the other Option key goes to the app as if there were no shortcuts.
  With both keys down, the shortcut counts. A press that ran a shortcut never reaches an app, nor do its repeats and its end, and it
  runs the shortcut once, however long the key is down (`mac/key_tap.blood`).
- If macOS takes the Accessibility permission away meanwhile, the shortcuts with `alt` stop, and the menu shows it. They come back
  with the permission; the triangle stays until a restart.

## Config

- The first config is looked for in `~/.bloodspace.toml` and `$XDG_CONFIG_HOME/bloodspace/bloodspace.toml`
  (`~/.config` if the variable isn't set). Two files are an error. If there is none, a
  config of AeroSpace is used (see [SWITCHING.md](SWITCHING.md#your-config)), and after that the built-in
  config (`wm/default_config.blood`).
- If a config has errors, a window lists them all. A running server keeps its old config, and a new one starts
  with the built-in config.

## Start and quit

- At the start, apps have ten seconds to answer instead of one, so that the windows of slow ones find their
  old places too.
- The windows stay on their monitors. If the focused workspace has more than three tiles, it
  starts as an accordion.
- Every way to quit does the same: the menu, `quit-server`, logout, and the signals SIGTERM, SIGINT and SIGHUP. A
  second one meanwhile is ignored.
- On quitting, every window goes to about the middle of the main monitor. It gets the size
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

## Limits

| What | Limit | Code |
|---|---|---|
| Waiting for the answer of an app | One second for each look at all apps, ten at the start | `mac/ax.blood` |
| Quitting while an app hangs | About 3 seconds. After 10 seconds the app ends, and the watchdog puts the windows back | `mac/ax.blood`, `mac/host.blood` |
| Clients at the same time | 160. Beyond that, clients that were idle for 5 seconds are dropped | `server/sockets.blood` |
| Size of a request | 64 MiB | `server/connection.blood` |
| Events that a subscriber hasn't read | 1 MiB, then it is dropped | `server/connection.blood` |
| Parentheses inside each other in a command line | 100 | `wm/shell_parser.blood` |
