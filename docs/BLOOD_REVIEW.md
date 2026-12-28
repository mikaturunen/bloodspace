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
   so the window manager can't open a file or a socket by itself. This is more than an interface in
   Swift gives you, because nobody can go around it unnoticed.
2. **The whole window manager is tested without macOS.** `wm/fake_mac.blood` replaces macOS in 475
   tests, with several monitors, apps that hang and reads that a command interrupts. The test "a refresh
   can be interrupted at every read" (`wm/refresh_tests.blood`) does what is hard to arrange with real
   apps. Fakes exist in every language; here no test framework or extra setup was needed.
3. **Property tests are part of the language's own tools.** Random commands, trees, monitor changes,
   config files and bytes are checked against rules, such as `wm/commands/shared_tests.blood` ("any
   sequence of commands keeps the tree whole"). They run with all other tests. We have no record of a
   bug that only they caught.
4. **Quick feedback.** `blood check` over everything takes 2.5 s from nothing, and 0.03 s when nothing
   changed. All 910 tests take 15 s without cached
   results (compiled code may have been reused). After a check, the client builds in 1.9 s; it is 1.2 MB.
5. **Branches that don't fit together fail at once.** Several agents worked in parallel, and twice two
   of them defined the same name. The check refused the merge with both places. Any compiled
   language would do this; it is quick enough here to run in a git hook.

## Where Blood cost us

1. **The macOS part is Objective-C.** Blood has no bindings for the Accessibility API, the menu bar,
   hotkeys or event monitors (`docs/PLAN.md`, "Facts established by a spike"). 3,765 lines in 18
   Objective-C files stand next to 12,847 lines of Blood, tests not counted. AeroSpace needs almost none, because
   Swift calls these directly. This is also the part with the most risk and the least protection.
2. **A trap skips cleanup.** After a bug such as an index out of bounds, no `defer` runs, so windows would
   stay hidden off screen. The app therefore needs an Objective-C host that keeps its own copy of the
   windows and restores them (`run_core` in `app/main.m`, `docs/QUESTIONS.md` Q10).
3. **An enum can't be changed in place.** `match n.kind { .Leaf { weight } => weight += 1 }` is refused with
   `cannot_mutate_immutable_borrow`. That is why `Node` in `wm/tree.blood` has flat fields, of which
   only some are meaningful for each kind. The compiler doesn't check that we use the right ones.
4. **No tree of references.** Nodes live in a list and are addressed by an id with a generation
   (`wm/tree.blood`). It catches the use of a removed node, but only at run time, with a trap. In Swift the
   nodes are plain objects that point at each other. Rust has the same cost.
5. **`needs` spreads.** To compare monitor names with accents, one small function had to call macOS. That
   would have added `needs { Mac }` to nearly everything that looks up the focus or a workspace, so we moved the work to where text
   comes in (`World.sync_screens`, `World.parse_file`).
6. **Gaps in a young compiler and library.**
   - A function called `with_timeout` can be defined, but calling it fails with "expected `)`, found `,`".
   - A static library can't be built from a package that lists `frameworks`, so they are named in the `.m`
     files (`mac/package.blood`). The error message says why.
   - The regex package matches code points and not visible characters, and Unicode composition comes from macOS
     (`docs/CONFORMANCE.md`). In Swift both are built in.
7. **It will change.** Blood's README says that it is "early pre-alpha and will change a lot, with no
   backward compatibility before 1.0". The compiler is pinned to 0.0.25 in `workspace.blood`. Expect
   work at each update, and few people who can help.

## Compared with AeroSpace

Not measured: memory, CPU use, and time from hotkey to moved window. They need both apps running.
