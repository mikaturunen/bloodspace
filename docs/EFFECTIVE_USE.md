# Use Bloodspace effectively

This is about setting Bloodspace up well and working with it every day. For the words used here, such as
workspace and container, see the [concepts](USER_GUIDE.md#concepts). If you haven't started Bloodspace yet,
begin with [INSTALL.md](INSTALL.md).

## The first day

Learn five things and leave the rest for later. `alt` is the Option key (⌥) of a Mac keyboard:

| Shortcut | What it does |
|---|---|
| alt-h, alt-j, alt-k, alt-l | Focus the window to the left, below, above, to the right |
| alt-shift with the same keys | Move the window in that direction |
| alt-1, alt-2, ... | Go to a workspace |
| alt-shift-1, alt-shift-2, ... | Send the window to a workspace |
| alt-tab | Go back to the previous workspace |

If you get lost, `alt-shift-semicolon` and then `r` puts all windows of the workspace side by side again.

### Make the config yours

Choose "Open config" in the menu. It creates `~/.bloodspace.toml` with all the default settings.

The examples below show only the lines that matter. Add them to the section of the same name that is in your
file already, and replace the line if the key or the shortcut is there. Keys without a section, such as
`on-window-detected`, belong above the first line in `[ ]`.

Good first changes:

1. **Check the shortcuts.** The built-in ones use alt with almost every letter. If you type characters such as
   `@` or `[` with alt, set `key-mapping.alt = 'right'`. Then only the
   [right Option key](USER_GUIDE.md#one-option-key-for-shortcuts) triggers shortcuts, and the left one types.
2. **Delete the workspaces that you don't use,** in `persistent-workspaces` and in the shortcuts. Five are
   enough for most people.
3. **Add gaps** if you want space between the windows:

   ```toml
   [gaps]
   inner.horizontal = 8
   inner.vertical = 8
   outer.left = 8
   outer.right = 8
   outer.top = 8
   outer.bottom = 8
   ```

4. **Reload while you try things.** With this setting, saving the file is enough. After you add it, reload once
   by hand with `bloodspace reload-config`.

   ```toml
   auto-reload-config = true
   ```

### macOS settings that help

- **Use one Space.** Close the other Spaces in Mission Control and use workspaces instead.
- **Put the Dock at the bottom and let it hide.** It then covers the pixel that stays visible of hidden windows.
- **Turn on "Group windows by application"** in System Settings > Desktop & Dock if you use Mission Control.
  Without it, the windows there are very small.
- **Consider turning off "Displays have separate Spaces"** in the same place if the focus jumps to wrong
  windows. The price: when one monitor is in macOS's
  fullscreen, the others are black, and only the main monitor has a menu bar. You have to log out for the
  change to work.

## Daily work

### Give each workspace a purpose

A fixed place for each kind of work means that you never search for a window. Letters are easier to
remember than numbers: `W` for the web, `T` for the terminal, `M` for mail. Let Bloodspace sort new windows:

```toml
on-window-detected = [
    { if = 'test %{app-bundle-id} = com.apple.Safari', run = 'move-node-to-workspace W' },
    { if = 'test %{app-bundle-id} = com.apple.Terminal', run = 'move-node-to-workspace T' },
    { if = 'test %{app-bundle-id} = com.apple.mail', run = 'move-node-to-workspace M' },
]
```

Find the bundle ids with `bloodspace list-apps`. To sort the windows that are open already:

```sh
bloodspace run-callback --for-every-window on-window-detected
```

### Send a window and go with it

By default you stay where you are when you send a window away. If you usually want to follow it:

```toml
[mode.main.binding]
alt-shift-1 = 'move-node-to-workspace --focus-follows-window 1'
```

### Switch between two things

`alt-tab` goes back and forth between two workspaces. `focus-back-and-forth` does the same for two windows.
This shortcut works for both, because it falls back to the workspace if the window is closed:

```toml
[mode.main.binding]
alt-tab = 'focus-back-and-forth || workspace-back-and-forth'
```

### Go through the workspaces that are in use

```toml
[mode.main.binding]
alt-n = 'list-workspaces --monitor focused --empty no | workspace --wrap-around --stdin next'
alt-p = 'list-workspaces --monitor focused --empty no | workspace --wrap-around --stdin prev'
```

### Use modes for rare commands

Keep the simple shortcuts for what you do all the time. A mode for resizing:

```toml
[mode.main.binding]
alt-r = 'mode resize'

[mode.resize.binding]
h = 'resize width -50'
j = 'resize height +50'
k = 'resize height -50'
l = 'resize width +50'
b = 'balance-sizes'
enter = 'mode main'
esc = 'mode main'
```

## Layouts for common tasks

The shortcuts here are the built-in ones. "Service" means alt-shift-semicolon.

| You want | Do this |
|---|---|
| Two windows side by side | Nothing. That is what you get |
| One large window and two small ones above each other | Open three windows. Focus the middle one, press service, then alt-shift-l |
| A larger main window | alt-equal, a few times |
| Many windows, one at a time | alt-comma for an accordion, then alt-h and alt-l to go through it. alt-slash goes back to tiles |
| One window for a moment, without distraction | A shortcut for `fullscreen`. Focus another window to end it |
| The full width for a single window on a wide screen | alt-enter, see [below](#on-a-very-wide-screen) |
| A small tool above the others | Service, then f, to let it float. The same again puts it back |
| Equal sizes again | `bloodspace balance-sizes` |
| Everything back to a simple row | Service, then r |

`fullscreen` has no built-in shortcut:

```toml
[mode.main.binding]
alt-shift-f = 'fullscreen'
```

On a small screen, an accordion for everything can work better than tiles:

```toml
default-root-container-layout = 'accordion'
accordion-padding = 30
```

### On a very wide screen

A single window fills the whole screen, which is too wide to read on a large monitor. This keeps it in the middle, at two
thirds of the width, and leaves the MacBook's own screen as it is:

```toml
single-window-max-width-percent = [{ monitor.'built-in' = 100 }, 66]
```

Two or more windows use the full width. If a single one needs it for a while, press alt-enter, and again to go back. A second
window ends it too. In a config of your own, add
[the shortcut](USER_GUIDE.md#a-single-window) first.

## Several monitors

First [arrange the monitors](USER_GUIDE.md#monitors) so that each has a free bottom corner.

There are two good ways to work:

**Each workspace has its monitor.** You always know where something appears. This suits a fixed desk:

```toml
[workspace-to-monitor-force-assignment]
W = 'main'
T = 'main'
M = 'secondary'
```

When the second monitor is gone, its workspaces move to the one that is left.

**Workspaces come to you.** The workspace that you ask for appears on the monitor that you are using. This
suits a laptop that is often moved:

```toml
[mode.main.binding]
alt-1 = 'summon-workspace 1'
alt-2 = 'summon-workspace 2'
```

Don't combine the two: a workspace that is tied to a monitor can't be summoned to another.

To let the directions go across monitors:

```toml
[mode.main.binding]
alt-h = 'focus --boundaries all-monitors-outer-frame left'
alt-l = 'focus --boundaries all-monitors-outer-frame right'
alt-shift-h = 'move --boundaries all-monitors-outer-frame left'
alt-shift-l = 'move --boundaries all-monitors-outer-frame right'
```

`alt-shift-tab` moves the whole workspace to the next monitor.

## More ideas

- Drag a window by any part of it with ctrl-cmd. Log out after this command:

  ```sh
  defaults write -g NSWindowShouldDragOnGesture -bool true
  ```

- Turn off the animation of new windows:

  ```sh
  defaults write -g NSAutomaticWindowAnimationsEnabled -bool false
  ```

- Take a screenshot of an area to the clipboard:

  ```toml
  [mode.main.binding]
  alt-shift-s = 'exec-and-forget screencapture -i -c'
  ```
