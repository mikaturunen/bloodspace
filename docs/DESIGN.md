# Design decisions

Why Bloodspace is built the way it is. [ARCHITECTURE.md](ARCHITECTURE.md) describes the parts and explains the
words used here. [The last section](#decided-differently-from-the-plan) says where the code differs from the
[plan](PLAN.md) that it was built from.

## Users can rely on it

People put commands, output and exit codes of a window manager into their configs and scripts. So these change only
on purpose, with their tests and documents, and old names go on working where that costs little.

The first version was compared with a finished window manager, AeroSpace, file by file
([CONFORMANCE.md](CONFORMANCE.md)). Comments such as "as in AeroSpace", or with the name of a Swift file, point to that
comparison. They explain why something is the way it is, and don't bind later versions.

## One owner for all state

All state is in one `World` value (`wm/world.blood`). The core owns it and passes it to every function that needs
it. There are no global variables in `wm` and no locks around the model.

Every session runs from start to end, so nothing changes under its feet. The cost: while the
core waits for an app, it does nothing else. The next two decisions deal with that.

## Asking all apps at once, with a time limit

Asking another app about its windows can take long, and an app that hangs never answers. So:

- Each app has its own thread. A session asks all apps at the same time and waits once, for one second at
  most (`Mac.read` in `wm/mac.blood`). Only the first look at the start may take ten, because the windows
  still have to find their old places then (`ReadMode.Startup`).
- `Attr.Timeout` isn't the same as `Attr.Absent`. The windows of an app that doesn't answer stay where they are,
  instead of being taken for closed.
- A late answer isn't lost. It counts for the next look. Otherwise an app that is always too slow would never
  get its windows managed.
- Moving a window doesn't wait. If a window gets a new frame before the old one was applied, the old one
  is dropped.

## Commands first, refreshes later

A command works with what the model knows, which is fast. A refresh asks all apps, which is slow, so
it only sets a flag. A waiting command interrupts a running refresh, but nothing interrupts a command.

A refresh can stop only while it waits for macOS. Between two reads, the code brings the tree back into order.
This rule replaces a rollback, and a test tries every place (`wm/refresh_tests.blood`).

## macOS never calls the core

Every callback from macOS that reports something becomes an event in a queue. This avoids two threads in the model
and calls into the core while it is busy.

Events can be old when the core sees them. That is why a drag reads the mouse as it is now
(`wm/mouse.blood`), and why equal events are merged.

Hotkeys carry one more rule. A press that still waits while the mode changes runs the new mode's binding of the
same key. So a quickly typed `alt-r`, `h` works.

## The tree is a list of nodes

Nodes are in one list and refer to each other by `NodeId`, a position and a generation (`wm/tree.blood`). Blood
has no objects that point at each other, and the generation makes the use of a removed node a trap instead of
a silent mistake.

`Node` has the fields for all kinds of nodes, and only some matter for each kind. An enum with data for each kind
would be safer, but Blood can't change a value inside of a `match`.

Workspaces and windows are kept by name or `WindowId` across sessions, never by `NodeId`.

## The full width of a single window is a state of its own

`single-window-full-width` isn't a variant of `fullscreen`, which also covers other tiles and belongs to a window. This one
belongs to a workspace and must never wait unseen for a later moment. So the command refuses whenever it would
change nothing on the screen.

- `World.full_width_windows` keeps the window's id by the name of the workspace, so another window never inherits the width.
- `World.forget_full_width` in `wm/commands/single_window_full_width.blood` looks at all workspaces at the start of each
  session and before each layout. The first catches a refresh that was interrupted before its layout. It doesn't run after
  each command, because a callback may still float a new window that nobody has seen as a tile.
- If all windows vanish at once, nothing is forgotten, because that happens around the lock screen.

## macOS behind a service

The window manager knows macOS only through the services `Mac` and `MacEvents`. The compiler refuses a function in
`wm` that reaches it in another way. This gives us:

- tests of the whole window manager without a real window, with several screens and apps that hang
- `server_fake`, the real server on a fake macOS
- `--read-only`, which is one more layer (`ReadOnlyMac` in `wm/read_only.blood`)

Decisions belong into `wm`, and the macOS layer only does what it is told. For example, the layer reads the
attributes of a window, and `window_type` in `wm/window_type.blood` decides whether it floats. That made it
possible to test the rules against the attributes of 139 real windows.

## The app is a package of its own

`server` doesn't depend on `mac`. Only `app` puts the two together. Then no test of the server can reach real windows
by accident, and the build refuses an app that contains test code (`tools/build-app.sh`).

## Screens are a copy

A session copies the screens at its start (`World.sync_screens` in `wm/monitors.blood`) and works with that copy
until it ends. macOS allows questions about screens only on the main thread, and a core that waited for the main
thread could block both.

## The lock screen

While the screen is locked, macOS says that every window is closed. Four rules keep the layout:

1. Nothing is taken for closed while the lock screen is in front (`World.refresh_windows` in `wm/refresh.blood`).
2. Notifications of the lock screen are ignored.
3. The windows of the lock screen are never registered.
4. Around the lock, windows can still vanish. So before the first one goes, the tree is saved in
   `World.closed_windows`. When one of these windows comes back, all return to their places (`wm/frozen.blood`).

A command that changes the layout makes the saved tree useless and has to delete it. That is what
`resets_closed_windows_cache` in `wm/refresh_model.blood` is for.

## Bringing windows back is the most important promise

Windows of invisible workspaces are nearly off the screen. If Bloodspace ended without putting them back, the
user would have to search for them. So:

- Every normal way to quit goes through the core, which restores all windows before it saves the layout. That
  includes logout: macOS is told to wait.
- **A second process restores after a crash.** A trap ends the whole process at once, and so do a force quit and `kill -9`.
  So nothing inside the app can do it. The [watchdog](ARCHITECTURE.md#the-watchdog) can, whatever ended the app.
- The app stays the process that macOS starts, and the watchdog is its child. So the Dock, logout, the login item and the
  permission see one normal app.
- The watchdog waits for the end of the pipe before it moves anything. Until then the app could still move windows.
- The host sets a limit for a core that hangs. It ends the process and leaves the restoring to the watchdog, because the
  threads of a hanging core could still move windows.
- The watchdog has a lock of its own, so that a new app doesn't start in the middle of the restoring. The new app waits
  for it only 5 seconds, because a watchdog that hangs must not keep the user from starting Bloodspace.
- stderr goes to a file and not to the watchdog through a pipe. If the reader of a pipe dies, the next message
  would end the app or a program that it started (`mac/crash.blood`).
- A layout from before a crash is restored only if the user agrees, because it may have caused the crash.

Whether the watchdog keeps the Accessibility permission after the app's death is still open. The first section of
[LIVE_RUN.md](LIVE_RUN.md) tests it.

## One task for all clients

One loop serves all clients (`server/sockets.blood`) and never waits for a single one. A client that is slow,
silent or gone holds up neither the others nor the core.

- A subscriber that doesn't read is dropped, instead of filling the memory with its events.
- There is a limit for clients, because macOS limits the open files of an app. Idle ones have to go first.
- A lock file next to the socket makes sure that two servers which start at the same moment don't both run
  (`server/instance.blood`). The file stays, because deleting it would allow exactly that.
- Only the user can open the socket.

## Room for a config from AeroSpace

Bloodspace has its own config, socket, bundle id and environment variables. If there is no config for
Bloodspace, it reads AeroSpace's, and programs that it starts get the variables under both names. That makes
[switching](SWITCHING.md) easy.

It refuses to start while AeroSpace runs, because both apps would move the same windows.

## The macOS layer in Blood

The first version of this layer was in Objective-C. It was replaced because the whole app should be in Blood
([Q17](QUESTIONS.md#q17-may-the-macos-layer-stay-in-objective-c),
[Q20](QUESTIONS.md#q20-are-bloods-gaps-and-its-age-a-reason-to-keep-objective-c-or-to-use-another-language)). "Phase 6" in the
[plan](PLAN.md) has the experiments behind these decisions.

- **One package calls macOS.** `mac/package.blood` allows foreign functions and lists the libraries of macOS.
- **AppKit runs the main loop.** A main loop of our own hangs when macOS waits for the app to quit.
- **Two kinds of callbacks.** One that reports something only posts to the `Hub`. One that must answer at once copies
  what it needs first. Neither holds a lock while macOS can call back, because the second call would find it taken and
  lose its event.
- **Constants come from their symbols.** The name of a constant isn't always its value, and macOS doesn't complain about a
  wrong one.
- **Work for the main thread doesn't use the main queue of macOS**, because that stands still while an alert is open
  (`mac/main_thread.blood`).
- **A fake under the app threads.** `mac/jobs.blood` reaches apps only through the service `Backend`. So its tests can use
  apps that hang or answer late.
- **Hotkeys through Carbon.** It keeps a key away from the app in front without any permission, and macOS itself does the comparing.
  Other keys don't wait for Bloodspace. [One Option key](#one-option-key-for-shortcuts) is the exception.
- **A private function.** `_AXUIElementGetWindow` gives the id of a window. macOS has no public way. A new macOS could change it.
- **A separate program for the login item.** An older app wouldn't know an argument for it, and would simply start.

## One Option key for shortcuts

`key-mapping.alt` chooses which Option key `alt` means. It is a single setting next to the layout, because it says what a name in the
shortcuts stands for. The shortcuts, their texts and `trigger-binding` don't know about it: the side travels beside the hotkeys
in `Mac.set_hotkeys`.

Carbon can't do it. Its header calls the bit for the right Option key "Not supported on Mac OS X", and ignoring the left key in the handler would be too
late, because the app doesn't get the press anymore. So the shortcuts with `alt` come from an event tap (`mac/key_tap.blood`),
and all others stay with Carbon. With `both`, the default, there is neither a tap nor its thread.

- **Permission.** A tap that can take keys away needs Accessibility, which Bloodspace has, and not Input Monitoring.
- **The danger.** If the user takes that permission away, macOS leaves the tap in place, and the keyboard and mouse of the whole Mac wait
  for it until the app ends. Other apps had this bug ([Handy](https://github.com/cjpais/Handy/issues/1281),
  [Thaw](https://github.com/thaw-app/Thaw/issues/1930)). So the thread asks again whenever macOS announces a changed permission
  (`com.apple.tcc.access.changed`), half a second later, after macOS switched the tap off, and every 30 seconds. `step_tap` decides.
  It removes the tap if the answer is no, and never just switches it on again.
- **The question is a second tap** for events that never come. The simpler question, whether macOS trusts the process, can go on getting a yes.
- **A thread of its own.** Typing in all apps waits for the tap, so it must not depend on the main thread, which draws and shows alerts.
- **It stays between modes**, also in one without `alt`, so that no press slips through while it is made again. When it isn't needed
  anymore, it waits for the end of a press.
- **Password fields** hide the keys from taps too. The badge for blocked shortcuts explains it as before.
- **If the app dies or hangs,** typing goes on: macOS removes the tap with the process, and switches off one that doesn't answer.
- **A known limit.** Shortcuts with and without `alt` arrive on two threads. If the main thread is busy, two very quick ones can change
  their order.

Rejected: registering the Carbon hotkeys only while the right Option key is down. macOS reports that key while the next one is
typed already, so quick presses would type characters, and a missed release would leave the hotkeys on.

## Decided differently from the plan

A reason is given only where a comment, a question or a test records it.

| Topic | [Plan](PLAN.md) | Now |
|---|---|---|
| Nodes | The enum of kinds holds data that rarely changes | `NodeKind` holds nothing, and all data is in `Node` |
| Interface to macOS | One service `Mac` | Events have a service of their own, `MacEvents`, and it is the only one of the two that the socket task uses |
| Late answers | Reads carry a number, and answers with an old number are dropped | There are no numbers. A late answer about an app's windows counts for the next read, because an app that is always too slow would otherwise never get its windows managed (`JobsState.answer_with_late_windows` in `mac/jobs.blood`, [QUESTIONS.md](QUESTIONS.md) Q18). Other late answers are dropped |
| Clients | Several workers for requests, and subscribers apart from them | One task and one loop for all, so that a slow or silent client holds up neither the others nor the core (`server/sockets.blood`) |
| Layout after a crash | Design item 8 only restores the windows | The app leaves a layout with the watchdog after each session, and the next start asks whether to restore it ([QUESTIONS.md](QUESTIONS.md) Q10) |
| Crash and host | Design item 8: an Objective-C program survives a trap of the core and restores the windows | "Phase 6" replaces that: a trap ends the app, and the watchdog restores |
| Sizes after a crash | Design item 8: the sizes of floating windows | The size that each window had when it was found |
| `--read-only` | Not described | The layer `ReadOnlyMac` drops the calls that change a window ([QUESTIONS.md](QUESTIONS.md) Q14) |
