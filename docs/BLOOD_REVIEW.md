# Was Blood the right choice?

Evidence for and against, collected while Bloodspace was built with Blood 0.0.25. Every entry has
proof. A point that is just as true of other typed languages says so. Measured on an Apple M5 Max,
while other builds were running, so times are upper limits.

Status: **collecting**. The conclusion follows once the app is built. The app hasn't run live yet, so
nothing here says how it feels in daily use.

## Where Blood helped

1. **The compiler keeps macOS out of the logic.** A function that reaches macOS, even through
   others, must say so with `needs { Mac }`. A small example that leaves it out is refused with "this
   call needs `p.Mac`, which the enclosing definition does not hold". `wm/package.blood` has `caps: []`,
   so the window manager can't open a file or a socket by itself. Nobody can go around this unnoticed.
2. **The whole window manager is tested without macOS.** `wm/fake_mac.blood` replaces macOS in 475
   tests, with several monitors, apps that hang and reads that a command interrupts. The test "a refresh
   can be interrupted at every read" (`wm/refresh_tests.blood`) does what is hard to arrange with real
   apps. Fakes exist in every language; here no test framework or extra setup was needed.
3. **Property tests are part of the language's own tools.** Random commands, trees, monitor changes,
   config files and bytes are checked against rules, such as `wm/commands/shared_tests.blood` ("any
   sequence of commands keeps the tree whole"). They run with all other tests. We have no record of a
   bug that only they caught.
4. **Quick feedback.** `blood check` over everything takes 2.5 s from nothing, and 0.03 s when nothing
   changed. All 910 tests (at commit 3d36bec) take 15 s without cached
   results (compiled code may have been reused). After a check, the client builds in 1.9 s; it is 1.2 MB.
5. **Branches that don't fit together fail at once.** Several agents worked in parallel, and twice two
   of them defined the same name. The check refused the merge with both places. Any compiled
   language would do this; it is quick enough here to run in a git hook.

6. **The real and the fake server are the same code.** `server.run()` gets its surroundings as services.
   `app/core.blood` gives it macOS and `server_fake` a scripted one, and `--read-only` is one
   `provide { wm.ReadOnlyMac }` (`server/server.blood`). So `tools/e2e.sh` drives the real server and
   client in 71 checks without touching a window. Other languages do this with dependency injection; here a
   forgotten service is a compile error.
7. **Thread checks need no setup.** `blood test --tsan` ran the socket and thread tests of the server and found no data
   races (reported by the agent that wrote the server). C and Go have the same tool.

8. **A test can interrupt every wait.** The review proved with a ten-line test that a waiting command
   made the first event of a drag count as "not dragged", which moved the window back
   (`wm/mouse_tests.blood`, "a waiting command doesn't make a drag look like a change by an app").
9. **What must be released can't be forgotten.** Tests of the file watch were refused, because its thread would have
   kept running after a failed step: `linear value 'w' must be consumed before scope exit` (`native/watch_tests.blood`;
   reported by its author). Without this it would have been a leak that nobody notices.
10. **AppKit without glue code.** macOS functions are declared with their types and called directly, also with structures passed by value
   (`native/ui_kit.blood`). 44 pictures of the menu bar label, the displays and the message window are identical, pixel by pixel, to those of the
   Objective-C version (compared by the agent that ported them).
11. **A crash helper that is tested without a crash.** The watchdog's restoring runs in tests on fake windows, because one service (`Reach` in
   `native/ax_restore.blood`) is replaced. The job layer and the threads below it are the real ones, also under the address and
   thread sanitizers.

## Where Blood cost us

1. **The macOS part is Objective-C.** Blood has no bindings for the Accessibility API, the menu bar,
   hotkeys or event monitors (`docs/PLAN.md`, "Facts established by a spike"). 3,765 lines in 18
   Objective-C files stand next to 12,847 lines of Blood, tests not counted. This is also the part with the most risk and the least protection: the
   worst bug of the final review was there. A slow app stayed unmanaged, because its late answer was
   dropped (`mac/shim_ax_jobs.m`). Both sides also need code to pack and unpack bytes.
   Blood can call these interfaces itself, though. Spikes with a menu bar item, a class defined in Blood and 60 threads with run
   loops worked, so version one replaces the Objective-C (`docs/PLAN.md`, "Phase 6"). Two things are in the way:
   Blood's `objc` package can't be used from outside for this, because its class builder needs `std.Unsafe`
   ("which an external dependency may never hold"), and Blood's own `ui` package has its Mac part in Objective-C, so there is no example to follow.
