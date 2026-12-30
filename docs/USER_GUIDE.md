# Bloodspace user guide

Bloodspace is a tiling window manager for macOS: it places your windows side by side so that they fill
the screen without overlapping, and you move between them with the keyboard.

- To install it and start it for the first time, read [INSTALL.md](INSTALL.md).
- For a first setup and habits that work, read [EFFECTIVE_USE.md](EFFECTIVE_USE.md).
- For details such as start, quit, files and limits, read [BEHAVIOR.md](BEHAVIOR.md).
- If you used AeroSpace before, read [SWITCHING.md](SWITCHING.md).

This guide is the reference: [concepts](#concepts), [commands](#commands), [config](#configuration),
[config keys](#config-keys), [callbacks](#callbacks), [the command language](#command-language),
[scripting](#scripting), [environment variables](#environment-variables) and [the menu](#menu).

Bloodspace has been tested against a simulated macOS, and hardly on real desktops yet. If something here
doesn't match what you see, that is worth reporting.

## Concepts

### Workspaces

A **workspace** is a named set of windows, such as `1`, `2` or `W`. Each monitor shows one workspace at a
time. Switching to another workspace swaps all windows on that monitor at once, without an animation.

Workspaces belong to Bloodspace and have nothing to do with the Spaces of macOS. Use a single macOS Space
(or one for each monitor) and switch workspaces instead.

A workspace exists as soon as you use its name. An empty one disappears when you leave it, unless it is
listed in `persistent-workspaces`.

Names can't be empty, contain a comma or white space, or start with `_` or `-`. These names are
reserved: `focused`, `non-focused`, `visible`, `invisible`, `non-visible`, `active`, `non-active`,
`inactive`, `back-and-forth`, `back_and_forth`, `previous`, `prev`, `next`, `monitor`, `monitors`,
`workspace`, `workspaces`, `all`, `none`, `mouse`, `target`.

**Where hidden windows go.** macOS has no official way to hide a single window. Bloodspace moves the
windows of hidden workspaces into a bottom corner of the screen, where one pixel stays visible. They come
back when you switch to their workspace, and also when you disable or quit Bloodspace.

### The tree

The windows of a workspace form a tree. The windows are the leaves. Everything above them is a
**container**, which holds windows and other containers. Every workspace has one root container.

```text
h_tiles                  the root container: its children stand side by side
├── window 1             the left half
└── v_tiles              the right half: its children are stacked
    ├── window 2         top right
    └── window 3         bottom right
```

A container has a **layout** and an **orientation**, which together give four kinds:

| Layout | What you see |
|---|---|
| `h_tiles` | Windows side by side |
| `v_tiles` | Windows above each other |
| `h_accordion` | One window in front. The edges of its neighbours show on the left and right |
| `v_accordion` | One window in front. The edges of its neighbours show at the top and bottom |

An **accordion** is like a stack of cards: every window gets almost all of the space. You go through it
with `focus left` and `focus right`, or with `focus up` and `focus down` in a vertical one.

"The layout of a window" means the layout of the container that it is in.

You change the tree with [`move`](#move), [`join-with`](#join-with) and [`layout`](#layout).

### Normalization

Bloodspace tidies the tree after every change. Both rules are on by default:

1. A container with a single child is replaced by that child. The root may have a single window.
   (`enable-normalization-flatten-containers`)
2. A container inside another one gets the opposite orientation.
   (`enable-normalization-opposite-orientation-for-nested-containers`)

Because of these rules, you can tell the tree from what you see on the screen. Leave them on unless you
want the behaviour of the i3 window manager for Linux.

### Floating windows

A **floating** window isn't part of the tiles. It keeps its own size and place above them. Dialogs, and
windows that can't go fullscreen, float by default. Any window can switch:

```sh
bloodspace layout floating tiling
```

`focus` reaches floating windows too. For the purpose of directions, a floating window belongs to the
smallest container under its centre. `move` and `resize` don't work on floating windows. Use the mouse.

If Bloodspace floats or tiles the windows of an app wrongly, correct it with an
[`on-window-detected`](#on-window-detected) callback.

### Monitors

All monitors share the same workspaces. Each monitor shows a different one: these are the **visible**
workspaces, and one of them is **focused**.

Every workspace belongs to a monitor, also while it is hidden or empty. At first that is the main monitor.
When you switch to a workspace, it appears on its own monitor and gets the focus. To change that:

- [`move-workspace-to-monitor`](#move-workspace-to-monitor) moves a workspace to another monitor.
- [`summon-workspace`](#summon-workspace) brings a workspace to the monitor that you are using.
- `workspace-to-monitor-force-assignment` ties a workspace to a monitor for good.

Commands and config keys name monitors with a **monitor pattern**:

| Pattern | Monitor |
|---|---|
| `main` | The main monitor, as chosen in System Settings > Displays |
| `secondary` | The other one, if there are exactly two |
| `1`, `2`, ... | Counted from left to right |
| any other text | The first whose name contains the text. It is a regular expression, and case doesn't matter |

**Arrange your monitors so that each has a free bottom corner** (System Settings > Displays > Arrange).
Otherwise the windows of hidden workspaces show up on the neighbouring monitor.

### Modes

A **mode** is a set of keyboard shortcuts. Only one mode is active, and `main` is the one at the start.
With a second mode you can reuse simple keys for a while. This one resizes windows with single letters:

```toml
[mode.main.binding]
alt-r = 'mode resize'

[mode.resize.binding]
h = 'resize width -50'
l = 'resize width +50'
esc = 'mode main'
```

Always bind a key that leads back to `main`. The menu bar shows the first letter of the active mode, such
as `(R)`, unless it is `main`.

### Mouse

- Drag a tile onto another tile to swap them, or onto another monitor to move it there.
- Drag the edge of a tile to resize it. Its neighbours adjust.
- Drag a floating window to another monitor, and it joins the workspace there.
- Click an empty part of another monitor to focus its workspace.

## Commands

Run a command from a shortcut in the config, or from a terminal with the `bloodspace` client:

```sh
bloodspace focus left
```

All commands accept `-h` and `--help`, except `exec-and-forget`. `--` ends the flags, for an argument
that looks like one.

A command acts on the focused window or workspace, unless `--window-id`, `--workspace` or a
[callback](#which-window-a-command-acts-on) says otherwise.

The exit code is 0 for success and 2 for an error. `test`, `test-not` and `false` exit with 1 if the
condition doesn't hold. A command that has nothing to do, such as switching to the workspace that you are
on, succeeds. With `--fail-if-noop` ("no operation") it fails.

| For | Commands |
|---|---|
| Focus | [`focus`](#focus), [`focus-back-and-forth`](#focus-back-and-forth), [`focus-monitor`](#focus-monitor), [`workspace`](#workspace), [`workspace-back-and-forth`](#workspace-back-and-forth), [`summon-workspace`](#summon-workspace) |
| Moving | [`move`](#move), [`swap`](#swap), [`move-node-to-workspace`](#move-node-to-workspace), [`move-node-to-monitor`](#move-node-to-monitor), [`move-workspace-to-monitor`](#move-workspace-to-monitor), [`move-mouse`](#move-mouse) |
| Layout | [`layout`](#layout), [`join-with`](#join-with), [`split`](#split), [`resize`](#resize), [`balance-sizes`](#balance-sizes), [`flatten-workspace-tree`](#flatten-workspace-tree), [`fullscreen`](#fullscreen), [`single-window-full-width`](#single-window-full-width) |
| Windows and macOS | [`close`](#close), [`close-all-windows-but-current`](#close-all-windows-but-current), [`macos-native-fullscreen`](#macos-native-fullscreen), [`macos-native-minimize`](#macos-native-minimize), [`volume`](#volume), [`exec-and-forget`](#exec-and-forget) |
| Bloodspace itself | [`enable`](#enable), [`mode`](#mode), [`reload-config`](#reload-config), [`quit-server`](#quit-server), [`config`](#config), [`trigger-binding`](#trigger-binding), [`run-callback`](#run-callback) |
| Queries | [`list-windows`](#list-windows), [`list-workspaces`](#list-workspaces), [`list-monitors`](#list-monitors), [`list-apps`](#list-apps), [`list-modes`](#list-modes), [`list-exec-env-vars`](#list-exec-env-vars), [`debug-windows`](#debug-windows), [`subscribe`](#subscribe) |
| Scripting | [`eval`](#eval), [`echo`](#echo), [`test`](#test), [`test-not`](#test-not), [`true`](#true), [`false`](#false) |

### `balance-sizes`

```text
USAGE: balance-sizes [-h|--help] [--workspace <workspace>]
```

Gives all windows of a tiles container the same size, in every container of the workspace.

| Flag | Meaning |
|---|---|
| `--workspace <workspace>` | Use this workspace instead of the focused one |

### `close`

```text
USAGE: close [-h|--help] [--quit-if-last-window] [--window-id <window-id>]
```

Closes the window, as its red button does.

| Flag | Meaning |
|---|---|
| `--quit-if-last-window` | Quit the app if this is its last window |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `close-all-windows-but-current`

```text
USAGE: close-all-windows-but-current [-h|--help] [--quit-if-last-window]
```

Closes all other windows of the focused workspace.

| Flag | Meaning |
|---|---|
| `--quit-if-last-window` | Quit an app if this closes its last window |

### `config`

```text
USAGE: config [-h|--help] --get <name> [--json] [--keys]
   OR: config [-h|--help] --major-keys
   OR: config [-h|--help] --all-keys
   OR: config [-h|--help] --config-path
```

Shows the config that is in use. Only the keys below `mode` are available.

| Flag | Meaning |
|---|---|
| `--get <name>` | Print the value of a key, such as `mode.main.binding.alt-h`. `.` is everything |
| `--json` | With `--get`: print JSON. Needed for a value that has keys of its own |
| `--keys` | With `--get`: print only the names of the keys in it |
| `--major-keys` | Print the most important names for `--get` |
| `--all-keys` | Print all names for `--get` |
| `--config-path` | Print the path of the config file. Fails if there is none and the built-in config is in use |

```sh
bloodspace config --get mode --keys
bloodspace config --get mode.main.binding --json
```

### `debug-windows`

```text
USAGE: debug-windows [-h|--help] [--window-id <window-id>]
```

Prints what macOS tells about a window. Use it to report a window that is tiled or floats wrongly. Run it
once to start recording, focus the window, and run it again to get the result. The output can change
between versions, so don't use it in scripts.

| Flag | Meaning |
|---|---|
| `--window-id <window-id>` | Print this window at once, without recording |

### `echo`

```text
USAGE: echo [-h|--help] [--stderr] [--window-id <window-id>] -- <string>...
```

Prints each argument on its own line. An argument can have [format variables](#format-variables), which
describe the focused window. The `--` is required.

| Flag | Meaning |
|---|---|
| `--stderr` | Print to stderr instead of stdout |
| `--window-id <window-id>` | Use this window instead of the focused one |

```sh
bloodspace echo -- '%{window-title}'
```

### `enable`

```text
USAGE: enable [-h|--help] toggle
   OR: enable [-h|--help] on [--fail-if-noop]
   OR: enable [-h|--help] off [--fail-if-noop]
```

`enable off` pauses Bloodspace. Its shortcuts stop working, it leaves windows alone, and the windows of
hidden workspaces return to the screen. While it is off, only `enable`, `quit-server` and
`subscribe` work.
`enable on` arranges the windows again.

| Flag | Meaning |
|---|---|
| `--fail-if-noop` | Fail if it is on or off already. Not with `toggle` |

### `eval`

```text
USAGE: eval [-h|--help] [--stdin] [--] <bloodspace-shell-expr>
```

Runs a line of the [command language](#command-language). This is faster than several calls of the
client, and nothing else can happen in between. The line can't contain `eval`, `subscribe` or
`exec-and-forget`.

| Flag | Meaning |
|---|---|
| `--stdin` | Give the client's stdin to the line. Without it, stdin is ignored |

```sh
bloodspace eval 'echo -- a b c | workspace --wrap-around --stdin next'
```

### `exec-and-forget`

```text
USAGE: exec-and-forget <bash-script>
```

Runs a script with bash and doesn't wait for it. Its output and exit code are ignored.

It works only in the config, and must be the first word of the text. Everything after it goes to bash
unchanged, including `;` and `&&`. To run Bloodspace commands as well, use an array:

```toml
[mode.main.binding]
alt-shift-enter = 'exec-and-forget open -n /System/Applications/Utilities/Terminal.app'
cmd-alt-enter = ['workspace T', 'exec-and-forget open -a Terminal']
```

### `false`

```text
USAGE: false [-h|--help]
```

Does nothing and exits with 1.

### `flatten-workspace-tree`

```text
USAGE: flatten-workspace-tree [-h|--help] [--workspace <workspace>]
```

Puts all tiled windows of the workspace straight into its root container. Use it when the layout has
become a mess and you want to start again.

| Flag | Meaning |
|---|---|
| `--workspace <workspace>` | Use this workspace instead of the focused one |

### `focus`

```text
USAGE: focus [-h|--help] [--ignore-floating] [--wrap-around]
             [--boundaries <boundary>] [--boundaries-action <action>]
             [--fail-if-fullscreen] [--fail-if-macos-native-fullscreen]
             (left|down|up|right)
   OR: focus [-h|--help] [--ignore-floating] [--wrap-around]
             [--boundaries <boundary>] [--boundaries-action <action>]
             (dfs-next|dfs-prev)
   OR: focus [-h|--help] --window-id <window-id>
   OR: focus [-h|--help] --dfs-index <dfs-index>
```

Focuses another window:

- `left`, `down`, `up`, `right`: the nearest one in this direction.
- `dfs-next`, `dfs-prev`: the next or previous one in the order of the tree, from left to right and from
  top to bottom ("dfs" is short for depth-first search).

| Flag | Meaning |
|---|---|
| `--boundaries <boundary>` | Where the edge is: `workspace` (the default), or `all-monitors-outer-frame`, so that you can go on to the next monitor |
| `--boundaries-action <action>` | What to do at the edge: `stop` (the default), `fail`, `wrap-around-the-workspace` or `wrap-around-all-monitors`. The last one needs `--boundaries all-monitors-outer-frame` |
| `--wrap-around` | Short for `--boundaries-action wrap-around-the-workspace`. Not together with the two flags above |
| `--ignore-floating` | Skip floating windows |
| `--fail-if-fullscreen` | Fail if the current window is fullscreen through the `fullscreen` command. Only with a direction |
| `--fail-if-macos-native-fullscreen` | Fail if the current window is in macOS's own fullscreen. Only with a direction |
| `--window-id <window-id>` | Focus this window. No other argument is allowed |
| `--dfs-index <dfs-index>` | Focus the window with this number in the order of the tree, counted from 0. No other argument is allowed |

```sh
bloodspace focus --boundaries all-monitors-outer-frame right
```

### `focus-back-and-forth`

```text
USAGE: focus-back-and-forth [-h|--help]
```

Switches between the current and the previous window or empty workspace. It fails if the previous window
is closed. To go back to the previous workspace in that case:

```toml
[mode.main.binding]
alt-tab = 'focus-back-and-forth || workspace-back-and-forth'
```

### `focus-monitor`

```text
USAGE: focus-monitor [-h|--help] [--wrap-around] (left|down|up|right)
   OR: focus-monitor [-h|--help] [--wrap-around] (next|prev)
   OR: focus-monitor [-h|--help] [--] <monitor-pattern>...
```

Focuses the workspace that another monitor shows. The target is a direction, `next` or `prev` in the order
from left to right, or one or more [monitor patterns](#monitors), of which the first match counts.

| Flag | Meaning |
|---|---|
| `--wrap-around` | Go on at the other end after the last monitor. Not with a pattern |

### `fullscreen`

```text
USAGE: fullscreen [-h|--help]     [--window-id <window-id>] [--no-outer-gaps]
   OR: fullscreen [-h|--help] on  [--window-id <window-id>] [--no-outer-gaps] [--fail-if-noop]
   OR: fullscreen [-h|--help] off [--window-id <window-id>] [--fail-if-noop]
```

Lets the window fill its workspace, above the other windows. This isn't macOS's fullscreen, so there is no
animation. It ends when you focus another tile of the workspace. Without `on` or `off` it toggles.

| Flag | Meaning |
|---|---|
| `--no-outer-gaps` | Cover the outer gaps too. Not with `off` |
| `--fail-if-noop` | Fail if there is nothing to change. Needs `on` or `off` |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `join-with`

```text
USAGE: join-with [-h|--help] [--window-id <window-id>] (left|down|up|right)
```

Puts the window and its neighbour in this direction into a new container with the opposite orientation.

```text
h_tiles                             h_tiles
├── window 1                        ├── window 1
├── window 2 (focused)      ->      └── v_tiles
└── window 3                            ├── window 2 (focused)
                                        └── window 3
              after: join-with right
```

If the neighbour is a container already, the window moves into it.

| Flag | Meaning |
|---|---|
| `--window-id <window-id>` | Use this window instead of the focused one |

### `layout`

```text
USAGE: layout [-h|--help] [--window-id <window-id>|--workspace <workspace>]
              [--root] [--fail-if-noop]
              (<target-layout>)...
   OR: layout [-h|--help] --for-next-detected-window (tiling|floating)
```

Changes the layout of the container that the window is in, or makes the window float.

| Layout | Effect |
|---|---|
| `h_tiles`, `v_tiles`, `h_accordion`, `v_accordion` | Set layout and orientation |
| `tiles`, `accordion` | Set the layout and keep the orientation |
| `horizontal`, `vertical` | Set the orientation and keep the layout |
| `floating`, `tiling` | Make the window float, or put it back among the tiles |

With several layouts, the first one that isn't active yet is used. That makes toggles:

```toml
[mode.main.binding]
alt-slash = 'layout tiles horizontal vertical'  # tiles first, then switch the orientation
alt-comma = 'layout accordion horizontal vertical'
alt-shift-f = 'layout floating tiling'
```

| Flag | Meaning |
|---|---|
| `--root` | Change the root container of the workspace. Not with `floating` or `tiling` |
| `--workspace <workspace>` | Use this workspace. Needs `--root` |
| `--window-id <window-id>` | Use this window instead of the focused one. Not with `--workspace` |
| `--fail-if-noop` | Fail if the layout is active already. Allows only one layout |
| `--for-next-detected-window` | Change nothing now, and give the next new window this layout. Allows only `floating` or `tiling`, and no other flag |

### `list-apps`

```text
USAGE: list-apps [-h|--help] [--macos-native-hidden [no]] [--format <output-format>] [--count] [--json]
```

Lists the running apps with process id, bundle id and name. The bundle id is what you need for
[`on-window-detected`](#on-window-detected).

| Flag | Meaning |
|---|---|
| `--macos-native-hidden [no]` | Only apps that are hidden with cmd-h, or with `no` only the others |
| `--format <output-format>` | See [output of the list commands](#output-of-the-list-commands) |
| `--count` | Print only how many there are |
| `--json` | Print JSON |

### `list-exec-env-vars`

```text
USAGE: list-exec-env-vars [-h|--help]
```

Prints the environment variables that `exec-and-forget` and `exec-on-workspace-change` give to programs.

### `list-modes`

```text
USAGE: list-modes [-h|--help] [--current] [--count] [--json]
```

Lists the modes of the config.

| Flag | Meaning |
|---|---|
| `--current` | Print only the active mode |
| `--count` | Print only how many there are. Not with `--current` or `--json` |
| `--json` | Print JSON |

### `list-monitors`

```text
USAGE: list-monitors [-h|--help] [--focused [no]] [--mouse [no]] [--format <output-format>] [--count] [--json]
```

Lists the monitors from left to right.

| Flag | Meaning |
|---|---|
| `--focused [no]` | Only the focused monitor, or with `no` only the others |
| `--mouse [no]` | Only the monitor with the mouse, or with `no` only the others |
| `--format <output-format>` | See [output of the list commands](#output-of-the-list-commands) |
| `--count` | Print only how many there are |
| `--json` | Print JSON |

### `list-windows`

```text
USAGE: list-windows [-h|--help] (--workspace <workspace>...|--monitor <monitor>...)
                    [--monitor <monitor>...] [--workspace <workspace>...]
                    [--pid <pid>] [--app-bundle-id <app-bundle-id>] [--format <output-format>]
                    [--count] [--json]
   OR: list-windows [-h|--help] --all [--format <output-format>] [--count] [--json]
   OR: list-windows [-h|--help] --focused [--format <output-format>] [--count] [--json]
```

Lists windows, sorted by app name and title. You have to say which: `--all`, `--focused`, `--workspace` or
`--monitor`. The filters can be combined, but `--all` and `--focused` stand alone.

| Flag | Meaning |
|---|---|
| `--all` | All windows. The same as `--monitor all` |
| `--focused` | The focused window. Fails if there is none |
| `--workspace <workspace>...` | Windows on these workspaces. `focused` and `visible` work as names too |
| `--monitor <monitor>...` | Windows on these monitors: a number from the left, `focused`, `mouse` or `all` |
| `--pid <pid>` | Windows of the app with this process id |
| `--app-bundle-id <app-bundle-id>`, old name `--app-id` | Windows of the app with this bundle id |
| `--format <output-format>` | See [output of the list commands](#output-of-the-list-commands) |
| `--count` | Print only how many there are |
| `--json` | Print JSON |

### `list-workspaces`

```text
USAGE: list-workspaces [-h|--help] --monitor <monitor>... [--visible [no]] [--empty [no]] [--format <output-format>] [--count] [--json]
   OR: list-workspaces [-h|--help] --all [--format <output-format>] [--count] [--json]
   OR: list-workspaces [-h|--help] --focused [--format <output-format>] [--count] [--json]
```

Lists workspaces by name. You have to say which: `--all`, `--focused` or `--monitor`.

| Flag | Meaning |
|---|---|
| `--all` | All workspaces. The same as `--monitor all` |
| `--focused` | Only the focused workspace |
| `--monitor <monitor>...` | Workspaces of these monitors: a number from the left, `focused`, `mouse` or `all` |
| `--visible [no]` | With `--monitor`: only visible ones, or with `no` only hidden ones |
| `--empty [no]` | With `--monitor`: only those without windows, or with `no` only those that have some |
| `--format <output-format>` | See [output of the list commands](#output-of-the-list-commands) |
| `--count` | Print only how many there are |
| `--json` | Print JSON |

```sh
bloodspace list-workspaces --monitor focused --empty no
```

### `macos-native-fullscreen`

```text
USAGE: macos-native-fullscreen [-h|--help] [--window-id <window-id>]
   OR: macos-native-fullscreen [-h|--help] [--window-id <window-id>] [--fail-if-noop] on
   OR: macos-native-fullscreen [-h|--help] [--window-id <window-id>] [--fail-if-noop] off
```

Turns macOS's own fullscreen on or off, as the green button does. macOS puts the window into a Space of
its own, with an animation. [`fullscreen`](#fullscreen) is usually the better choice.

| Flag | Meaning |
|---|---|
| `--fail-if-noop` | Fail if there is nothing to change. Needs `on` or `off` |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `macos-native-minimize`

```text
USAGE: macos-native-minimize [-h|--help] [--window-id <window-id>]
```

Minimizes the window into the Dock. The command can't bring it back. Click it in the Dock.

| Flag | Meaning |
|---|---|
| `--window-id <window-id>` | Use this window instead of the focused one |

### `mode`

```text
USAGE: mode [-h|--help] [--] <binding-mode>
```

Activates a [mode](#modes). A name that isn't in the config is accepted too, and then no shortcut works.
Run `bloodspace mode main` in a terminal to get out.

### `move`

```text
USAGE: move [-h|--help] [--window-id <window-id>] [--boundaries <boundary>]
            [--boundaries-action <boundary-action>] [--fail-if-fullscreen]
            [--fail-if-macos-native-fullscreen] (left|down|up|right)
```

Moves the window in a direction: past a neighbouring window, or into a neighbouring container.

```text
h_tiles                             h_tiles
├── window 1                        ├── window 1
├── window 2 (focused)      ->      └── v_tiles
└── v_tiles                             ├── window 3
    ├── window 3                        ├── window 2 (focused)
    └── window 4                        └── window 4
              after: move right
```

At the edge of the workspace, a new root container is made, with the window on the side you moved it to:

```text
h_tiles                             v_tiles
├── window 1                        ├── window 2 (focused)
├── window 2 (focused)      ->      └── h_tiles
└── window 3                            ├── window 1
                                        └── window 3
              after: move up
```

| Flag | Meaning |
|---|---|
| `--boundaries <boundary>` | Where the edge is: `workspace` (the default), or `all-monitors-outer-frame`, so that the window can go on to the next monitor |
| `--boundaries-action <boundary-action>` | What to do at the edge: `create-implicit-container` (the default, shown above), `stop` or `fail` |
| `--fail-if-fullscreen` | Fail if the window is fullscreen through the `fullscreen` command |
| `--fail-if-macos-native-fullscreen` | Fail if the window is in macOS's own fullscreen |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `move-mouse`

```text
USAGE: move-mouse [-h|--help] [--fail-if-noop] <mouse-position>
```

Moves the mouse pointer to the centre of something:

| Position | Effect |
|---|---|
| `monitor-lazy-center` | The focused monitor, unless the mouse is on it already |
| `monitor-force-center` | The focused monitor |
| `window-lazy-center` | The focused window, unless the mouse is on it already |
| `window-force-center` | The focused window |

The two for windows fail if no window is focused.

| Flag | Meaning |
|---|---|
| `--fail-if-noop` | Fail if the mouse is there already. Only with the two `lazy` positions |

### `move-node-to-monitor`

```text
USAGE: move-node-to-monitor [-h|--help] [--window-id <window-id>] [--focus-follows-window]
                            [--wrap-around] (left|down|up|right|next|prev)
   OR: move-node-to-monitor [-h|--help] [--window-id <window-id>] [--focus-follows-window]
                            [--fail-if-noop] [--] <monitor-pattern>...
```

Moves the window to the workspace that another monitor shows. The target works as in
[`focus-monitor`](#focus-monitor).

| Flag | Meaning |
|---|---|
| `--focus-follows-window` | Keep the focus on the window. Without it, the focus stays on the old workspace |
| `--wrap-around` | Go on at the other end after the last monitor. Not with a pattern |
| `--fail-if-noop` | Fail if the window is on that monitor already. Only with a pattern |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `move-node-to-workspace`

```text
USAGE: move-node-to-workspace [-h|--help] [--focus-follows-window] [--wrap-around]
                              [--stdin|--no-stdin]
                              (next|prev)
   OR: move-node-to-workspace [-h|--help] [--focus-follows-window] [--fail-if-noop]
                              [--window-id <window-id>] [--] <workspace-name>
```

Moves the window to another workspace. `next` and `prev` work as in [`workspace`](#workspace).

| Flag | Meaning |
|---|---|
| `--focus-follows-window` | Keep the focus on the window. Without it, the focus stays on the old workspace |
| `--wrap-around` | With `next` or `prev`: go on at the other end of the list |
| `--stdin` | With `next` or `prev`: read the list of workspaces from stdin |
| `--no-stdin` | With `next` or `prev`: use the workspaces of the focused monitor |
| `--fail-if-noop` | Fail if the window is on that workspace already. Only with a name |
| `--window-id <window-id>` | Use this window instead of the focused one. Only with a name |

### `move-workspace-to-monitor`

```text
USAGE: move-workspace-to-monitor [-h|--help] [--workspace <workspace>] [--wrap-around] (left|down|up|right)
   OR: move-workspace-to-monitor [-h|--help] [--workspace <workspace>] [--wrap-around] (next|prev)
   OR: move-workspace-to-monitor [-h|--help] [--workspace <workspace>] [--] <monitor-pattern>...
```

Moves a workspace with all its windows to another monitor. The target works as in
[`focus-monitor`](#focus-monitor). It fails for a workspace that
`workspace-to-monitor-force-assignment` ties to a different monitor.

| Flag | Meaning |
|---|---|
| `--workspace <workspace>` | Use this workspace instead of the focused one |
| `--wrap-around` | Go on at the other end after the last monitor. Not with a pattern |

### `quit-server`

```text
USAGE: quit-server [-h|--help]
```

Quits Bloodspace, like "Quit Bloodspace" in the menu. All windows return to the middle of the screen, with
the size they had when Bloodspace first saw them. It also works while Bloodspace is disabled.

### `reload-config`

```text
USAGE: reload-config [-h|--help] [--no-gui] [--dry-run] [--warnings-as-errors]
```

Reads the config again. If it can't be read at all, the old config stays in use. If only some keys are
wrong, the rest is used. Errors go to stdout and warnings to stderr, a window shows the errors, and the
exit code is 2 if there is an error.

| Flag | Meaning |
|---|---|
| `--no-gui` | Don't open a window |
| `--dry-run` | Only check the config |
| `--warnings-as-errors` | Treat warnings as errors |

### `resize`

```text
USAGE: resize [-h|--help] [--window-id <window-id>] (smart|smart-opposite|width|height) [+|-]<number>
```

Changes the size of a tile. The neighbours give or take the space. `+50` makes it 50 points larger, `-50`
smaller, and `800` sets the size.

| Dimension | Changes |
|---|---|
| `width` | The width |
| `height` | The height |
| `smart` | The width among windows side by side, the height among stacked ones |
| `smart-opposite` | The other one |

| Flag | Meaning |
|---|---|
| `--window-id <window-id>` | Use this window instead of the focused one |

### `run-callback`

```text
USAGE: run-callback [-h|--help] [--for-every-window|--window-id <window-id>] on-window-detected
   OR: run-callback [-h|--help] (on-focus-changed|on-focused-monitor-changed)
```

Runs a [callback](#callbacks) of the config now, and prints what its commands print. After you change the
rules for new windows, this applies them to the windows that are already open:

```sh
bloodspace run-callback --for-every-window on-window-detected
```

The callback is `on-window-detected`, `on-focus-changed` or `on-focused-monitor-changed`. The exit code is
that of the callback, and 2 if no `on-window-detected` rule matches.

| Flag | Meaning |
|---|---|
| `--for-every-window` | Run it for all windows. Only for `on-window-detected`, and not with `--window-id` |
| `--window-id <window-id>` | Use this window instead of the focused one. Only for `on-window-detected` |

### `single-window-full-width`

```text
USAGE: single-window-full-width [-h|--help] [--workspace <workspace>] [--fail-if-noop]
   OR: single-window-full-width [-h|--help] [--workspace <workspace>] [--fail-if-noop] (on|off)
```

Lets the only tile of the workspace use the full width, although
[`single-window-max-width-percent`](#a-single-window) makes it narrower. The outer gaps stay. Without `on` or `off` it
toggles. With several tiles, or none, it does nothing. It does nothing either if the window has the full width already,
because of the config or of [`fullscreen`](#fullscreen).

The window goes back to the configured width when

- you run the command again,
- another tile joins it, also if that one leaves again,
- it closes or goes to another workspace, or Bloodspace quits.

It keeps the full width while you are on other workspaces, and when it comes back from being minimized, hidden or in
macOS's own fullscreen, unless another tile took its place meanwhile. Floating windows don't count.

| Flag | Meaning |
|---|---|
| `--workspace <workspace>` | Use this workspace instead of the focused one |
| `--fail-if-noop` | Fail if there is nothing to change. Also allowed without `on` or `off` |

### `split`

```text
USAGE: split [-h|--help] [--window-id <window-id>] (horizontal|vertical|opposite)
```

Prefer [`join-with`](#join-with). `split` exists for people who come from i3, and works only with
`enable-normalization-flatten-containers = false`. It puts the window alone into a new container with the
orientation `horizontal`, `vertical` or `opposite` to its parent. If the window is alone already, it turns
its container.

| Flag | Meaning |
|---|---|
| `--window-id <window-id>` | Use this window instead of the focused one |

### `subscribe`

```text
USAGE: subscribe [-h|--help] [--all] [--no-send-initial] [<event>...]
```

Prints a line of JSON whenever something happens, until you stop it with ctrl-c. It works only from the
client. See [events](#events).

| Flag | Meaning |
|---|---|
| `--all` | All events. Instead of naming them |
| `--no-send-initial` | Don't start with the current state |

### `summon-workspace`

```text
USAGE: summon-workspace [-h|--help] [--fail-if-noop] [--] <workspace>
```

Shows the workspace on the focused monitor and focuses it, wherever it was before. With one monitor it is
the same as [`workspace`](#workspace).

| Flag | Meaning |
|---|---|
| `--fail-if-noop` | Fail if the focused monitor shows the workspace already |

### `swap`

```text
USAGE: swap [-h|--help] [--window-id <window-id>] [--swap-focus]
            [--wrap-around] (left|down|up|right|dfs-next|dfs-prev)
```

Exchanges the window with another one. The target works as in [`focus`](#focus). It fails if there is no
window in that direction.

| Flag | Meaning |
|---|---|
| `--swap-focus` | Focus the other window afterwards |
| `--wrap-around` | Go on at the other side of the workspace |
| `--window-id <window-id>` | Use this window instead of the focused one |

### `test`

```text
USAGE: test [-h|--help] <lhs> = <rhs>
   OR: test [-h|--help] <lhs> ~= <rhs>
```

Compares a [format variable](#format-variables) of the window with a value. It exits with 0 if the
comparison is true, 1 if it is false, and 2 after an error.

- `=` compares a text, a number, or `true` and `false`.
- `~=` checks whether a text contains a regular expression. Case doesn't matter.

```sh
bloodspace test '%{app-bundle-id}' = com.apple.Safari
bloodspace test '%{app-name}' '~=' 'chrome|firefox'
```

In your own shell, quote the variable and `~=`. In the config only a regular expression with special
characters needs quotes.

### `test-not`

```text
USAGE: test-not [-h|--help] <lhs> = <rhs>
   OR: test-not [-h|--help] <lhs> ~= <rhs>
```

Like [`test`](#test), but exits with 0 if the comparison is false and 1 if it is true.

### `trigger-binding`

```text
USAGE: trigger-binding [-h|--help] --mode <mode-id> [--] <binding>
```

Runs what a shortcut would run. Write the shortcut as in the config.

| Flag | Meaning |
|---|---|
| `--mode <mode-id>` | The mode that has the shortcut. Required |

```sh
bloodspace trigger-binding --mode main alt-tab
```

### `true`

```text
USAGE: true [-h|--help]
```

Does nothing and exits with 0. As the condition of a callback it matches every window.

### `volume`

```text
USAGE: volume [-h|--help] (up|down) [--no-gui]
   OR: volume [-h|--help] (mute-toggle|mute-off|mute-on) [--no-gui]
   OR: volume [-h|--help] set <number> [--no-gui]
```

Changes the volume of the sound output. `up` and `down` change it by a sixteenth, like the keys of a Mac.
`set` takes a number from 0 to 100.

| Flag | Meaning |
|---|---|
| `--no-gui` | Don't show the volume on the screen |

### `workspace`

```text
USAGE: workspace [-h|--help] [--auto-back-and-forth] [--fail-if-noop] [--] <workspace-name>
   OR: workspace [-h|--help] [--wrap-around] [--stdin|--no-stdin] (next|prev)
```

Goes to a workspace: to the one with this name, or to the `next` or `prev` one in a list. The list has the
workspaces of the focused monitor by name, also empty ones, or comes from stdin.

| Flag | Meaning |
|---|---|
| `--auto-back-and-forth` | If the workspace is focused already, go back to the previous one. Only with a name |
| `--fail-if-noop` | Fail if the workspace is focused already. Only with a name, and not with `--auto-back-and-forth` |
| `--wrap-around` | With `next` or `prev`: go on at the other end of the list |
| `--stdin` | With `next` or `prev`: read the list from stdin, separated by white space |
| `--no-stdin` | With `next` or `prev`: use the workspaces of the focused monitor |

A script that isn't connected to a terminal has to say `--stdin` or `--no-stdin` with `next` and `prev`.
This goes through the workspaces that have windows:

```sh
bloodspace eval 'list-workspaces --monitor focused --empty no | workspace --wrap-around --stdin next'
```

### `workspace-back-and-forth`

```text
USAGE: workspace-back-and-forth [-h|--help]
```

Switches between the current and the previous workspace.

### Old names of commands

These older names work too. So do the layouts `list`, `h_list` and `v_list`
for `tiles`, `h_tiles` and `v_tiles`.

| Old name | Name |
|---|---|
| `move-through` | `move` |
| `move-workspace-to-display` | `move-workspace-to-monitor` |

## Configuration

The config is a text file in the [TOML](https://toml.io) format. Bloodspace looks for it in this order:

1. `~/.bloodspace.toml`
2. `$XDG_CONFIG_HOME/bloodspace/bloodspace.toml` (`~/.config` if `XDG_CONFIG_HOME` isn't set)
3. `~/.aerospace.toml`
4. `$XDG_CONFIG_HOME/aerospace/aerospace.toml`

The last two belong to AeroSpace and are used only if Bloodspace has no config. Having both 1 and 2, or both 3 and 4, is an
error. Without any file, the built-in config is in use.

To get a config of your own, choose "Open config" in the menu. If there is no config yet, it creates
`~/.bloodspace.toml` with a copy of the built-in one, which has a comment for each setting. Your file
replaces the built-in config completely: shortcuts that you leave out don't exist.

After a change, reload:

```sh
bloodspace reload-config --dry-run
bloodspace reload-config
```

The first line only checks the file.

### What the built-in config sets

A key that is missing in your file has the default from [the table below](#all-keys). For these keys the
built-in config sets something else:

| Key | In the built-in config |
|---|---|
| `config-version` | `2` |
| `persistent-workspaces` | `1` to `9` and the letters except `H`, `J`, `K` and `L` |
| `on-focused-monitor-changed` | `['move-mouse monitor-lazy-center']` |
| `mode` | The shortcuts below |

The first column has the names for the config. The next two show the keys to press: ⌥ is Option (`alt`), ⇧ is Shift.
"Nordic" means Finnish, Swedish, Norwegian and Danish keyboards.

| Shortcut | US keyboard | Nordic keyboard | Command |
|---|---|---|---|
| alt-h, alt-j, alt-k, alt-l | ⌥H, ⌥J, ⌥K, ⌥L | the same | `focus` left, down, up, right |
| alt-shift-h, alt-shift-j, alt-shift-k, alt-shift-l | ⌥⇧H, ⌥⇧J, ⌥⇧K, ⌥⇧L | the same | `move` left, down, up, right |
| alt-1 to alt-9, alt-a to alt-z (not h, j, k, l) | ⌥1 to ⌥9, ⌥A to ⌥Z | the same | `workspace 1` to `workspace Z` |
| alt-shift with the same keys | ⌥⇧1 to ⌥⇧9, ⌥⇧A to ⌥⇧Z | the same | `move-node-to-workspace 1` to `move-node-to-workspace Z` |
| alt-tab | ⌥Tab | the same | `workspace-back-and-forth` |
| alt-shift-tab | ⌥⇧Tab | the same | `move-workspace-to-monitor --wrap-around next` |
| alt-slash | ⌥ and / | ⌥ and - (left of the right Shift) | `layout tiles horizontal vertical` |
| alt-comma | ⌥ and , | the same | `layout accordion horizontal vertical` |
| alt-enter | ⌥Enter | the same | `single-window-full-width` |
| alt-minus | ⌥ and - | ⌥ and + (right of 0) | `resize smart -50`, smaller |
| alt-equal | ⌥ and = | ⌥ and ´ (left of Backspace) | `resize smart +50`, larger |
| alt-shift-semicolon | ⌥⇧ and ; | ⌥⇧Ö (Norwegian ⌥⇧Ø, Danish ⌥⇧Æ) | `mode service` |

In the mode `service`, each shortcut also leads back to `main`. These keys are the same on both keyboards:

| Shortcut | Press | Command |
|---|---|---|
| esc | Esc | `reload-config` |
| r | R | `flatten-workspace-tree` |
| f | F | `layout floating tiling` |
| backspace | Backspace | `close-all-windows-but-current` |
| alt-shift-h, alt-shift-j, alt-shift-k, alt-shift-l | ⌥⇧H, ⌥⇧J, ⌥⇧K, ⌥⇧L | `join-with` left, down, up, right |

On a Nordic keyboard, these shortcuts also take keys that you need for typing. See
[Nordic keyboards](#nordic-keyboards).

### Commands in the config

Wherever the config takes a command, it accepts either a text or an array of texts:

```toml
[mode.main.binding]
alt-1 = 'workspace 1'
alt-shift-1 = ['move-node-to-workspace 1', 'workspace 1']
alt-2 = 'workspace 2 && move-mouse window-lazy-center'
```

An array runs all its commands, even if one fails. For conditions, use the
[command language](#command-language).

## Config keys

### All keys

`<mode>` is a name that you choose. `[]` after a key means that it is a list of tables.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `config-version` | 1 or 2 | `1` | Version of the config format. Write `2`; version 1 gives a warning |
| `after-startup-command` | command | `[]` | Runs once after Bloodspace has started |
| `start-at-login` | boolean | `false` | Start Bloodspace when you log in |
| `auto-reload-config` | boolean | `false` | Reload the config when the file is saved. After you turn this on, reload once by hand |
| `enable-normalization-flatten-containers` | boolean | `true` | See [normalization](#normalization) |
| `enable-normalization-opposite-orientation-for-nested-containers` | boolean | `true` | See [normalization](#normalization) |
| `default-root-container-layout` | `tiles` or `accordion` | `'tiles'` | Layout of a new workspace |
| `default-root-container-orientation` | `horizontal`, `vertical` or `auto` | `'auto'` | Orientation of a new workspace. `auto` is horizontal on a wide monitor and vertical on a tall one |
| `accordion-padding` | integer | `30` | How much of the neighbours shows in an accordion, in points |
| `single-window-max-width-percent` | integer or [per monitor](#gaps) | `100` | The width of a window that is [alone on its workspace](#a-single-window), from 1 to 100 percent |
| `gaps.inner.horizontal` | integer or [per monitor](#gaps) | `0` | Space between windows side by side |
| `gaps.inner.vertical` | integer or per monitor | `0` | Space between stacked windows |
| `gaps.outer.left` | integer or per monitor | `0` | Space at the left edge of the monitor |
| `gaps.outer.bottom` | integer or per monitor | `0` | Space at the bottom edge |
| `gaps.outer.top` | integer or per monitor | `0` | Space at the top edge, below the menu bar |
| `gaps.outer.right` | integer or per monitor | `0` | Space at the right edge |
| `active-window-border.enabled` | boolean | `true` | Draw a [frame around the active window](#the-frame-around-the-active-window) |
| `active-window-border.color` | text | `'#c8102e'` | Its color, as `#rrggbb` or `#rrggbbaa` |
| `active-window-border.width` | integer | `4` | Its width, from 1 to 20 points |
| `persistent-workspaces` | array of names | `[]` | Workspaces that exist even when they are empty and hidden. Needs `config-version = 2`; version 1 takes the workspaces that the shortcuts name |
| `workspace-to-monitor-force-assignment` | table | `{}` | Ties [workspaces to monitors](#workspaces-on-fixed-monitors) |
| `focus-follows-mouse.enabled` | boolean | `false` | Focus the window under the mouse |
| `automatically-unhide-macos-hidden-apps` | boolean | `false` | Show an app again at once when it gets hidden, which turns cmd-h off |
| `experimental-native-tabs` | boolean | `false` | Treat the tabs of macOS as one window. Experimental. Restart Bloodspace after a change |
| `on-window-detected` | array of tables | `[]` | Rules for new windows. See [callbacks](#on-window-detected) |
| `on-window-detected[].run` | command | none, required | What to do with the window |
| `on-window-detected[].check-further-callbacks` | boolean | `false` | Go on with the next rule after this one matched |
| `on-focus-changed` | command | `[]` | Runs when another window or workspace gets the focus |
| `on-focused-monitor-changed` | command | `[]` | Runs when another monitor gets the focus |
| `on-mode-changed` | command | `[]` | Runs when another [mode](#modes) becomes active |
| `exec-on-workspace-change` | array of texts | `[]` | Program with its arguments, started when another workspace gets the focus |
| `exec.inherit-env-vars` | boolean | `true` | Give Bloodspace's environment to [programs](#environment-of-programs) |
| `exec.env-vars` | table of texts | `{}` | More environment variables for programs |
| `key-mapping.preset` | `qwerty`, `dvorak` or `colemak` | `'qwerty'` | Your [keyboard layout](#keyboard-layouts) |
| `key-mapping.alt` | `both`, `left` or `right` | `'both'` | Which [Option key](#one-option-key-for-shortcuts) `alt` means |
| `key-mapping.key-notation-to-key-code` | table | `{}` | Changes to single keys of the layout |
| `mode.<mode>.binding` | table | none | The shortcuts of a [mode](#modes). `mode.main` should exist |

`on-window-detected[].if` is described [below](#on-window-detected).

### Shortcuts

A shortcut is any number of modifiers and one key, joined by `-`. The modifiers are `cmd` (⌘),
`alt` (the Option key, ⌥), `ctrl` (⌃) and `shift` (⇧).

```toml
[mode.main.binding]
alt-shift-left = 'move left'
ctrl-alt-f1 = 'workspace F1'
```

Bloodspace takes the shortcut away from all apps. On many European keyboards, alt types characters such as
`@`, `[` and `|`. If you need those, keep [one Option key for typing](#one-option-key-for-shortcuts).

### One Option key for shortcuts

With this setting, only the right Option key triggers the shortcuts with `alt`. The left one works as if Bloodspace weren't there,
so it types characters such as `@` and `[`, and apps get their own shortcuts with it:

```toml
[key-mapping]
alt = 'right'
```

Your shortcuts stay as they are: `alt-shift-2` is then the right Option key, Shift and 2, in all [modes](#modes). `'left'` does the
opposite, and `'both'` is the default. `bloodspace reload-config` applies a change.

- While both Option keys are down, the shortcuts work.
- The right Option key still types characters with keys that have no shortcut.
- Key presses that another program makes often don't say which Option key they mean. They then go to the app in front.
  Such a program can run `bloodspace trigger-binding` instead.
- If an app or a tool swaps your modifier keys, the key counts as what the tool makes of it.

### Key names

| Keys | Names |
|---|---|
| Letters | `a\|b\|c\|d\|e\|f\|g\|h\|i\|j\|k\|l\|m\|n\|o\|p\|q\|r\|s\|t\|u\|v\|w\|x\|y\|z` |
| Digits | `0\|1\|2\|3\|4\|5\|6\|7\|8\|9` |
| Signs | `minus\|equal\|period\|comma\|slash\|backslash\|quote\|semicolon\|backtick\|leftSquareBracket\|rightSquareBracket` |
| Arrows | `left\|down\|up\|right` |
| Others | `space\|enter\|esc\|backspace\|tab\|pageUp\|pageDown\|home\|end\|forwardDelete` |
| Function keys | `f1\|f2\|f3\|f4\|f5\|f6\|f7\|f8\|f9\|f10\|f11\|f12\|f13\|f14\|f15\|f16\|f17\|f18\|f19\|f20` |
| Number pad | `keypad0\|keypad1\|keypad2\|keypad3\|keypad4\|keypad5\|keypad6\|keypad7\|keypad8\|keypad9\|keypadClear\|keypadDecimalMark\|keypadDivide\|keypadEnter\|keypadEqual\|keypadMinus\|keypadMultiply\|keypadPlus` |
| European keyboards only | `sectionSign` |

### Nordic keyboards

Letters and digits have the same names everywhere. These signs are on other keys than their names say:

| Key on a Nordic keyboard | Name in the config | US keyboard |
|---|---|---|
| + (right of 0) | `minus` | - |
| ´ (left of Backspace) | `equal` | = |
| Å | `leftSquareBracket` | [ |
| ¨ | `rightSquareBracket` | ] |
| Ö (Norwegian Ø, Danish Æ) | `semicolon` | ; |
| Ä (Norwegian Æ, Danish Ø) | `quote` | ' |
| ' (Norwegian @) | `backslash` | \\ |
| - (left of the right Shift) | `slash` | / |
| < (left of Z) | `backtick` | \` |
| § (left of 1; Norwegian ', Danish $) | `sectionSign` | none |

**Typing `@`, `[`, `]`, `{`, `}`, `|` and `\`.** Nordic keyboards need Option for them, and the built-in shortcuts take exactly
these keys. On a Finnish keyboard:

| Character | Keys | What the built-in shortcut does instead |
|---|---|---|
| @ | ⌥2 | Goes to workspace 2 |
| $ | ⌥4 | Goes to workspace 4 |
| \| | ⌥7 | Goes to workspace 7 |
| [ and ] | ⌥8 and ⌥9 | Goes to workspace 8 or 9 |
| \\ | ⌥⇧7 | Sends the window to workspace 7 |
| { and } | ⌥⇧8 and ⌥⇧9 | Sends the window to workspace 8 or 9 |

To get them back, let only [the right Option key](#one-option-key-for-shortcuts) trigger shortcuts, with `key-mapping.alt = 'right'`.
The left one then types all of these characters.

Or use Control and Option together. In your config, replace `alt-` with `ctrl-alt-` at the start of the
shortcuts for the digits, or of all shortcuts:

```toml
[mode.main.binding]
ctrl-alt-2 = 'workspace 2'
ctrl-alt-shift-2 = 'move-node-to-workspace 2'
```

### Keyboard layouts

Key names mean places on a QWERTY keyboard. For another layout, choose a preset, and change single keys if
you need to. On the left is the name for your shortcuts, on the right the QWERTY name of the key:

```toml
[key-mapping]
preset = 'qwerty'

[key-mapping.key-notation-to-key-code]
z = 'y'
y = 'z'
```

This example is for a German QWERTZ keyboard.

### Gaps

A gap is a number, or an array with a number for each [monitor pattern](#monitors). The last item is for
all other monitors:

```toml
[gaps]
inner.horizontal = 10
inner.vertical = 10
outer.top = [{ monitor.main = 16 }, { monitor.'dell' = 32 }, 24]
```

### A single window

On a wide monitor, a window that is alone can be too wide to read. This centers it at 66 percent of the width, except on
the MacBook's own screen:

```toml
single-window-max-width-percent = [{ monitor.'built-in' = 100 }, 66]
```

A plain number such as `66` counts for all monitors. As soon as a second tile opens, both share the full width again.
Floating windows don't count.

If the window needs the full width for a while, press alt-enter, and press it again to go back. It also ends when a second
tile opens. This is the command [`single-window-full-width`](#single-window-full-width). The built-in config has the
shortcut. If you have a config of your own, add it:

```toml
[mode.main.binding]
alt-enter = 'single-window-full-width'
```

### The frame around the active window

A crimson frame shows which window has the focus. It is only there when the workspace has at least two windows on
it, because a window that is alone needs no mark. These are the built-in values:

```toml
[active-window-border]
enabled = true
color = '#c8102e'
width = 4
```

- `color` is red, green and blue in hexadecimal digits. Two more digits set the opacity: `'#c8102e80'` lets half of the
  background through.
- To turn the frame off, set `enabled = false` and [reload the config](#reload-config).
- The frame lies around the window, in the gap. With [gaps](#gaps) smaller than `width`, it covers the edges
  of the neighbours, and at the edge of the screen that of the window itself.
- Tiles and floating windows count. Minimized and hidden windows don't, and neither do windows in macOS's own fullscreen.
- A tile that [`fullscreen`](#fullscreen) enlarged has no frame.
- If you click the desktop, the frame stays: commands still act on that window.

### Workspaces on fixed monitors

The value is a [monitor pattern](#monitors) or an array of them, of which the first match counts. While
none matches, the workspace can be on any monitor.

```toml
[workspace-to-monitor-force-assignment]
1 = 'main'
2 = ['secondary', 'dell']
3 = 2
```

### Environment of programs

Programs that `exec-and-forget` and `exec-on-workspace-change` start get Bloodspace's own environment, with
Homebrew's folders `/opt/homebrew/bin` and `/opt/homebrew/sbin` in front of `PATH`. As soon as you write an
`exec` table, you have to set `PATH` yourself:

```toml
[exec]
inherit-env-vars = true

[exec.env-vars]
PATH = '/opt/homebrew/bin:/opt/homebrew/sbin:${PATH}'
EDITOR = 'vim'
```

`${NAME}` inserts a variable of Bloodspace's environment. `PWD` can't be set.
`bloodspace list-exec-env-vars` shows the result.

### Old keys

These keys from older configs are recognized, so that you get a helpful message.

| Key | What to do |
|---|---|
| `after-login-command` | Remove it. Only an empty array is accepted |
| `non-empty-workspaces-root-containers-layout-on-startup` | Remove it. Only `'smart'` is accepted |
| `indent-for-nested-containers-with-the-same-orientation` | Remove it. It is an error |

## Callbacks

A callback runs commands when something happens. A change of the focus inside a focus callback doesn't
start the callback again. Focus changes during the start of Bloodspace don't start one either.

### `on-window-detected`

A list of rules for new windows. At the start of Bloodspace, they also run for the windows that are there
already.

```toml
on-window-detected = [
    { if = 'test %{app-bundle-id} = com.apple.systempreferences', run = 'layout floating' },
    { if = 'test %{app-bundle-id} = com.apple.Safari || test %{app-bundle-id} = org.mozilla.firefox', run = 'move-node-to-workspace W' },
]
```

For each rule from the top, Bloodspace runs the command in `if`. If its exit code is 0, `run` runs and the
rest of the list is skipped. With `check-further-callbacks = true` the list goes on. A rule without `if`
matches every window, and is allowed only with `check-further-callbacks = true`:

```toml
on-window-detected = [
    { check-further-callbacks = true, run = 'layout floating' },
    { if = 'test %{app-name} = Terminal', run = 'layout tiling' },
]
```

The commands for conditions are [`test`](#test), [`test-not`](#test-not), [`true`](#true) and
[`false`](#false). `bloodspace list-apps` shows the bundle ids of running apps.

Some windows get their title only after they appear. A rule that looks at the title can miss them.

**The older form.** `if` can also be a table. All its conditions must hold.

```toml
[[on-window-detected]]
if.app-id = 'com.apple.finder'
if.window-title-regex-substring = 'info$'
run = 'layout floating'
```

| Key | Type | Matches |
|---|---|---|
| `on-window-detected[].if.app-id` | text | The bundle id of the app |
| `on-window-detected[].if.app-name-regex-substring` | regular expression | A part of the app's name. Case doesn't matter |
| `on-window-detected[].if.window-title-regex-substring` | regular expression | A part of the window's title. Case doesn't matter. A title that can't be read counts as empty |
| `on-window-detected[].if.workspace` | text | The workspace of the window |
| `on-window-detected[].if.during-bloodspace-startup`, `on-window-detected[].if.during-aerospace-startup` | boolean | Whether Bloodspace is just starting. Both names mean the same |

### `on-focus-changed`, `on-focused-monitor-changed`

Their main use is to let the mouse follow the focus:

```toml
on-focused-monitor-changed = ['move-mouse monitor-lazy-center']
on-focus-changed = ['move-mouse window-lazy-center']
```

Don't change the focus in these callbacks.

### `on-mode-changed`

```toml
on-mode-changed = 'exec-and-forget afplay /System/Library/Sounds/Pop.aiff'
```

### `exec-on-workspace-change`

Starts a program when the focused workspace changes, for example to update a status bar. It isn't a
Bloodspace command but a program with its arguments. The new and the previous workspace are in
[environment variables](#environment-variables):

```toml
exec-on-workspace-change = ['/bin/bash', '-c',
    'sketchybar --trigger workspace_change FOCUSED=$BLOODSPACE_FOCUSED_WORKSPACE',
]
```

### Which window a command acts on

A command in a callback acts on the window that the callback is about, even if another one has the focus
by then. In general, the first of these counts:

1. `--window-id`
2. `--workspace`
3. The environment variable `BLOODSPACE_WINDOW_ID`
4. The environment variable `BLOODSPACE_WORKSPACE`
5. The focused window, or the focused workspace if it is empty

## Command language

Commands in the config and in [`eval`](#eval) can be combined as in a shell. From the strongest to the
weakest:

| Operator | Meaning |
|---|---|
| `a \| b` | The output of `a` is the stdin of `b`. Fails if one of them fails |
| `a && b` | `b` runs only if `a` succeeded |
| `a \|\| b` | `b` runs only if `a` failed |
| `a; b` | One after the other |
| `( )` | Groups commands |

Quote an argument with `'` or `"` if it has a space or one of `( ) $ ~ & ? * ! \ | < > ; #`. A `#` starts a
comment. A line break doesn't end a command, so write `;` too. A `\` at the end of a line continues it.

This moves the focus to the left, and to the last workspace if there is nothing on the left:

```toml
[mode.main.binding]
alt-h = 'focus --boundaries-action fail left || workspace-back-and-forth'
```

There are no variables, loops or redirections. For those, start a script with `exec-and-forget`.

## Scripting

The client `bloodspace` sends a command to the running app and prints the answer. `--help` and the commands
`true` and `false` work without the app.

```sh
bloodspace --help
bloodspace --version
bloodspace list-windows --help
```

### Output of the list commands

`list-windows`, `list-workspaces`, `list-monitors` and `list-apps` print one line for each result.
`--count` prints only the number. `--format` chooses what is in the line:

```sh
bloodspace list-windows --all --format '%{window-id}%{right-padding} | %{app-name}%{tab}%{window-title}'
```

`--json` prints a list of objects, with a key for each variable of the format. With `--json`, the format may
contain only variables and spaces:

```sh
bloodspace list-windows --all --json --format '%{window-id} %{app-name}'
```

```json
[
  {
    "app-name" : "Notes",
    "window-id" : 10
  }
]
```

These are the formats without `--format`:

| Command | Format |
|---|---|
| `list-windows` | `%{window-id}%{right-padding} \| %{app-name}%{right-padding} \| %{window-title}` |
| `list-workspaces` | `%{workspace}` |
| `list-monitors` | `%{monitor-id}%{right-padding} \| %{monitor-name}` |
| `list-apps` | `%{app-pid}%{right-padding} \| %{app-bundle-id}%{right-padding} \| %{app-name}` |

### Format variables

Windows have all variables, workspaces those of the workspace and its monitor, and apps and monitors only
their own. [`echo`](#echo), [`test`](#test) and [`test-not`](#test-not) use the variables of a window.

| Variable | Value |
|---|---|
| `%{window-id}` | Number of the window. Use it for `--window-id` |
| `%{window-id-native}` | Number that macOS gives the window. Different from `%{window-id}` only for some windows with tabs |
| `%{window-title}` | Title |
| `%{window-is-fullscreen}` | `true` if it is fullscreen through [`fullscreen`](#fullscreen) |
| `%{window-layout}` | `h_tiles`, `v_tiles`, `h_accordion`, `v_accordion`, `floating`, or a text starting with `macos_native_` for a window that macOS has hidden, minimized or made fullscreen |
| `%{window-parent-container-layout}` | The same as `%{window-layout}` |
| `%{app-name}` | Name of the app |
| `%{app-bundle-id}` | Bundle id, such as `com.apple.Safari` |
| `%{app-pid}` | Process id |
| `%{app-exec-path}` | Path of the program |
| `%{app-bundle-path}` | Path of the app |
| `%{workspace}` | Name of the workspace |
| `%{workspace-is-focused}` | `true` or `false` |
| `%{workspace-is-visible}` | `true` or `false` |
| `%{workspace-root-container-layout}` | Layout of the root container |
| `%{monitor-id}` | Number of the monitor, counted from the left, starting with 1 |
| `%{monitor-name}` | Name |
| `%{monitor-is-main}` | `true` or `false` |
| `%{monitor-appkit-nsscreen-screens-id}` | Number of the monitor in macOS's own list, starting with 1. Some status bars need it |
| `%{right-padding}` | Fills up with spaces, so that columns line up. Not with `--json` |
| `%{newline}` | Line break |
| `%{tab}` | Tab |

### Events

[`subscribe`](#subscribe) prints an object on its own line for each event. `_event` has its name.

```sh
bloodspace subscribe focus-changed mode-changed
```

```json
{"_event":"focus-changed","windowId":10,"workspace":"3"}
{"_event":"mode-changed","mode":"main"}
```

| Event | Happens when | Fields |
|---|---|---|
| `focus-changed` | Another window or workspace gets the focus | `windowId`, `workspace` |
| `focused-monitor-changed` | Another monitor gets the focus | `workspace`, `monitorId` |
| `focused-workspace-changed` | Another workspace gets the focus | `workspace`, `prevWorkspace` |
| `mode-changed` | Another mode becomes active | `mode` |
| `window-detected` | A window is new | `windowId`, `workspace`, `appBundleId`, `appName` |
| `binding-triggered` | A shortcut is pressed | `binding`, `mode` |

A field without a value is left out, such as `windowId` on an empty workspace. The first four events are
also sent once at the start with the current state, unless you give `--no-send-initial`. A client that
doesn't read its events for too long is disconnected.

This script reacts to each change of the workspace. It needs [jq](https://jqlang.org):

```bash
bloodspace subscribe focused-workspace-changed | while read -r event; do
    echo "Now on $(jq -r .workspace <<< "$event")"
done
```

### Speed and exit codes

Several commands in one [`eval`](#eval) are faster than several calls of the client. In your own shell, the
exit code decides as usual. This opens Safari if it has no window:

```bash
if [ "$(bloodspace list-windows --all --app-bundle-id com.apple.Safari --count)" = 0 ]; then
    open -a Safari
fi
```

### Socket protocol

To talk to the app without the client, connect to the Unix socket `/tmp/bloodspace-$USER.sock`.

1. Send the protocol version, `1`, as a 4-byte little-endian number. The app answers with its own version in
   the same form.
2. After that, every message in both directions is a 4-byte little-endian length and that many bytes of
   JSON.

A request has the arguments without the program name. Send all four fields:

```json
{ "args": ["workspace", "1"], "stdin": "", "windowId": null, "workspace": null }
```

`windowId` and `workspace` say [what the command acts on](#which-window-a-command-acts-on). The answer is:

```json
{ "exitCode": 0, "stdout": "", "stderr": "", "serverVersionAndHash": "..." }
```

You can send more requests on the same connection. After `subscribe`, the app sends one message for each
event, and you must not send anything else.

## Environment variables

| Variable | Who sets it | Meaning |
|---|---|---|
| `BLOODSPACE_WINDOW_ID` | Bloodspace, for programs from callbacks | The window that commands of the client act on |
| `BLOODSPACE_WORKSPACE` | Bloodspace, for programs from callbacks | The same for an empty workspace |
| `BLOODSPACE_FOCUSED_WORKSPACE` | Bloodspace, for `exec-on-workspace-change` | The new workspace |
| `BLOODSPACE_PREV_WORKSPACE` | Bloodspace, for `exec-on-workspace-change` | The previous workspace |
| `BLOODSPACE_SOCKET` | You | Another path for the socket. The app and the client must agree |

The first four also exist with `AEROSPACE_` in front, for scripts from there. If the two differ, the
`BLOODSPACE_` one counts.

## Menu

The splatter of blood in the menu bar is Bloodspace. Beside it, the menu bar shows the workspace of each monitor, with `*` at the focused one if there are several
monitors. `[1]` means that the workspace has a fullscreen window, and `(R)` in front is the first letter of
the active [mode](#modes). A pause sign means that Bloodspace is disabled. A warning triangle means that it
has no permission to move windows.

| Item | Shortcut in the menu | Effect |
|---|---|---|
| Version, "Copy to clipboard" | cmd-c | For a bug report |
| "Workspaces:" | | The workspaces and their apps. With several monitors, an empty one that is on the screen shows the name of its monitor instead. Click one to go there |
| "Disable" or "Enable" | cmd-e | The same as [`enable`](#enable) |
| "Experimental UI Settings (No stability guarantees)" | | How the workspaces look in the menu bar |
| "Open config in ..." | cmd-, | Opens your config, and creates it if there is none |
| "Reload config" | cmd-r | The same as [`reload-config`](#reload-config) |
| "Quit Bloodspace" | cmd-q | The same as [`quit-server`](#quit-server) |

An item for a warning appears at the top if the config has warnings or macOS has taken the permission away.

A lock at the lower right of the screen means that an app uses macOS's Secure Input, as password fields do.
Shortcuts can't work during that time. Click the lock to see which app it is.
