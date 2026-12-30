# Architecture

Start here if you want to change Bloodspace. This document explains the parts, how they work together,
and where to find them. [DESIGN.md](DESIGN.md) has the reasons, [BEHAVIOR.md](BEHAVIOR.md) says what
users see.

Bloodspace is one app and one command line tool, both in Blood:

- **The app** (`Bloodspace.app`), also called the server, manages the windows.
- **The client** (`bloodspace`) sends one command to the app through a Unix socket and prints the answer.

Some words in the code:

| Word | Meaning |
|---|---|
| core | The one thread that owns all state and makes all decisions |
| `World` | All state of the window manager, in one value (`wm/world.blood`) |
| session | One run of the core that handles a command or an event from start to end |
| refresh | A session that asks all apps which windows they have. |
| service, layer | In Blood, a service is an interface to the outside, and a layer is an implementation of it. A function that uses a service says so with `needs` |
| macOS layer | The package `mac`, which talks to the real macOS |
| host | The part of the app that owns the main thread. It starts the core and ends the app |
| watchdog | A second process of the app. It puts the windows back if the app dies |
| trap | Blood's crash, for example after an index out of bounds. It ends the process at once, and no cleanup code runs |

## Packages

The repository is one Blood workspace. A package can use only what its `package.blood` lists.

| Package | Contents | Uses |
|---|---|---|
| `common/` | Command arguments and their parsers, help texts, geometry, the socket protocol | Blood's `regex` package |
| `wm/` | The window manager: tree, layout, focus, monitors, commands, config. Also `FakeMac`, the fake macOS | `common`, Blood's `toml` package. No files, sockets or macOS |
| `mac/` | The macOS layer, the host and the watchdog | `common`, `wm`, macOS |
| `server/` | Start and end of the server, the event loop, the socket | `common`, `wm`, files, sockets, threads |
| `app/` | The program in `Bloodspace.app`: `server` on the macOS layer | `common`, `wm`, `mac`, `server` |
| `server_fake/` | `server` on `FakeMac`, for tests. Never part of the app | `common`, `wm`, `server` |
| `cli/` | The client | `common`, sockets |
| `login_item/` | A small program inside the app that removes "Open at Login". `tools/uninstall.sh` runs it, because macOS lets only code from the app do that | macOS |
| `app_test/` | The real host and watchdog around a fake core, for tests. Never part of the app | `common`, `wm`, `mac` |

Only `app` and `app_test` depend on `mac`, and `app_test` moves no window. So no test of `wm`, `server` or
`server_fake` can move a real one. Keep it that way; `tools/done.sh` checks it.

`tools/` has the scripts that build, install and test.

## The interface to macOS

`wm/mac.blood` defines everything that the window manager wants from macOS, as two services:

- `Mac` has the questions and actions, such as `Mac.read` and `Mac.set_frame`.
- `MacEvents` is the queue of what happened, such as `MacEvent.KeyPressed` or `MacEvent.Quit`.

There are two implementations: `mac.Live` in `mac/live.blood` for the real macOS, and `FakeMac` in
`wm/fake_mac.blood` for tests. `ReadOnlyMac` in `wm/read_only.blood` wraps either of them for the option
`--read-only` and drops the calls that move, close, minimize or focus a window, or draw the frame around it.

macOS never calls into the core. Whatever happens becomes an event in the queue, and the core takes the
events out one at a time.

The server also needs a few things from the program around it, such as its arguments and the wait for
the permission. They are in the service `Host` in `server/host.blood`. For the real app, `AppHost` in
`app/main.blood` provides them.

## Threads and tasks

| Thread | Does |
|---|---|
| Main thread | Everything that macOS wants there: the menu, windows, alerts, screens, hotkeys, the mouse, notifications about apps. It posts events and decides nothing |
| Core | Owns the `World`. Runs the event loop, all sessions and all commands |
| Socket task | Serves all clients in one loop (`serve` in `server/sockets.blood`) |
| One thread per app | Asks and moves the windows of that app, so an app that hangs blocks only its own thread |
| Key tap | Only with `key-mapping.alt` other than `both`: takes the shortcuts with `alt` out of the keys that the user types (`mac/key_tap.blood`) |
| File watch | Waits for changes of the config file (`mac/watch.blood`) |
| Watchdog writer | Starts the watchdog and sends it notes, so a slow one never holds up the core (`mac/watchdog_link.blood`). Another thread waits for the watchdog's end |

