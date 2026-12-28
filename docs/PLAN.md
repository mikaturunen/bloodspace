# Implementation plan

Status: **in progress**. A context-free reviewer critiqued draft 1, all 15 findings were accepted (see
"Critique log"), and a prototype settled the trap-recovery question (design item 8). Phases 0 to 4 are
merged. Phase 5 (documents) and phase 6 (macOS layer in Blood) are running. `git log` shows the rest.

## Goal

A functionally complete port of [AeroSpace](https://github.com/nikitabobko/AeroSpace)
(reference commit `fa7f7c087344477ddf13810760977c7b93fccb6b`, about 23k lines of Swift with tests) to
[Blood](https://github.com/anomalyco/blood) 0.0.25. macOS on Apple Silicon only.
"Complete" means: all 46 commands, every flag, every config key, the shell mini-language, the
socket protocol, callbacks, tray menu, mouse interaction, lock-screen defence, native tabs,
persisted world, and the same error text and exit codes unless `docs/BEHAVIOR.md` lists a
deliberate difference.

## Facts established by a spike

- A Blood `main` can call an Objective-C function that runs `NSApplication` on the main thread
  while a `fork`ed Blood task blocks on a queue in the shim. It exits cleanly.
- An Objective-C host survives a Blood trap. With the core as a static library, an out-of-bounds trap
  in the core and one in a forked task both returned to the host, which ran its restore step and
  exited with code 0. (The prototype only logged the restore; it moved no windows.)
- Blood then never needs to be called back from C: every OS callback becomes a queued event.
- `toml` and `regex` exist as first-party Blood packages. Blood has no `AXUIElement`, `NSStatusItem`,
  hotkey or event-monitor bindings, so some Objective-C is unavoidable. Blood's own `ui.desktop`
  package uses the same pattern (a narrow `.m` shim behind an `extern service`).

## Packages (one Blood workspace)

| Package | Contents | Host access |
|---|---|---|
| `common` | geometry, enums, string helpers, command-line argument model and parsers, help text, client/server protocol | none |
| `wm` | tree, layout, focus, monitors, normalisation, sessions, commands, shell, config, format, window heuristics; the `wm.Mac` service interface | only through services |
| `mac` | `mac.Live`, the layer implementing `wm.Mac`, plus the Objective-C shim | FFI |
| `server` | event loop, Unix socket server, subscriptions, tray menu content, startup and shutdown. It doesn't depend on `mac` | Unix sockets, files |
| `app` | the Objective-C host `main.m` and the exported core function that runs `server` on `mac.Live`. The only package that can reach the real macOS layer | FFI |
| `server_fake` | `server` on `wm.FakeMac`, for end-to-end tests, never bundled | Unix sockets, files |
| `cli` | the `bloodspace` client | Unix sockets, stdio |

## Core design

1. **One owner.** All window-manager state lives in one `World` value owned by the core task and
   passed by `mut`.
2. **Tree as an arena.** `Slot { gen, live, node: Node }` in a `Vec`, addressed by a
   generation-checked `NodeId`. Mutable fields sit directly on `Node`, because Blood can't mutate
   through a `match`. The kind enum holds rarely changed data. Clone child-id lists before recursing.
3. **`wm.Mac` service.** Every macOS query or action goes through it, including process spawning.
   `mac.Live` is the real layer. `wm.FakeMac` (non-test code, `Shared<Mutex<..>>` state) is the fake,
   with several monitors, hung apps and empty AX reads available to tests.
4. **Events in, calls out.** The shim queues events and never calls Blood. The core takes them in
   this order: quit, commands and hotkeys, mouse, refresh. AX moved/resized events coalesce to the
   latest per (kind, window), and `mouseMoved` to the latest only. Handlers read the live button state
   and mouse position, not the values from the event.
5. **AX reads are submit/collect.** The core submits a batch to all apps, then waits for all results,
   a priority event, or a deadline. Batches carry a generation number so late results are dropped.
   Results distinguish present, absent and timeout, and a timed-out app keeps its windows.
   Each read is marked cancellable or not, as upstream does.
6. **Light and heavy sessions.** Commands run a light session at once. A heavy refresh is a coalesced
   pending flag. It may abort only while waiting for a batch, never between an unbind and its bind.
   Focus-follows-mouse keeps its reduced session: no layout and no follow-up refresh.
7. **AX writes.** One thread with a `CFRunLoop` per app. Frame, native-fullscreen and minimise
   requests share one slot per window: a new one replaces the old, without merging. Close cancels the
   slot. Native focus has one slot across all apps. Setting a frame is size, position, size, with
   `AXEnhancedUserInterface` off around it. No new window is registered while the mouse button is down.
8. **Termination.** Menu quit, `quit-server`, SIGTERM and SIGINT become one `Quit` event. The core
   replies to the client, restores every window, saves the world, then calls `terminate`. A
   `willTerminate` that starts elsewhere (logout) waits for the core with a time limit. A Blood trap
   runs no `defer` or exit handler, so the app is an Objective-C `main` that hosts the Blood core as a
   static library. The core is one long `@export` call on its own thread. A trap in the core or in a
   task it forked makes that call return with `blood_last_trap_code()` set. The host then restores the
   windows from its own copy of window ids and floating sizes, logs the trap and exits. Some traps
   still end the process, such as one inside a callback passed to C, so there are none of those.
   A static library can't declare `frameworks`, so the host's link step names them.
9. **Monitors are a snapshot.** The main thread publishes it at start and on screen changes; the core
   copies it at session start. The core never waits synchronously on the main thread.
10. **Lock screen.** Four parts, all required: the closed-windows cache and its reset rule, no window
    pruning while `loginwindow` is frontmost, ignoring its notifications, never registering it.
11. **Sockets.** Backlog of at least 128. Subscribers don't occupy request workers. Each has a bounded
    outbound queue, is dropped on overflow, and notices client EOF while idle. The core never writes
    to a socket.
12. **Child processes** start detached with a custom environment and are reaped, so no zombies remain.
13. **Decisions in Blood, mechanics in the shim.** Window heuristics run on an `AxSnapshot` with nested
    button attributes and the app's focused window, tested against the 139 upstream `axDumps`. These
    are JSON5, which `std.json` rejects, so they need a small reader or a conversion step.

## Naming

Binary `bloodspace`, app `Bloodspace.app`, bundle id `bloodspace`, socket
`/tmp/bloodspace-$USER.sock`. Config is searched as `~/.bloodspace.toml`, then
`$XDG_CONFIG_HOME/bloodspace/bloodspace.toml`, then the two AeroSpace paths so existing users keep
their config. Child processes get `BLOODSPACE_*` variables and the `AEROSPACE_*` names as aliases.

## Porting rules

- Keep upstream's order of effects, edge cases, error text and exit codes. A difference needs a reason
  and a row in `docs/CONFORMANCE.md`.
- In text for users and in help, `AeroSpace` and `aerospace` become `Bloodspace` and `bloodspace`.
  Config keys and values from AeroSpace keep working. Where a key contains the old name, such as
  `if.during-aerospace-startup`, the new spelling works too.
- Name functions after upstream, in snake_case, so both sources can be read side by side.
- Upstream's async code becomes run-to-completion code. A cancellable read is `Mac.read` with
  `.Cancellable`, which gives `.None` when it was cancelled.
- Port upstream tests under recognisable names, and add our own.
- Code copied or closely ported from any project other than AeroSpace is reported to the orchestrator,
  because its notice has to be handled in `LICENSE`.

## Work split

| Phase | Work | Runs in parallel |
|---|---|---|
| 0 | Shared contracts: `World`, arena, `wm.Mac`, `AxSnapshot`, `Event` and session API, full `Cmd` args enum, `CmdEnv`, `CmdIo`, `Shell<T>` and runner signature, `Config` with defaults, `FakeMac`. A `run_command` dispatcher with one stub file per command. | no, one author |
| 1a | `common`: argument parsers, help text, protocol | yes |
| 1b | `wm` shell, config parser, key maps | yes |
| 1c | `wm` tree, monitors (`rearrangeMonitors`), focus, layout, frozen and persisted world | yes |
| 1d | `mac` AX shim and live layer | yes |
| 1e | `mac` native UI (see the checklist) | yes |
| 1f | `wm` window type heuristics, tested against the upstream dumps | yes |
| 2 | `wm` sessions: refresh, normalisation, closed-windows cache, window detection, focus callbacks | no, needs 1b and 1c |
| 3a | tree-changing commands | yes |
| 3b | query commands, format, JSON output, remaining commands | yes |
| 3c | `server`, `server_fake` and `cli` | yes |
| 3d | app bundle, install script, shell completion, user docs | yes |
| 4a | integration: merge, full checks, end-to-end test (orchestrator) | no |
| 4b | independent conformance review against the Swift source, writes `docs/CONFORMANCE.md` | no |
| 4c | fixes for every `open` row in it | yes |
| 5a | user documents (below), written once the app is built | yes |
| 5b | developer documents and `README.md` (below) | yes, with 5a |
| 6 | the macOS layer and the host in Blood instead of Objective-C, see "Phase 6" | in parts |

### User documentation

Written after the build works, so every command, path and default is checked against the real app.

| Document | Contents |
|---|---|
| `docs/INSTALL.md` | Requirements, build, install, Accessibility permission, start at login, updating, troubleshooting |
| `docs/USER_GUIDE.md` | Concepts, every command, every config key, callbacks, scripting with the CLI |
| `docs/EFFECTIVE_USE.md` | A first-day setup, daily workflows, layouts for common tasks, several monitors, moving from AeroSpace |
| `docs/UNINSTALL.md` | Quit, restore windows, remove the app, CLI, config, socket, saved state, login item and permission |

The install and removal steps are tested by running them: after removal, a check looks for leftovers.
Tests compare the documented commands and config keys with the ones the parsers accept.

### Developer documentation

| Document | Contents | Owner |
|---|---|---|
| `docs/CONFORMANCE.md` | One row per upstream file and behaviour: our file, and `same`, `deliberate difference` with the reason, or `open` | 4b reviewer; 4c updates the rows it fixes |
| `docs/ARCHITECTURE.md` | Where to start: packages, threads, how an event becomes a window move | 5b |
| `docs/DESIGN.md` | Design decisions and their reasons, taken from this plan | 5b |
| `docs/BEHAVIOR.md` | Observable behaviour and every deliberate difference from AeroSpace | 5b, from `docs/CONFORMANCE.md` |
| `docs/BLOOD_REVIEW.md` | Where Blood helped this project and where it cost us, each with proof | orchestrator, from the workers' reports |
| `docs/BUILD_NOTES.md` | Notes and a log of the build, for a write-up | orchestrator and main session |
| `README.md` | What Bloodspace is, its status, AeroSpace and the MIT license, links to the documents | 5b |

### Checklist of features that are easy to miss

| Feature | Owner |
|---|---|
| Tray menu, config-error window, volume HUD and audio control, secure-input panel | 1e |
| "Restore after crash?" alert, "Restart" item when Accessibility is lost | 1e |
| Accessibility wait loop with `tccutil reset`, start at login | 1e |
| Config reload with 200 ms debounce, `--read-only`, `--config-path` | 3c |
| Startup order, and the `isStartup` flag that suppresses focus callbacks | 2, 3c |
| `debug-windows` recording | 3b |
| Refuse to run next to AeroSpace, since both would move the same windows | 3c |
| Re-granting Accessibility after a rebuild (the bundle is ad-hoc signed) | 3d |

### Phase 6: no Objective-C

Part of version one, because the user asked for it (`docs/QUESTIONS.md` Q17, Q20). Status: **draft,
being critiqued**. The goal: no `.m`, `.mm`, `.c` or `.h` file in the repo, no `clang` call of our own, and
the same tests pass. `wm.Mac` and everything above it stay as they are. Until a part is replaced and
passes its tests, its Objective-C stays as reference and fallback.

**What spikes showed** (pure Blood, on this Mac):

- AppKit calls, a class defined in Blood as menu target and app delegate, and a hand-made block that AppKit calls.
- Our own loop on the main thread with `nextEventMatchingMask`, woken from another thread.
- 60 threads made with `pthread_create`, each running an `@export` Blood function with its own `CFRunLoop` and a
  callback with its own state. One that hangs delays nobody.
- An index out of bounds on any thread ends the process with status 101 and prints the reason to stderr.
- Not shown: anything that needs the Accessibility permission.

**Rules for the new layer**

- One package, `mac`, with `ffi` and `frameworks`. No dependency on Blood's `objc` package: its class builder needs
  `std.Unsafe`, which Blood refuses to packages from outside, so `blood check` fails with it.
- `mac/objc.blood` has the handles `Obj`, `Class` and `Sel` (copyable, `priv raw: u64`), strings, autorelease
  pools, blocks and class creation. `mac/cf.blood` has the same for CoreFoundation. Who gets an object from `new`,
  `alloc`, `copy` or a `Create`/`Copy` function releases it; anything kept longer than a pool is retained.
- C calls Blood only through `@export` functions. They get their state from a `std.hot` box whose handle macOS
  passes along (refcon, `info`, an ivar, a field of the block). A callback only puts something into a
  queue. A callback that finds its box busy must not lose the event.
- No packing of bytes: the layers share Blood values. `codec.blood` goes.

**Threads**

| Thread | Does |
|---|---|
| Main | AppKit: menu bar item, windows, alerts, screens, workspace notifications, hotkeys, mouse monitor |
| Core | `server.run()`, on its own thread with an 8 MB stack |
| One per app | Accessibility calls and notifications of that app, with a run loop |
| Blood's pool | The socket task, as today |

The core waits in one place only: on the event queue, a mutex around the state plus a wake-up channel. It
checks its condition again after every wake-up. The queue keeps today's order and coalescing.

**Bringing windows back after a crash: a watchdog**

- macOS starts the app as today, so the Dock, logout, "Quit", the login item and the permission see one normal
  app. Once the permission is there, and unless `--read-only`, the app starts its own program again as
  the watchdog, in a session of its own, with a pipe to its stdin.
- The app tells it over the pipe: each window when it is found (pid, id, size), each one that is gone, the file to write
  after a crash (`write_file_on_crash`), and `clean` at the end of a normal quit.
- If the pipe ends without `clean`, the app died: a trap, a force quit or `kill -9`. The watchdog then centres every window
  on its monitor at the size it had, asks each app on a thread of its own, waits at most 3 s, writes the crash file, and exits. The app's stderr
  goes through the watchdog, which passes it on. If the last lines are a trap report, it also shows the report as today.
- It finds a window again by asking the app for its windows and comparing ids. It needs the Accessibility
  permission too. macOS should count it as part of the app, because the app started it and it is the same signed program. Only the live run can show that.
- It ignores SIGTERM, SIGINT and SIGHUP, because the end of the pipe tells it everything.
- If the watchdog dies, the app starts it again and sends everything once more, at most three times. Without it the app
  goes on and logs that a crash would leave windows off screen.

**Ways to quit**

| Way | What happens |
|---|---|
| Menu, `quit-server`, SIGTERM, SIGINT | One quit event. The core restores all windows and saves the layout, the app sends `clean` and exits |
| Logout | The same. AppKit waits for the reply (`NSTerminateLater`) |
| The core doesn't quit within 10 s | The main thread ends the process without `clean`, so the watchdog restores |
| Crash, force quit, `kill -9` | The watchdog restores |
| App and watchdog both die | Windows stay off screen until the next start, which puts them back into the layout |

**Parts**

| Part | Replaces | Files |
|---|---|---|
| 6a foundation (orchestrator) | `shim_ax_queue.m`, `shim_ax_codec.m`, `shim.h` | `objc`, `cf`, `queue`, thread start |
| 6b Accessibility | `shim_ax_jobs.m`, `shim_ax_app.m` | `jobs`, `ax`, `ax_app` |
| 6c system | `shim_ax_{sys,hotkeys,spawn,volume,watch}.m` | `screens`, `apps`, `mouse`, `hotkeys`, `spawn`, `volume`, `watch` |
| 6d windows and menu | `shim_ui*.m` | `ui_*` |
| 6e host | `app/main.m`, `tools/login-item.m`, the build script | `app/main`, `watchdog`, `quit` |

The new code grows in a package `native`, so that `mac` keeps working. At the end `native` becomes `mac`. Each part
brings the tests of the part it replaces, in Blood, also run with `--asan` and `--tsan`. `tools/done.sh` gets a check that no C or
Objective-C file is left.

### The build loop

An orchestrator agent runs the phases until `tools/done.sh` prints `DONE`. It hands out tasks, answers
agents' questions, records them in `docs/QUESTIONS.md`, restarts stuck work, and merges only after it
ran the checks itself. Work is committed locally on the `port` branch and never pushed.

After that, the main session publishes a visual page that explains what was built, how it was built,
how the app works, what it does and its controls.

Each parallel task works in its own git worktree and owns a fixed set of files.

## Verification

- `blood check`, `blood lint`, `blood test` over the workspace.
- Every package has its own Blood tests, written with the code. Property tests cover the tree, layout
  and parsers with generated input.
- Upstream unit tests ported by name, so coverage can be compared file by file.
- End-to-end: `server_fake`, a separate entry package that is never bundled, runs the server on
  `FakeMac` with a control channel (add window, hang app, unplug monitor, press hotkey). The real CLI
  drives it over a socket path unique to each test.
- Upstream barely tests concurrency, so these are extra gates: a hotkey is served within a set limit
  while an app hangs; a refresh interrupted at every abort point keeps the tree invariants; a flood of
  drag events; restore on quit, SIGTERM and trap; a stalled subscriber; the lock-screen scenario;
  monitor unplug, replug and main-display change.
- The shim is tested against a small AppKit app of our own, and a written checklist covers the live run.
- A live run needs the Accessibility permission and rearranges real windows, so the user does it.

## Risks

- Blood is pre-alpha; the compiler version is pinned in `workspace.blood`.
- Behaviour that upstream gets from interleaved Swift tasks may differ under run-to-completion.
- Private API `_AXUIElementGetWindow` (also used upstream) can change with macOS.

## Critique log

Draft 1 was reviewed against both sources, with experiments on Blood 0.0.25. Accepted, none rejected:

1. Quit and crash handling was missing (design 8).
2. A blocking AX call would freeze hotkeys (5, 6).
3. Mouse events would build a backlog (4, 6).
4. The work split had a dependency cycle (phases 0 and 2).
5. Idle subscribers could exhaust socket workers (11).
6. Monitor reads could deadlock with the main thread (9).
7. AX write rules were incomplete (7).
8. Lock-screen defence was under-specified (10).
9. Blood can't mutate through `match` (2).
10. Child processes would become zombies (12).
11. Native UI and startup features had no owner (checklist).
12. Heuristics need timeouts and nested data; the dumps are JSON5 (13).
13. The end-to-end test had no design (verification).
14. Concurrency had no tests (verification).
15. Signing and permission steps were missing (checklist).
