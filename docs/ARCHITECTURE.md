# Architecture

Start here if you want to change Bloodspace. This document explains the parts, how they work together,
and where to find them. [DESIGN.md](DESIGN.md) has the reasons, [BEHAVIOR.md](BEHAVIOR.md) says what
users see.

Bloodspace is one app and one command line tool:

- **The app** (`Bloodspace.app`), also called the server, manages the windows.
- **The client** (`bloodspace`) sends one command to the app through a Unix socket and prints the answer.

Some words in the code:

| Word | Meaning |
|---|---|
| core | The one thread that owns all state and makes all decisions |
| `World` | All state of the window manager, in one value (`wm/world.blood`) |
| session | One run of the core that handles a command or an event from start to end |
| refresh | A session that asks all apps which windows they have. AeroSpace calls it a heavy session |
| service, layer | In Blood, a service is an interface to the outside, and a layer is an implementation of it. A function that uses a service says so with `needs` |
| macOS layer | The package `mac`, which talks to the real macOS |
| host | The program around the core. It starts the core and outlives it |
| trap | Blood's crash, for example after an index out of bounds. No cleanup code of the program runs |

## Packages

The repository is one Blood workspace. A package can use only what its `package.blood` lists.

| Package | Contents | Uses |
|---|---|---|
| `common/` | Command arguments and their parsers, help texts, geometry, the socket protocol | Blood's `regex` package |
| `wm/` | The window manager: tree, layout, focus, monitors, commands, config. Also `FakeMac`, the fake macOS | `common`, Blood's `toml` package. No files, sockets or macOS |
| `mac/` | The macOS layer | `common`, `wm`, macOS |
| `server/` | Start and end of the server, the event loop, the socket | `common`, `wm`, files, sockets, threads |
| `app/` | The app: `server` on the macOS layer | `common`, `wm`, `mac`, `server` |
| `server_fake/` | `server` on `FakeMac`, for tests. Never part of the app | `common`, `wm`, `server` |
| `cli/` | The client | `common`, sockets |

Only `app` depends on `mac`. So no test of `wm`, `server` or `server_fake` can move a real window. Keep it
that way; `tools/done.sh` checks it.

`tools/` has the scripts that build, install and test. `mac/test/`, `mac/test_ui/` and `cli/test/` have
tests that need a program of their own.

## The interface to macOS

`wm/mac.blood` defines everything that the window manager wants from macOS, as two services:

- `Mac` has the questions and actions, such as `Mac.read` and `Mac.set_frame`.
- `MacEvents` is the queue of what happened, such as `MacEvent.KeyPressed` or `MacEvent.Quit`.

There are two implementations: `mac.Live` in `mac/live.blood` for the real macOS, and `FakeMac` in
`wm/fake_mac.blood` for tests. `ReadOnlyMac` in `wm/read_only.blood` wraps either of them for the option
`--read-only` and drops the calls that move, close, minimize or focus a window.

macOS never calls into the core. Whatever happens becomes an event in the queue, and the core takes the
events out one at a time.

The server also needs a few things from the program around it, such as its arguments and the wait for
the permission. They are in the service `Host` in `server/host.blood`.

## Threads and tasks

| Thread | Does |
|---|---|
| Main thread | Everything that macOS wants there: the menu, alerts, hotkeys, notifications. It posts events and decides nothing |
| Core | Owns the `World`. Runs the event loop, all sessions and all commands |
| Socket task | Serves all clients in one loop (`serve` in `server/sockets.blood`) |
| One thread per app | Asks and moves the windows of that app, so an app that hangs blocks only its own thread |

They share little:

- **The event queue.** Any thread can add an event, and only the core takes them out.
- **`Link`** in `server/link.blood` connects the core and the socket task. Requests go one way, answers and
  events the other. The core never touches a socket, and the socket task never touches the `World`.
- **The work for the app threads.** The core hands out reads and waits for them. Changes to windows return at
  once.

## The event loop

`step` in `server/session.blood` handles one event:

1. It takes the most urgent event. The order is that of the cases of `MacEvent`: quit, client
   requests, hotkeys, menu, mouse, everything else.
2. A client request runs a command (`run_job` in `server/session.blood`). All other events go to
   `World.handle_event` in `wm/events.blood`.
3. If no event waits but a refresh was asked for, it runs `World.refresh_if_pending`.
4. It sends what happened to the clients that subscribed.

