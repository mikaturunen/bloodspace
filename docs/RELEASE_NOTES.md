# Release notes

## Unreleased

- With `single-window-max-width-percent`, alt-enter lets a window that is alone use the full width for a while. The same key or a
  second tile ends it. If you have a config of your own, add `alt-enter = 'single-window-full-width'` to
  `[mode.main.binding]`. In the built-in config, alt-enter no longer reaches the app in front.

## 0.2.1 (2026-12-28)

- A crimson splatter of blood marks Bloodspace in the menu bar. The workspaces stand beside it as before.

## 0.2.0 (2026-12-28)

The first release of Bloodspace, a tiling window manager for macOS on Apple Silicon.

### What it is

Bloodspace arranges your windows for you. Open one, and it gets a place next to the others. Close it, and the others
take over the space. Nothing overlaps unless you want it to, and you never have to drag a corner to make two windows
fit.

You control it with the keyboard: go to the window on the left, send this one to workspace 3, make it larger. It
follows the ideas of i3, the tiling window manager that many Linux users swear by, and brings them to the Mac.

### Why work like this

On an ordinary desktop you manage windows all day. You drag them, resize them, dig for the one that is hidden behind
three others, and reach for the mouse to do it. A tiling window manager takes that work away:

- **You see what you work with.** The editor, the terminal and the documentation are side by side and use the whole
  screen. Nothing hides behind something else.
- **Your hands stay on the keyboard.** Moving the focus, a window or yourself takes one shortcut.
- **Everything has a fixed place.** Mail is on workspace M and the browser on B, always. Going there is one
  key press, not a search through cmd-tab, and it becomes a habit that needs no thought.
- **Changing tasks is instant.** Workspaces switch without the sliding animation of macOS Spaces, and each remembers its layout.
- **The layout is yours.** Windows sit in a tree of rows and columns, as in i3. You decide whether a window opens beside
  or below another, and nest them as deep as you like. No fixed grid tells you what is possible.
- **Your setup is a text file.** You can read it, keep it in git and take it to the next Mac.

It pays off most if you use many windows, a large screen or several monitors. It takes a few days to get used to. If you mostly work in
one fullscreen app, you may not need it.

### What it does

**Layouts**

- Tiles in rows and columns, nested freely, and resized with the keyboard or the mouse
- Accordions: windows on top of each other with their edges showing, for small screens and long lists of windows
- Floating windows for what shouldn't be tiled. Dialogs float by themselves
- A window that is alone can stay in the middle at two thirds of the width, or whatever you choose, so that it
  isn't stretched across a 6K screen
- Gaps between windows and at the edges, for each monitor if you like

**The active window**

- A crimson frame shows where the focus is as soon as a workspace has more than one window. Its color, its width and whether it is
  there at all are up to you:

  ```toml
  [active-window-border]
  enabled = true
  color = '#c8102e'
  width = 4
  ```

**Workspaces and monitors**

- As many named workspaces as you want, independent of macOS Spaces
- Each monitor shows a workspace of its own. Workspaces move between monitors, or belong to a certain one

**Control**

- Shortcuts for every command, and modes that give the same keys another meaning for a moment
- 46 commands, the same in shortcuts, in rules and in the terminal, with completion for zsh, bash and fish
- Rules for new windows: open this app on that workspace, let that one float
- Queries and a stream of events, with JSON output, for scripts and status bars
- An option for a focus that follows the mouse

**Made to be left running**

- It doesn't ask you to turn off System Integrity Protection. It needs the Accessibility permission, nothing else
- An app that hangs doesn't hold up the others: each look at the apps has a time limit
- Quitting puts all windows back on the screen. A second process is there to do the same after a crash
- Mistakes in the config are shown with the place where they are, and a config that can't be read never replaces the one in use
- When nothing happens, nothing runs. The frame, for example, uses a timer only while a window moves

### How it is made

All of it is written in [Blood](https://github.com/anomalyco/blood), a young programming language: the layout, the server, the command
line client, the drawing of the menu, and the code that talks to macOS. There is no other language in the program. Even the picture in the README
is drawn by Blood.

More than 1,100 tests run against a simulated macOS, some of them with thousands of random inputs.

### Install

You need a Mac with Apple Silicon, macOS 15 or later, the Xcode command line tools and Blood 0.0.25. There is no download; you build it
yourself:

```sh
git checkout v0.2.0
tools/build-app.sh
tools/install.sh
```

Then read [the first start](INSTALL.md#the-first-start). The [user guide](USER_GUIDE.md) has all shortcuts, also for Nordic
keyboards, and [Use Bloodspace effectively](EFFECTIVE_USE.md) helps with the first days.

### Good to know

- **It is young.** It has been used on one real desktop so far. Several monitors, native tabs, sleep and many apps are
  tested only against the simulated macOS. The [checklist](LIVE_RUN.md) shows what is still open.
- **Coming back after a crash is not proven yet** on a real desktop. The code is there and tested, but nobody has
  crashed the real app on purpose. If a window is ever missing, start Bloodspace again.
- **After every update macOS asks for the Accessibility permission again,** unless you sign the app with a certificate of your own.
  [INSTALL.md](INSTALL.md) shows how.
- **The corners of the frame are a compromise.** Windows of macOS 26 have corners of different sizes and don't say which, so a
  small gap can show there.
- One shortcut belongs to one program. The built-in ones use the Option key, which types characters such as `@` on many European
  keyboards. The guide shows how to change them.
