# Checklist for the first live run

What no automatic test can show, because it moves real windows or needs the Accessibility permission.
First go through [the first start](INSTALL.md#the-first-start). Then take the lists below in this order: the
first one proves that you can always get your windows back.

If something fails, note the step, what you saw, and the output of
`/usr/bin/log show --last 10m --predicate 'process == "Bloodspace"'`.

## 1. Windows come back

Put a window on workspace 2 and one on workspace 3, go to workspace 1, and then:

- [ ] Quit with the menu. All windows are back on the screen. Do the same with `bloodspace quit-server` and with
      `kill -TERM` and the pid.
- [ ] `kill -9` the app, started with `open`. The windows come back within a few seconds. This also shows that the watchdog
      has the permission, and that macOS doesn't end it together with the app.
- [ ] The next start asks whether to restore the layout. Both answers work.
- [ ] The same `kill -9` with a window on another Space of macOS and a background tab (Finder or Terminal).
- [ ] The same `kill -9` after a start as a login item.
- [ ] `kill -STOP` an app that has windows on a hidden workspace, then `kill -9` Bloodspace. The windows of the other apps come back within
      about three seconds. Note whether those of the stopped app come back after `kill -CONT`. Do it once with an app that has ten or more windows.
- [ ] Open a window while its app is slow, move it to a hidden workspace, wait ten seconds, then `kill -9`. It comes back too.
- [ ] `ps -axo pid,ppid,command | grep Bloodspace` shows two processes while the app runs and none after quitting. Kill the
      second one: a new one appears.
- [ ] Start with `--read-only`: `ps` shows only one process.
- [ ] `kill -9` and start again at once. The new app waits until the windows are back, at most five seconds.
- [ ] `kill -9` when started from a terminal. The windows come back and no report opens.
- [ ] `kill -STOP` the watchdog, then quit. The windows stay where the app put them, and no watchdog is left after some seconds.
- [ ] Log out with windows on hidden workspaces. After login they are at reachable places.
- [ ] Quit while the menu is open, while the message window is open and while an alert is open.
- [ ] Stop an app with `kill -STOP`, then quit Bloodspace. It ends within about three seconds. `kill -CONT` the app.

## 2. Permission

- [ ] The first start shows a triangle in the menu bar and the prompt of macOS. "Quit" works while it waits, and the line about the
      permission in the menu asks again. After the permission is given, the app goes on by itself within about a second.
- [ ] Take the permission away while the app runs. The menu bar shows a triangle and the menu offers "Restart", which works.
- [ ] After a new build without a certificate, macOS asks again.

## 3. Windows

- [ ] Tiles fill the screen exactly, with and without gaps, also with Chrome or an Electron app such as VS Code.
- [ ] New windows, closed windows, dialogs, an app that starts slowly, and an app that quits and is started again.
- [ ] `bloodspace list-windows --all` shows the right title for a window with an emoji in its title.
- [ ] Moving windows of an app with its own accessibility code, such as Chrome, Electron and Java apps, isn't animated.
- [ ] Minimize, hide (cmd-h), macOS fullscreen, and back.
- [ ] Native tabs in Finder, Safari and Terminal: open, switch, drag one out.
- [ ] `kill -STOP` an app: hotkeys and other apps still react at once. After `kill -CONT` its windows are handled again.
- [ ] `close`, `close --quit-if-last-window`, `fullscreen`, `macos-native-fullscreen`, `macos-native-minimize`.
- [ ] `bloodspace debug-windows`, run twice.

- [ ] The frame around the active window: with two windows, after a focus change, while a tile is dragged and resized, with a menu open over
      it, with and without gaps, on a second monitor, in Mission Control and while switching Spaces. It is gone with one window.
- [ ] `focus-follows-mouse` with the mouse over the frame.
- [ ] `single-window-max-width-percent = 66` and alt-enter with one window: full width with the outer gaps, and back. Also with an app that
      resizes slowly, after switching workspaces, after a second window opened and closed, after locking the screen, and with
      `experimental-native-tabs` while a new tab opens.

## 4. Keyboard and mouse

- [ ] Shortcuts with each modifier: alt, ctrl, cmd, shift. Also while a menu is open.
- [ ] A mode: press its key and, quickly, a key of that mode.
- [ ] `reload-config` with changed shortcuts: the old ones are free again.
- [ ] A shortcut that another app already holds: the log says "Can't register the hotkey", and the other shortcuts work.
- [ ] A password field in Terminal or a browser: the lock appears. A click names the app, another one makes the lock small again. It
      goes away after the field.
- [ ] Drag a tile onto another, onto another monitor, and drag its edge. Drag a floating window.
- [ ] `focus-follows-mouse`, then turn it off and reload: moving the mouse has no effect anymore. While it is on, moving over an open menu
      or the Dock doesn't change the focus.
- [ ] `move-mouse`, and `on-focus-changed = 'move-mouse window-lazy-center'`.
- [ ] A click on the empty desktop of another monitor.

With `key-mapping.alt = 'right'` and `reload-config`. Before the steps about the permission, have another way to end the app, such as
`ssh` from another device and `killall Bloodspace`: a mistake there blocks all input.

- [ ] The left Option key types `@`, `$`, `|`, `[`, `]`, `{`, `}` and `\`. Accents such as `~` work, and so do Option and an arrow key in a text.
- [ ] The right Option key runs the shortcuts, also with Shift, also in the mode `service`, with the arrow keys and with caps lock on.
- [ ] Quick presses: right Option and a key almost at once, many times. No character appears in the app.
- [ ] Hold a shortcut for some seconds. It runs once, nothing is typed, also if Option goes up first or the shortcut changes the mode.
- [ ] Both Option keys down: the shortcut runs. Then the left one alone types again.
- [ ] Type quickly in a large document while Bloodspace moves many windows, shows an alert or has its menu open. Nothing lags.
- [ ] `enable off` types with both keys. `enable on`, and `'both'` with `reload-config`, bring the shortcuts of both back.
- [ ] A password field, sleep, the lock screen and switching users: afterwards both keys work as before.
- [ ] `kill -STOP` Bloodspace: typing goes on after a moment. After `kill -CONT` the shortcuts work. `kill -9`: typing goes on.
- [ ] Take the Accessibility permission away in System Settings, then once more with "-". Keyboard and mouse go on working at once, and
      the menu shows a triangle. After it is given back, the shortcuts work within about five seconds.
- [ ] An external keyboard, and a tool that changes keys, such as Karabiner.

## 5. Monitors and the lock screen

- [ ] Lock and unlock the screen, and let the Mac sleep. The layout is the same.
- [ ] Unplug a monitor and plug it in again. Change the resolution, the arrangement, and the main monitor.
- [ ] Show, hide and move the Dock.

## 6. Menu and messages

- [ ] The splatter and the label in light and dark mode, also with a light wallpaper in dark mode, in all styles, also with an emoji as the name of a workspace. The style survives a restart.
- [ ] Workspaces and shortcuts in the menu. The label goes on changing while the menu is open.
- [ ] A config with an error: the message window lists it and comes to the front. Try cmd-c, cmd-a, cmd-r, cmd-comma, cmd-w and Enter.
      Its "Reload" button goes away while Bloodspace is disabled.
- [ ] Two copies started from Finder: the second one says why it can't start.
- [ ] `volume up`, `down`, `set 50`, `set 0`, `mute-toggle`, also with an output that has no volume, such as some HDMI
      monitors. The bar at the right edge goes away after two seconds, also over a fullscreen app.
- [ ] `start-at-login` on and off, seen in System Settings.
- [ ] "Open config".

## 7. Programs and files

- [ ] `exec-and-forget` starts a program and leaves no zombie: `ps -axo stat,command | grep '^Z'`. A program that was started this way
      goes on after Bloodspace has quit, also when it prints errors. Try it with the app started by `open` and
      from a terminal.
- [ ] `auto-reload-config` with vim, TextEdit and VS Code.

## 8. Removal

- [ ] `tools/uninstall.sh` as in [UNINSTALL.md](UNINSTALL.md). The login item and the permission are gone, and no process is left.
      Turn on start at login before, and look for it in System Settings afterwards.

Not testable on macOS 26: the permission prompt of macOS 27.3 and later.
