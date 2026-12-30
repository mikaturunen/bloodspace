# Install Bloodspace

Bloodspace moves and resizes every window on your desktop as soon as it starts. Read
[the first start](#the-first-start) before you open it. There is no download: you build it yourself.

**It is new on real desktops.** The tests use a simulated macOS. The parts that talk to macOS, such as moving
real windows, shortcuts, the menu, the permission and starting at login, have hardly been used yet. Save
your work before the first start.

## What you need

- A Mac with Apple Silicon (M1 or later)
- macOS 15 or later
- The Xcode command line tools: `xcode-select --install`. Blood needs them to build programs
- [Blood](https://github.com/anomalyco/blood), the compiler, at `~/.blood/bin/blood`. The version has to
  be the one in `workspace.blood`: `~/.blood/bin/blood toolchain install 0.0.25`
- A git clone of this repository

## Build and install

In the folder of the repository:

```sh
tools/build-app.sh
tools/install.sh --dry-run
tools/install.sh
```

The first command builds everything into `build/`. The second shows what will be installed where, and the
third installs it. None of them starts the app or changes your config.

| What | Where |
|---|---|
| The app | `~/Applications/Bloodspace.app` |
| The command `bloodspace` | `/opt/homebrew/bin`, or `~/.local/bin` if you have no Homebrew |
| Completion for zsh, bash and fish | The folders that Homebrew uses, or below `~/.local/share` |
| A list of what was installed | `~/Library/Application Support/bloodspace/installed` |

`tools/install.sh --help` shows how to choose other places. If the script prints a line for your shell's
config, such as one for `PATH`, add it and open a new terminal. Then check the command:

```sh
bloodspace --help
```

## The first start

Try Bloodspace step by step the first time. Take ten minutes, and have only a few windows open.

**Before you start**

1. Save your work.
2. Quit any other window manager.
3. Close all windows except two or three simple ones, such as Finder, Notes and a terminal.
4. If you used AeroSpace, read [SWITCHING.md](SWITCHING.md). Bloodspace uses its config if you have no other. For
   the first try you may prefer the built-in one: move `~/.aerospace.toml` away for now.
5. Keep a terminal open, and know [how to stop](#how-to-stop-it).

**Step 1: without moving windows**

```sh
open "$HOME/Applications/Bloodspace.app" --args --read-only
```

With `--read-only`, Bloodspace doesn't change any window. Shortcuts, mouse movement and `volume` still work.

1. macOS asks for the Accessibility permission, which Bloodspace needs to move windows and read their titles.
   Turn on Bloodspace in System Settings > Privacy & Security > Accessibility.
2. The name of the workspace, `1`, should appear in the menu bar.
3. In the terminal, all your windows should be listed:

   ```sh
   bloodspace list-windows --all
   ```

4. Quit it:

   ```sh
   bloodspace quit-server
   ```

**Step 2: for real**

```sh
open "$HOME/Applications/Bloodspace.app"
```

1. The windows should fill the screen side by side. With more than three windows you get an accordion
   instead, where one window covers most of the others.
2. Press alt-h and alt-l. `alt` is the Option key (⌥), so hold ⌥ and press H. The focus should move left and right.
3. Press alt-shift-l. The window should change places with the one to its right.
4. Press alt-2. The windows should disappear, because workspace 2 is empty. Press alt-1 to get them back.
5. Run `bloodspace enable off`. Bloodspace should leave the windows alone. `bloodspace enable on` arranges
   them again.
6. Quit it with "Quit Bloodspace" in the menu. All windows should come back to the middle of the screen.

If all of this works, continue with [EFFECTIVE_USE.md](EFFECTIVE_USE.md). If not, see
[troubleshooting](#troubleshooting).

### How to stop it

From the gentlest to the strongest:

1. **Pause:** "Disable" in the menu, or `bloodspace enable off`.
2. **Quit:** "Quit Bloodspace" in the menu, or `bloodspace quit-server`. The windows come back to the
   middle of the screen. This takes at most ten seconds.
3. **Force it:** run this in a terminal.

   ```sh
   pkill -9 -o -x Bloodspace
   ```

   Bloodspace has a second process with the same name, the watchdog, which then puts the windows back within a
   few seconds. The command ends only the older one, which is the app. In Activity Monitor you would have to guess.

The watchdog also does this after a crash. **It is untested on a real desktop**, above all whether macOS lets it move
windows once the app is gone. If it doesn't, windows of hidden workspaces stay in a bottom corner of the screen,
where one pixel of them shows. Start Bloodspace again and quit it normally, or drag them out by that pixel.

## Start at login

Put this into [your config](USER_GUIDE.md#configuration) and reload it:

```toml
start-at-login = true
```

macOS lists Bloodspace in System Settings > General > Login Items & Extensions. To turn it off, set the key to
`false`.

## Update

```sh
git pull
tools/build-app.sh
bloodspace quit-server
tools/install.sh
open "$HOME/Applications/Bloodspace.app"
```

The script refuses to replace an app that is running.

### Why macOS asks for the permission again

macOS ties the permission to the signature of the app. By default the app has no certificate, so every
build has a different signature and is a new app to macOS.

If you rebuild often, sign with a certificate of your own. macOS can then keep the permission:

1. In Keychain Access, choose Keychain Access > Certificate Assistant > Create a Certificate. Give it a
   name, such as `Bloodspace`, and choose the type "Code Signing".
2. Build with its name: `tools/build-app.sh --sign Bloodspace`

## Troubleshooting

**"Can't connect to Bloodspace server. Is Bloodspace.app running?"** The app isn't running, or it is still
waiting for the Accessibility permission.

**The menu bar shows a warning triangle.** Bloodspace has no permission. Turn it on in System Settings >
Privacy & Security > Accessibility. If it is on already, remove Bloodspace from the list with "-" and start
the app again.

**"Bloodspace can't start"** The message says why: AeroSpace or another Bloodspace is running.

**The client says that the versions of client and server don't match.** The app that runs is older than
the command. Quit it and open it again.

**Shortcuts don't work.**

- Another app may have the same shortcut.
- A lock at the lower right of the screen means that an app blocks shortcuts. Click it to see which one.
- `bloodspace list-modes --current` should print `main`. If it doesn't, run `bloodspace mode main`.

**alt no longer types characters such as `@` or `[`.** The built-in shortcuts use alt. Keep
[one Option key for typing](USER_GUIDE.md#one-option-key-for-shortcuts).

**A setting has no effect.** Run `bloodspace reload-config`. It prints what is wrong with the config.
`bloodspace config --config-path` shows which file is in use.

**A window floats that should be tiled, or the other way round.** Press alt-shift-semicolon and then f. To
make it permanent, use [`on-window-detected`](USER_GUIDE.md#on-window-detected).

**Parts of hidden windows show on another monitor.** Give every monitor a free bottom corner. See
[monitors](USER_GUIDE.md#monitors).

**Bloodspace crashed.** Your windows should come back to the middle of their screens, and a report should open in
Console. It is also in `/tmp/bloodspace/bloodspace-runtime-error.txt`. At the next start, Bloodspace offers to
restore the window layout. If windows are missing, see [how to stop it](#how-to-stop-it). The app's log may help too:

```sh
/usr/bin/log show --last 10m --predicate 'process == "Bloodspace"'
```

To remove Bloodspace, see [UNINSTALL.md](UNINSTALL.md).
