# Was Blood the right choice?

Evidence for and against, collected while Bloodspace was built with Blood 0.0.25. Every entry has
proof. A point that is just as true of other typed languages says so. Measured on an Apple M5 Max,
while other builds were running, so times are upper limits.

The first live run was on 2026-12-28, after this was written, so nothing here says how it feels in daily use.

## Conclusion

**For this project's purpose, yes.** The goal was to find out whether a real Mac app can be written in Blood alone, and the risk was accepted
on purpose. It can: window manager, menu, windows, hotkeys and Accessibility calls, without a line of Objective-C or C.

**For a tool that must simply work for years, not today.** The language is at version 0.0.25 and promises to break. Few people can help. The layer
to macOS had to be written from nothing, and there the compiler protects least: a wrong constant, a number instead of a boolean or a
missing framework passes its check.

**Where it fits best** is the part that decides: layout, focus, commands, config. The compiler guarantees that this part can't touch macOS, so
the whole window manager runs in tests against a fake one, with hung apps and interruptions that nobody could arrange by hand.
That is worth most in a program whose mistakes move every window on the screen.

**Where it fits worst** is the edge to macOS and living with a crash. Neither is hopeless, as the code shows, but both took more work than the logic
they serve.

What would change this: the first weeks of real use, and how much work the next compiler version costs.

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
   changed. The 1,077 tests of commit 3c0db7d take 15 s without cached
   results (compiled code may have been reused). After a check, the client builds in 1.9 s; it is 1.2 MB.
5. **Branches that don't fit together fail at once.** Several agents worked in parallel, and twice two
   of them defined the same name. The check refused the merge with both places. Any compiled
   language would do this; it is quick enough here to run in a git hook.

6. **The real and the fake server are the same code.** `server.run()` gets its surroundings as services.
   `app/main.blood` gives it macOS and `server_fake` a scripted one, and `--read-only` is one
   `provide { wm.ReadOnlyMac }` (`server/server.blood`). So `tools/e2e.sh` drives the real server and
   client in 71 checks without touching a window. Other languages do this with dependency injection; here a
   forgotten service is a compile error.
7. **Thread checks need no setup.** `blood test --tsan` ran the socket and thread tests of the server and found no data
   races (reported by the agent that wrote the server). C and Go have the same tool.

8. **A test can interrupt every wait.** The review proved with a ten-line test that a waiting command
   made the first event of a drag count as "not dragged", which moved the window back
   (`wm/mouse_tests.blood`, "a waiting command doesn't make a drag look like a change by an app").
9. **What must be released can't be forgotten.** Tests of the file watch were refused, because its thread would have
   kept running after a failed step: `linear value 'w' must be consumed before scope exit` (`mac/watch_tests.blood`;
   reported by its author). Without this it would have been a leak that nobody notices.
10. **AppKit without glue code.** macOS functions are declared with their types and called directly, also with structures passed by value
   (`mac/ui_kit.blood`). 44 pictures of the menu bar label, the displays and the message window are identical, pixel by pixel, to those of the
   Objective-C version (compared by the agent that ported them).
11. **A crash helper that is tested without a crash.** The watchdog's restoring runs in tests on fake windows, because one service (`Reach` in
   `mac/ax_restore.blood`) is replaced. The job layer and the threads below it are the real ones, also under the address and
   thread sanitizers.

12. **Hours of hanging in seconds.** With a test clock, 171 moments at which an app can hang, each with seconds of waiting, run in one ordinary test
   without sleeping (`mac/ax_hang_tests.blood`). It showed that the old order brought back only 1 of 40 windows in the worst case.
13. **All of it is one language now, built by one command.** The app, its watchdog, the client and the login helper have no Objective-C or C file
   (`tools/done.sh` checks that). `blood build app.main` takes 4.5 s and gives a program of 3.3 MB.
14. **Function names in the program make it checkable.** With `--symbols`, the build script searches the finished app for test code
   and refuses it (`tools/build-app.sh`; `tools/test-install.sh` plants a fake to prove it).

## Where Blood cost us

1. **No example to follow for macOS.** Blood's `objc` package can't be used from outside for this, because its class builder needs
   `std.Unsafe` ("which an external dependency may never hold"), and Blood's own `ui` package has its Mac part in Objective-C. So we wrote
   our own layer: 6,548 lines in `mac/` and 170 for the app and its login helper, tests not counted. The first version had 3,825 lines of
   Objective-C and 625 of Blood for this. The new one also has the watchdog and its restoring, about 1,200 lines. So the same work
   takes about a quarter more lines here.
2. **A trap skips cleanup.** After a bug such as an index out of bounds, no `defer` runs, so windows would
   stay hidden off screen. The app therefore needs a second process that puts them back (`mac/watchdog.blood`, `docs/QUESTIONS.md` Q10). Every
   window manager that hides windows has this problem with `kill -9`, but a language that unwinds could handle its own bugs without a helper.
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
     a list compiles (`mac/system.blood`, `os_version`; reported by its author, not reduced).
   - A block that frees its own state had to be laid out by hand after a private header of Apple, with flags that the compiler can't check
     (`ui_make_block` in `mac/ui_kit.blood`). Blood's `@objc_block` would do it, but it needs the `objc` package.
   - A step of a layer refuses a nested call and wants the type of every `let`, so small extra functions are needed
     (`ui_new_with_user_defaults` in `mac/ui.blood`).
   - `priv` doesn't give a file its own names. Two files of one package each had a private `constant`, and the merge failed with
     `duplicate_definition: native.constant`. Parallel work in one package needs prefixes.
   - Separators differ: a line break separates entries in `provide` and `needs`, but in a `bundle` it gives only "expected `}`, found `native`".
     (Reported by the agent that wrote the host.)
   - `blood build --symbols -o X` also writes a folder `X.dSYM` next to the program, which must not get into the app.
   - Types say nothing about what macOS means. We sent `1` where apps expect a true boolean. It compiled, all tests passed, and only a review
     that compared the two versions line by line found it.
   - A macOS interface can't be faked directly: "`mac.HotkeyCalls` is an `extern service`, provided by the host at run time". Our macOS layer
     therefore needs four services that only pass calls on, and no test covers those lines (`AxWire` in `mac/ax_api.blood`).
   - A private layer of a service can only be used in its own file (`privacy_violation: mac.AxWire.Live is a file-private companion`), so
     layers that tests need had to become public.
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
  (d235d14), because the interface, the real layer, the fake and, at that time, the Objective-C each needed it.
- **Clear refusals keep parallel agents honest.** The compiler named both places when two branches clashed.

A port of a finished app says little about changing one later, and every agent here had to read a language guide first.

## Not measured

Memory, CPU use, and the time from a hotkey to a moved window. They need the app running.