Of equal events only the last is kept, so dragging a window doesn't build a backlog. Hotkeys, menu
clicks and requests are never merged. Because an event can be old, handlers ask for the mouse position
and button as they are now.

## The window tree

Windows are the leaves of a tree. `Tree` in `wm/tree.blood` has all nodes in one list. Nodes refer to each
other by `NodeId`, which notices when its node is gone.

```text
Monitor
  Workspaces
    Workspace "1"
      Tiling (horizontal, tiles)     the root container
        Window
        Tiling (vertical, accordion)
          Window
          Window
      Floating      windows that keep their own place
      Fullscreen    windows in macOS's own fullscreen
      HiddenApps    windows of apps hidden with cmd-h
Minimized           one for all workspaces
Popup               tooltips and the like, which aren't managed
```

- `Tree.bind`, `Tree.unbind` and `Tree.remove` change the structure. `Tree.edit` changes the data of a node.
  `can_contain` in `wm/tree.blood` says what fits where.
- Each node also has its children in the order of last use. This decides, for example, who gets the focus
  when a window closes.
- `World.normalize_containers` in `wm/normalize.blood` removes containers that are empty or have one
  child, as far as the config allows.
- `Tree.broken` finds damaged links. Property tests call it after random changes.

## From a key press to a moved window

Take `alt-shift-l`, which the default config binds to `move right`. All of this runs on the core:

```text
step                             server/session.blood     takes KeyPressed out of the queue
  World.handle_event             wm/events.blood
  World.key_pressed              wm/events.blood         finds the binding in the current mode
  World.light_session            wm/session.blood        surrounds the command, see below
    run_shell                    wm/shell_run.blood      runs the command line
    run_command                  wm/run_command.blood    picks the command
    run_move                     wm/commands/move.blood  changes the tree
    World.layout_workspaces      wm/layout.blood         starts the layout
    World.layout_node            wm/layout.blood         computes the frame of each window
    World.set_ax_frame           wm/layout.blood         hands it to the macOS layer
```