The watchdog is a process of its own, with a main thread and one thread per app.

The threads of the app share little:

- **The event queue.** It is the `Hub` in `mac/hub.blood`. Any thread can add an event, and only the core takes them out.
- **`Link`** in `server/link.blood` connects the core and the socket task. Requests go one way, answers and
  events the other. The core never touches a socket, and the socket task never touches the `World`.
- **The work for the app threads.** The core hands out reads and waits for them. Changes to windows return at
  once.
- **The notes for the watchdog**, in the `Outbox` in `mac/outbox.blood`.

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

[The macOS layer](#the-macos-layer) shows what happens before and after that.

`World.light_session` in `wm/session.blood` surrounds every command, hotkey and mouse action:

1. Copy the screens and what is known about the apps from macOS.
2. Ask which window has the focus of macOS, and follow it.
3. Clean up the model with `World.refresh_model`. This also runs the focus callbacks.
4. Run the command, and clean up again.
5. Update the menu bar and the frame around the active window, move the windows, and give the focus to the right window.
6. Ask for a refresh, and keep a copy of the layout for a crash.

A focus that follows the mouse needs neither the layout nor the refresh.

A command from the client gets there on another way. The client reads its arguments with `parse_cmd` in
`common/parse_cmd.blood`, so it reports mistakes without a server. The socket task reads the request
(`Connection.next_work` in `server/connection.blood`), puts it into the `Link` and posts `MacEvent.Request`.
`run_request` in `server/session.blood` parses the arguments again, and `World.run_request` in
`wm/session.blood` runs the command. The answer goes back through the `Link`.

The core only decides which window has the frame (`World.wanted_border` in `wm/border.blood`). Where the window is, the main thread
asks the window server (`ui_place_border` in `mac/ui_border.blood`), because apps move their windows later than they are told
to and round the size. `Mac.set_border` with the same window means "look again", and starts a timer that ends half a second after
the last change.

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
2. Refuse to go on if AeroSpace or another Bloodspace runs (`claim` in `server/instance.blood`). If a watchdog is
   still putting windows back, wait for it, but at most 5 seconds.
3. Wait for the Accessibility permission. Then start the watchdog, and start to listen to macOS.
4. Read the config and open the socket.
5. Register all windows, restore the layout of the last run, and run `after-startup-command`
   (`World.start` in `wm/startup.blood`). Then the event loop begins.

## Quitting, and bringing the windows back

macOS has no workspaces, so Bloodspace moves the windows of invisible ones almost completely off the
screen. If it just ended, they would stay there. So somebody always has to bring them back:

| What happens | Who brings the windows back | Exit status |
|---|---|---|
| The menu, `bloodspace quit-server`, logout, SIGTERM, SIGINT or SIGHUP | The core, with `World.shut_down` in `wm/quit.blood`. It moves every window back onto the main monitor, waits until that is done, and saves the layout for the next start | 0 |
| The core doesn't quit within 10 seconds | The watchdog, after the host has ended the app | 0 |
| A trap on any thread | The watchdog. It also saves the layout from after the last session, and shows a report | 101 |
| A force quit or `kill -9` | The watchdog. It also saves the layout | That of the signal |
| The app and the watchdog both die | Nobody. The next start finds the windows and arranges them again | |

In the first case, all but `quit-server` become the event `MacEvent.Quit`. `quit-server` sets
`World.quit_requested`, and its client gets the answer before the windows move. After the core, the
socket task sends what is left, for at most a second, and ends too.

For a crash, every session after the start hands over a copy of the layout (`World.keep_world_for_crash` in
`wm/persisted.blood`). The next start asks whether to restore it.

### The host

`run_host` in `mac/host.blood` creates the application object of macOS, starts the core on a thread of its own and
then runs the main loop of macOS.

- **Every way to quit but `quit-server` arrives in `on_should_terminate`**, also logout. It posts the quit event
  (`Hub.quit`), which also ends every wait of the core, and tells macOS to wait. A second quit meanwhile is ignored
  (`on_terminate`), because macOS would end the app at once.
- **When the core returns**, `CoreStart.finish` tells the watchdog that all is well, and `on_core_returned` ends the app.
- **If the core hangs**, `on_limit` asks the watchdog to restore the windows and ends the process.

### The watchdog

`mac/watchdog.blood` is the same program as the app, started again with an internal argument. `main` in `app/main.blood`
looks for that argument first. The app starts it once the permission is there. With `--read-only` there is no
watchdog, because then no window moves.

- **What it knows.** The app sends it notes through a pipe (`Note` in `mac/outbox.blood`): windows that were found or are
  gone, the screens, and the layout to save after a crash. `mac/watchdog_format.blood` turns notes into bytes.
- **When it acts.** Only when the pipe ends, which means that the app has ended. If the last note was `Note.Clean`, it
  has nothing to do. After `Note.Restore` it only moves the windows. Without either, the app died.
- **How it restores.** Each window goes to the middle of its own monitor, at the size it had when it was found
  (`mac/ax_restore.blood`). The watchdog looks up a window as soon as it hears of it and keeps hold of it, because
  an app doesn't list its windows on other Spaces or in background tabs. All of this takes at most 3 seconds.
- **The report.** Blood prints the reason of a trap and a backtrace to stderr. If nobody would see that in a terminal,
  the app sends its stderr to a deleted temporary file, which the watchdog reads (`mac/crash.blood`). It writes the
  report and opens it in Console. If the app runs in a terminal, the message is there already and no report opens.
- **A new app waits for it.** The watchdog holds a lock on `<socket>.restoring` from its start until the windows are back. Then
  it replaces itself with a process that only shows the report and the app's stderr. That gives back the lock and ends the
  threads that could still move a window of an app that hung.
- **If the watchdog itself dies**, the app starts it again, up to three times, and sends everything once more. After that
  the app goes on without it and says so on stderr.
- **If the watchdog hangs while the app quits**, it would take the end of the app for a crash. So the app waits two seconds, kills it
  and lets another one hear that the windows are fine. If that one hangs too, the app kills it and only its stderr is lost.
- **It never uses AppKit**, macOS's library for apps with windows. macOS would list it as a second running Bloodspace.

**Untested:** the watchdog needs the Accessibility permission after the app is dead. It is the same signed program,
so macOS should let it keep the permission, but only a run on a real desktop can show that. It can also show whether
macOS ends the watchdog together with the app. `app_test/run.sh` tests everything else with real processes, but with
a stand-in that moves no window.

## Tests

From the narrowest to the widest:

| Layer | Where | What it covers |
|---|---|---|
| Unit tests | `*_tests.blood` next to the code | Single functions and commands, most of them on `FakeMac`. |
| Property tests | in the same files | Rules for random input, such as "any sequence of commands keeps the tree whole" in `wm/commands/shared_tests.blood` |
| Window types | `wm/testdata/ax_dumps_tests.blood` | What macOS said about 139 real windows. `tools/ax-dumps-convert.py` makes this file |
| Sessions | `wm/session_tests.blood`, `wm/refresh_tests.blood` | Start, quit, lock screen, monitors, interruption |
| Server under load | `server_fake/gates_tests.blood` | Real sockets and threads, apps that hang, clients that misbehave |
| macOS layer | `mac/*_tests.blood`, also with `--asan` and `--tsan` | The event queue, the app threads with a fake app, the menu and the windows without showing them. The options find memory errors and data races |
| End of the app | `app_test/run.sh` | The real host and watchdog around a fake core: quit, signals, a trap, a hang, `kill -9`, a watchdog that dies |
| Client | `cli/test/run.sh` | The built client against a scripted server |
| End to end | `tools/e2e.sh` | The real client and server on the fake macOS |
| Installation | `tools/test-install.sh` | Build, install, update and remove in a temporary folder, on a Mac without Bloodspace |

`blood test` runs the first six, without the two options. No test talks to a real app, because that needs the permission. [CHECKS.md](CHECKS.md) describes the scripts, and `tools/done.sh` runs
everything except the installation test.

To write a test for `wm`, start with `test_world` in `wm/test_world.blood`. The top of that file has an
example. `tools/e2e.sh` controls the fake macOS with the commands listed in `server_fake/control.blood`.

## Common changes

**Add a command.** Add a case to `CmdArgs` in `common/cmd.blood`, its parser to `common/parse_cmd.blood` and its
help text to `common/help.blood`. Then add a file in `wm/commands/` and a line in `wm/run_command.blood`. If
the command changes the tree, add it to `resets_closed_windows_cache` in `wm/refresh_model.blood`. Otherwise
the next unlock of the screen brings an old layout back. Shell completion comes from the client's help.

**Add a key to the config.** Add a field to `Config` in `wm/config.blood`, read it in
`wm/config_parser.blood`, and describe it in `wm/default_config.blood` and in the [user guide](USER_GUIDE.md#config-keys). A
test fails while the guide lacks it.

**Ask macOS for something new.** Add a function to `Mac` in `wm/mac.blood`, then to `wm/fake_mac.blood` and
`mac/live.blood`. The work itself goes into one of the services in `mac/parts.blood`. If it changes a window, block it in `ReadOnlyMac`.

## The macOS layer

`mac` calls macOS directly from Blood. An `extern service` declares the functions and methods that a file needs.

| Files | Contents |
|---|---|
| `mac/parts.blood` | The services `Ax`, `System`, `Ui` and `Restorer`, through which the parts use each other |
| `mac/live.blood` | `mac.Live`, built from those services |
| `mac/hub.blood` | The event queue and the list of hotkeys |
| `mac/jobs.blood`, `mac/jobs_loop.blood` | The app threads and their jobs |
| `mac/ax.blood`, `mac/ax_app.blood`, `mac/ax_api.blood`, `mac/ax_dump.blood` | All calls to other apps, through the Accessibility API (AX) |
| `mac/system.blood`, `mac/screens.blood`, `mac/workspace.blood` | The start of all this, the mouse, screens, running apps and notifications about them |
| `mac/hotkeys.blood`, `mac/key_tap.blood`, `mac/volume.blood`, `mac/spawn.blood`, `mac/watch.blood` | Hotkeys, those with only one of the Option keys, volume, starting programs, watching the config file |
| `mac/ui*.blood` | The menu bar item, its menu, Bloodspace's own windows, alerts, the permission, start at login |
| `mac/host.blood`, `mac/host_signals.blood` | [The host](#the-host) |
| `mac/watchdog*.blood`, `mac/outbox.blood`, `mac/ax_restore.blood`, `mac/crash.blood` | [The watchdog](#the-watchdog) |
| `mac/objc.blood`, `mac/foundation.blood`, `mac/threads.blood`, `mac/main_thread.blood` | Objects, classes and blocks of macOS, conversion of values, threads, work for the main thread |

This is what happens around the core when a key press moves a window:

```text
main thread   on_hotkey                  mac/hotkeys.blood   macOS reports the key
              Hub.key_pressed            mac/hub.blood       puts it into the queue
core          Hub.next                   mac/hub.blood       gives it to the event loop
              ...
              set_frame                  mac/live.blood      gets the frame
              set_frame                  mac/ax.blood        the same for the Accessibility API
              Jobs.write                 mac/jobs.blood      queues a job and returns
app thread    Jobs.turn_until_stopped    mac/jobs.blood      takes the job
              AxApp.set_frame            mac/ax_app.blood    switches the app's animations off meanwhile
              change_frame               mac/ax_api.blood    sets size, position and size again
```

- **Reads.** `Jobs.read` in `mac/jobs.blood` gives each app its questions and waits for the answers, a time limit, or
  an urgent event (`Hub.urgent_waits`).
- **Writes.** Moving, native fullscreen and minimizing share one slot per window. A new write replaces one that
  still waits. The focus has one slot for all apps.
- **Screens.** The main thread publishes a copy (`publish_screens` in `mac/screens.blood`), and the core reads the copy.
- **Work for the main thread** goes through `on_main` in `mac/main_thread.blood`, which also works while a menu or an
  alert is open.

Three rules hold for all of `mac`:

- macOS calls Blood only through functions with `@export`. Most of them just post to the `Hub`. The few that must answer
  at once, such as the one that fills the menu, copy what they need and answer from that.
- No lock is held across a call that can call back or run a loop of its own, such as an alert.
- The parts pass each other values, not bytes. The pipe to the watchdog is the only exception.

## The build

`tools/build-app.sh` works on a copy of the sources:

1. It writes the version and the commit into `common/version.blood`. The tag of a release gives the
   version, unless you name one or changed a file. Everything else is `0.0.0-SNAPSHOT`.
2. Blood builds the client, the app and the helper from `login_item`. The app keeps its function names, so that the
   report after a crash can show them.
3. It refuses to go on if test code, such as `FakeMac`, is in the app, or if a program is built for the wrong macOS.
4. It puts the app together with `app/Info.plist`, creates the shell completion, and signs everything.

The macOS libraries that the app needs are listed in `mac/package.blood`.