2. **A trap skips cleanup.** After a bug such as an index out of bounds, no `defer` runs, so windows would
   stay hidden off screen. The app therefore needs an Objective-C host that keeps its own copy of the
   windows and restores them (`run_core` in `app/main.m`, `docs/QUESTIONS.md` Q10).
3. **An enum can't be changed in place.** `match n.kind { .Leaf { weight } => weight += 1 }` is refused with
   `cannot_mutate_immutable_borrow`. That is why `Node` in `wm/tree.blood` has flat fields, of which
   only some are meaningful for each kind. The compiler doesn't check that we use the right ones.
4. **No tree of references.** Nodes live in a list and are addressed by an id with a generation
   (`wm/tree.blood`). It catches the use of a removed node, but only at run time, with a trap. Rust has the same cost.
5. **`needs` spreads.** To compare monitor names with accents, one small function had to call macOS. That
   would have added `needs { Mac }` to nearly everything that looks up the focus or a workspace, so we moved the work to where text
   comes in (`World.sync_screens`, `World.parse_file`).
6. **Gaps in a young compiler and library.**
   - A function called `with_timeout` can be defined, but calling it fails with "expected `)`, found `,`".
   - A static library can't be built from a package that lists `frameworks`, so they are named in the `.m`
     files (`mac/package.blood`). The error message says why.
   - `std.text.is_whitespace` doesn't count the zero width space U+200B, and nothing hints at
     this. The review found names that we accepted and AeroSpace refuses (`common/text.blood`, `has_whitespace`).
   - The regex package matches code points and not visible characters, and Unicode composition comes from macOS
     (`docs/CONFORMANCE.md`).
7. **Rough edges in daily work**, all met while writing the server:
   - A forked task may not start until another one waits behind it, so `server/server.blood` forks an empty task
     only to start the first one. This cost time, because nothing reports it.
   - Releasing a channel directly in a layer's `defer` gives only `unsupported construct: layer_step`. A
     one-line function around it works (`release_answers` in `server_fake/fake_host.blood`).
   - Two builds of the same checkout at once fail with `source was superseded by a newer owner`. With
     several agents this matters: each needs its own worktree, and `tools/e2e.sh` takes turns with `lockf`.
   - A test that ends with `fail Failed { what: ... }` reports only `returned error server_fake.Failed (tag 3)` and not the
     text (`server_fake/docs_tests.blood`; reported by its author).
   - Mistakes in declarations of macOS functions show late. `blood check` was content while a framework was missing, and
     only linking failed (`Undefined symbols ... "_SessionGetInfo"`). Nothing compares them with Apple's headers.
   - `with_pool() { ... }` in a layer is refused when it returns text, with a message about storing closures, while the same call returning
     a list compiles (`native/system.blood`, `os_version`; reported by its author, not reduced).
   - A block that frees its own state had to be laid out by hand after a private header of Apple, with flags that the compiler can't check
     (`ui_make_block` in `native/ui_kit.blood`). Blood's `@objc_block` would do it, but it needs the `objc` package.
   - A step of a layer refuses a nested call and wants the type of every `let`, so small extra functions are needed
     (`ui_new_with_user_defaults` in `native/ui.blood`).
   - `priv` doesn't give a file its own names. Two files of one package each had a private `constant`, and the merge failed with
     `duplicate_definition: native.constant`. Parallel work in one package needs prefixes.
   - There is no formatter: `blood fmt` says "formatting is not implemented yet".
8. **It will change.** Blood's README says that it is "early pre-alpha and will change a lot, with no
   backward compatibility before 1.0". The compiler is pinned to 0.0.25 in `workspace.blood`. Expect
   work at each update, and few people who can help.

## Faster and smaller changes with agents?

Blood's README and the documents we searched don't promise this in these words. The README promises quick
incremental checks and easy testing, which would help agents. What this project shows:

- **Checks are fast enough to run after every edit.** After a one-line change to `wm/tree.blood`, which
  nearly everything uses, `blood check` took 0.35 s. After changes to a central type it took 1.0 s.
  Blood's README claims about 0.2 s in its own, much larger code.
- **Tests are less incremental than hoped.** One changed line in `wm/monitors.blood` ran all 789 tests of `wm` again,
  because nearly every test reaches it.
- **A change can still touch many files.** Making one macOS call return a yes or no changed 7 code files
  (d235d14), because the interface, the real layer, the fake and Objective-C each needed it.
- **Clear refusals keep parallel agents honest.** The compiler named both places when two branches clashed.

A port of a finished app says little about changing one later, and every agent here had to read a language guide first.

## Not measured

Memory, CPU use, and the time from a hotkey to a moved window. They need the app running.