[The shim](#the-shim-objective-c) shows what happens before and after that.

`World.light_session` in `wm/session.blood` surrounds every command, hotkey and mouse action:

1. Copy the screens and what is known about the apps from macOS.
2. Ask which window has the focus of macOS, and follow it.
3. Clean up the model with `World.refresh_model`. This also runs the focus callbacks.
4. Run the command, and clean up again.
5. Update the menu bar, move the windows, and give the focus to the right window.
6. Ask for a refresh, and keep a copy of the layout for a crash.

A focus that follows the mouse needs neither the layout nor the refresh.

A command from the client gets there on another way. The client reads its arguments with `parse_cmd` in
`common/parse_cmd.blood`, so it reports mistakes without a server. The socket task reads the request
(`Connection.next_work` in `server/connection.blood`), puts it into the `Link` and posts `MacEvent.Request`.
`run_request` in `server/session.blood` parses the arguments again, and `World.run_request` in
`wm/session.blood` runs the command. The answer goes back through the `Link`.

## A refresh, and how it is interrupted

Most events from macOS, such as a new window, only call `World.schedule_refresh`. It sets a flag, so a
hundred events cause one refresh. `World.refresh` in `wm/session.blood` then does this:

1. Follow the focus of macOS.
2. If asked to, move the windows as far as the model already knows. That is faster than asking all apps.
3. Ask all apps at once for their windows, remove the closed ones and register the new ones
   (`World.refresh_windows` in `wm/refresh.blood`). For a new window, `World.window_or_register` in
   `wm/detect_window.blood` finds its place and runs `on-window-detected`.
4. Look for windows that were minimized, put into fullscreen or hidden, and for those that came back
   (`World.normalize_layout_reason` in `wm/layout_reason.blood`).
5. Move the windows.

The reads in a refresh are `ReadMode.Cancellable`. When a quit, a request, a hotkey or a menu click waits,
`Mac.read` returns nothing, and the refresh ends with the error `Cancelled`. The flag stays set. The core
handles the event, and then the refresh starts again.

An app that needs longer than a second to answer keeps its windows for now. If its late answer is news, a
notification asks for another refresh, which uses that answer.

A refresh can stop only where it waits for a read, and the tree is whole at each of these places. The test
"a refresh can be interrupted at every read" in `wm/refresh_tests.blood` tries them all.

A command is never interrupted. Only the layout after it can be, and then the next refresh starts
with that layout.

## Starting

`run` in `server/server.blood` is the whole life of the server, and `start` in the same file its beginning:

1. Read the arguments (`parse_args` in `server/args.blood`).
2. Refuse to go on if AeroSpace or another Bloodspace runs (`claim` in `server/instance.blood`).
3. Wait for the Accessibility permission.
4. Read the config and open the socket.
5. Register all windows, restore the layout of the last run, and run `after-startup-command`
   (`World.start` in `wm/startup.blood`). Then the event loop begins.

## Quitting, and bringing the windows back

macOS has no workspaces, so Bloodspace moves the windows of invisible ones almost completely off the
screen. If it just ended, they would stay there. It ends in one of three ways:

| What happens | Who brings the windows back |
|---|---|
| The menu, `bloodspace quit-server`, SIGTERM, SIGINT or logout | The core, with `World.shut_down` in `wm/quit.blood`. It moves every window back onto the main monitor, waits until that is done, and saves the layout for the next start |
| The core doesn't quit in time | The host, from its own records |
| The core traps | The host, from its own records. It also saves the layout from after the last session, and the next start asks whether to restore it |

For the first way, all but `quit-server` become the event `MacEvent.Quit`. `quit-server` sets
`World.quit_requested`, and its client gets the answer before the windows move. After the core, the
socket task sends what is left, for at most a second, and ends too.

For the last way, every session after the start hands the layout to the host (`World.keep_world_for_crash` in
`wm/persisted.blood`). After a trap the core can't do anything anymore. A trap in the socket task ends the
core as well: `run_core` in `server/server.blood` stops its loop.

Nothing brings the windows back after `kill -9` or a crash of the host. The next start finds them and
arranges them again.

[The host](#the-host-objective-c) explains how it does its part.

## Tests

From the narrowest to the widest:

| Layer | Where | What it covers |
|---|---|---|
| Unit tests | `*_tests.blood` next to the code | Single functions and commands, most of them on `FakeMac`. Many are ports of AeroSpace's tests and have their names |
| Property tests | in the same files | Rules for random input, such as "any sequence of commands keeps the tree whole" in `wm/commands/shared_tests.blood` |
| Window types | `wm/testdata/ax_dumps_tests.blood` | Real windows that were reported to AeroSpace. `tools/ax-dumps-convert.py` makes this file |
| Sessions | `wm/session_tests.blood`, `wm/refresh_tests.blood` | Start, quit, lock screen, monitors, interruption |
| Server under load | `server_fake/gates_tests.blood` | Real sockets and threads, apps that hang, clients that misbehave |
| Client | `cli/test/run.sh` | The built client against a scripted server |
| End to end | `tools/e2e.sh` | The real client and server on the fake macOS |
| Installation | `tools/test-install.sh` | Build, install, update and remove in a temporary folder |

`blood test` runs the first five. [CHECKS.md](CHECKS.md) describes the scripts, and `tools/done.sh` runs
everything.

To write a test for `wm`, start with `test_world` in `wm/test_world.blood`. The top of that file has an
example. `tools/e2e.sh` controls the fake macOS with the commands listed in `server_fake/control.blood`.

## Common changes

**Add a command.** Add a case to `CmdArgs` in `common/cmd.blood`, its parser to `common/parse_cmd.blood` and its
help text to `common/help.blood`. Then add a file in `wm/commands/` and a line in `wm/run_command.blood`. If
the command changes the tree, add it to `resets_closed_windows_cache` in `wm/refresh_model.blood`. Otherwise
the next unlock of the screen brings an old layout back. Shell completion comes from the client's help.

**Add a key to the config.** Add a field to `Config` in `wm/config.blood`, read it in
`wm/config_parser.blood`, and describe it in `wm/default_config.blood`.

**Ask macOS for something new.** Add a function to `Mac` in `wm/mac.blood`, then to `wm/fake_mac.blood` and
`mac/live.blood`. If it changes a window, block it in `ReadOnlyMac`.

## The shim (Objective-C)

The macOS layer is mostly Objective-C, because Blood has no bindings for the APIs it needs. These files
are the **shim**. `mac/live.blood` calls them from Blood.

| Files | Contents |
|---|---|
| `mac/shim_ax_queue.m` | The event queue and the list of hotkeys |
| `mac/shim_ax_jobs.m` | The app threads and their jobs |
| `mac/shim_ax_app.m` | All calls to other apps, through the Accessibility API (AX) |
| `mac/shim_ax_sys.m` | Screens, running apps, mouse, app notifications, and the start of all this |
| `mac/shim_ax_hotkeys.m`, `mac/shim_ax_volume.m`, `mac/shim_ax_spawn.m`, `mac/shim_ax_watch.m` | Hotkeys, volume, starting programs, watching the config file |
| `mac/shim_ui.m`, `mac/shim_ui_label.m`, `mac/shim_ui_windows.m` | The menu bar item, its menu, and Bloodspace's own windows |
| `mac/shim_ui_app.m`, `mac/shim_ui_crash.m` | Arguments, permission, alerts, start at login, crash files |

This is what happens around the core when a key press moves a window:

```text
main thread   on_hotkey          mac/shim_ax_hotkeys.m   macOS reports the key
              bs_key_pressed     mac/shim_ax_queue.m     puts it into the queue
core          bs_next            mac/shim_ax_queue.m     gives it to the event loop
              ...
              send_frame         mac/live.blood          gets the frame
              bs_ax_set_frame    mac/shim_ax_sys.m
              bs_jobs_write      mac/shim_ax_jobs.m      queues a job and returns
app thread    step               mac/shim_ax_jobs.m      takes the job
              write_app          mac/shim_ax_app.m       sets size, position and size again
```

- **Events.** `bs_post` in `mac/shim_ax_queue.m` works from any thread.
- **Reads.** `bs_jobs_read` in `mac/shim_ax_jobs.m` gives each app its questions and waits for the answers, a
  time limit, or an urgent event (`bs_urgent_waits`).
- **Writes.** Moving, native fullscreen and minimizing share one slot per window. A new write replaces one that
  still waits. The focus has one slot for all apps.
- **One lock** guards the events, the jobs and the hotkeys.
- **Screens.** The main thread publishes a copy (`bs_screens_publish` in `mac/shim_ax_sys.m`), and the core
  reads the copy.

`mac/test/run.sh` tests the queue, the threads and the byte format with a fake app, and `mac/test_ui/run.sh` the
menu and the windows without showing them. Both also run with sanitizers, which find memory errors. No test covers
`mac/shim_ax_app.m` with a real app, because that needs the permission.

## The bytes between Blood and the shim (codec)

Most calls between Blood and the shim pass plain numbers. Lists and structures travel as bytes.
`mac/codec.blood` and `mac/shim_ax_codec.m` have to agree on them. `mac/test/golden.txt` has examples, and the
tests of both sides compare with it.

A call that returns bytes gives only their length, and `bs_take` then copies them. Bytes that can't be read
mean that both sides don't fit together, so `decoded` in `mac/live.blood` traps.

The content of the menu goes the other way as JSON, from `tray_json` in `mac/ui.blood`.

## The host (Objective-C)

The host is `app/main.m`. The core is a library in it, with one function: `bs_core_run`, which is `run` in
`app/core.blood`. That function chooses the real layers and calls `server.run`.

`main` starts the core on a thread of its own and then runs the main loop of macOS.

- **Quitting.** The menu, the signals and logout all arrive in `applicationShouldTerminate` in `app/main.m`. It
  posts the quit event and tells macOS to wait. When the core returns, `coreReturned` lets the app end.
- **A core that hangs.** `applicationShouldTerminate` also starts a timer of 10 seconds. When it fires, the host
  restores the windows itself.
- **A trap.** It makes `bs_core_run` return, and `blood_last_trap_code` tells the reason. `run_core` in
  `app/main.m` then restores the windows, writes the layout that the core left (`bs_app_save_crash_file` in
  `mac/shim_ui_app.m`), shows a report (`bs_app_report_crash` in `mac/shim_ui_crash.m`) and ends the process.

The host restores with `bs_ax_restore_all` in `mac/shim_ax_sys.m`. This works without the core, because the shim
remembers each window and the size it had when it was found.

`mac/test_ui/run.sh` runs the host with a small core that quits, hangs or traps.

## The native build (Objective-C)

`tools/build-app.sh` works on a copy of the sources:

1. It writes the version and the commit into `common/version.blood`.
2. Blood builds the client, and builds `app` as a static library. The library includes the shim.
3. It refuses to go on if test code, such as `FakeMac`, is in the library.
4. `clang` compiles `app/main.m` and links it with the library.
5. It creates the shell completion, puts the app together with `app/Info.plist`, and signs everything.

The macOS frameworks are named in the `.m` files with `BS_LINK` from `mac/shim.h`, because Blood can't build a
static library from a package that lists frameworks.
