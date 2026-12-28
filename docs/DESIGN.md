# Design decisions

Why Bloodspace is built the way it is. [ARCHITECTURE.md](ARCHITECTURE.md) describes the parts and explains the
words used here. [The last section](#decided-differently-from-the-plan) says where the code differs from the
[plan](PLAN.md) that it was built from.

## A port, not a new design

Bloodspace does what AeroSpace does, in the same order, with the same error texts and exit codes. Users can
switch without learning anything new, and AeroSpace's tests and bug fixes apply here too.

- Functions are named after AeroSpace's, in snake_case, and the comment at the top of a file names the Swift
  file it follows. So both sources can be read side by side.
- A difference needs a reason, and rows in [CONFORMANCE.md](CONFORMANCE.md) and [BEHAVIOR.md](BEHAVIOR.md).
- Configs for AeroSpace keep working, and so do scripts that read its environment variables.

## One owner for all state

All state is in one `World` value (`wm/world.blood`). The core owns it and passes it to every function that needs
it. There are no global variables in `wm` and no locks around the model.

AeroSpace has one owner as well, Swift's main actor. But its functions can pause in the middle, and others
run meanwhile. Here every session runs from start to end, so nothing changes under its feet. The cost: while the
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

Every callback from macOS becomes an event in a queue. This avoids two threads in the model, calls into the
core while it is busy, and traps inside a callback, which would end the process at once.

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

## macOS behind a service

The window manager knows macOS only through the services `Mac` and `MacEvents`. The compiler refuses a function in
`wm` that reaches it in another way. This gives us:

- tests of the whole window manager without a real window, with several screens and apps that hang
- `server_fake`, the real server on a fake macOS
- `--read-only`, which is one more layer (`ReadOnlyMac` in `wm/read_only.blood`)

Decisions belong into `wm`, and the macOS layer only does what it is told. For example, the layer reads the
attributes of a window, and `window_type` in `wm/window_type.blood` decides whether it floats. That made it
possible to test the rules against 139 real windows from AeroSpace's collection.

## The app is a package of its own

`server` doesn't depend on `mac`. Only `app` puts the two together. Then no test program can reach real windows
by accident, and the build refuses a library that contains test code (`tools/build-app.sh`).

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

- Every normal way to quit goes through the core, which restores all windows before it saves the layout.
- After a trap, no code of the core can run. The host therefore has its own records and doesn't use the core.
- The host sets a limit for a core that hangs.
- A layout from before a trap is restored only if the user agrees, because it may have caused the trap.

## One task for all clients

One loop serves all clients (`server/sockets.blood`) and never waits for a single one. A client that is slow,
silent or gone holds up neither the others nor the core.

- A subscriber that doesn't read is dropped, instead of filling the memory with its events.
- There is a limit for clients, because macOS limits the open files of an app. Idle ones have to go first.
- A lock file next to the socket makes sure that two servers which start at the same moment don't both run
  (`server/instance.blood`). The file stays, because deleting it would allow exactly that.
- Only the user can open the socket.

## Own names, and AeroSpace's as a fallback

Bloodspace has its own config, socket, bundle id and environment variables, so both apps can be installed. If
there is no config for Bloodspace, it reads AeroSpace's. Programs that it starts get the variables under both
names.

It refuses to start while AeroSpace runs, because both would move the same windows.

## The Objective-C layer

**This layer is being replaced.** Version one will have the macOS layer and the host in Blood
([Q17](QUESTIONS.md#q17-may-the-macos-layer-stay-in-objective-c), "Phase 6" in the [plan](PLAN.md)). Until then, this
section describes what is there now.

- **Why Objective-C.** Blood has no bindings for the Accessibility API, the menu bar, hotkeys or watching the
  mouse. Swift isn't an option, because Blood builds C and Objective-C files itself.
- **Bytes instead of structures.** Lists and structures pass between Blood and the shim as bytes with a fixed
  format. Both sides are tested against the same file, `mac/test/golden.txt`.
- **The host is the main program.** The first prototype showed that a trap makes the call of a Blood library
  return, while it would end a Blood program. So `app/main.m` is the program, and the core is a library in it.
- **Hotkeys through Carbon.** It is the only API that keeps a key away from the app in front without another
  permission.
- **A private function.** `_AXUIElementGetWindow` gives the id of a window. macOS has no public way, and AeroSpace
  uses it too. A new macOS could change it.

## Decided differently from the plan

A reason is given only where a comment, a question or a test records it.

| Topic | [Plan](PLAN.md) | Now |
|---|---|---|
| Nodes | The enum of kinds holds data that rarely changes | `NodeKind` holds nothing, and all data is in `Node` |
| Interface to macOS | One service `Mac` | Events have a service of their own, `MacEvents`, and it is the only one of the two that the socket task uses |
| Late answers | Reads carry a number, and answers with an old number are dropped | There are no numbers. A late answer about an app's windows counts for the next read, because an app that is always too slow would otherwise never get its windows managed (`end_batch` in `mac/shim_ax_jobs.m`, [QUESTIONS.md](QUESTIONS.md) Q18). Other late answers are dropped |
| Clients | Several workers for requests, and subscribers apart from them | One task and one loop for all, so that a slow or silent client holds up neither the others nor the core (`server/sockets.blood`) |
| Layout after a crash | Not planned. The host only restores the windows | The core leaves a layout with the host after each session, and the next start asks whether to restore it, as AeroSpace does ([QUESTIONS.md](QUESTIONS.md) Q10) |
| Logout | A notification waits for the core | macOS is told to wait, and gets its answer when the core is done (`applicationShouldTerminate` in `app/main.m`) |
| Sizes that the host restores | The sizes of floating windows | The size that each window had when it was found |
| Frameworks of macOS | Named when the app is linked | Named in each file that needs them (`BS_LINK` in `mac/shim.h`), because Blood can't build a static library from a package that lists them (`mac/package.blood`) |
| `--read-only` | Not described | The layer `ReadOnlyMac` drops the calls that AeroSpace guards with checks ([QUESTIONS.md](QUESTIONS.md) Q14) |
