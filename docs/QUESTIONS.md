# Questions and answers

Every question an agent raised during the first build, with its answer. Look here before asking. Add an entry
when a new question is settled that others could ask too.

An answer comes from the first of these that settles it: the user's words, `CLAUDE.md`,
`docs/PLAN.md`, the AeroSpace source at the reference commit, an experiment. An entry marked
**User** needs a decision only the user can make. Work around it and go on with something else.

Format:

```
## Q<number>: <question>
- Asked by: <task>, <date>
- Answer: <answer>
- Based on: <source, file:line or experiment>
- Changed: <contract, file or check that changed, or "nothing">
```

## Q1: How do operating system events reach the core?
- Asked by: orchestrator, 2026-12-28
- Answer: Through the service `wm.MacEvents`, a priority queue in the shim. The socket server keeps its own queue of requests and posts `Request` to wake the core. `Quit`, `Request`, `KeyPressed` and `Menu` cancel a cancellable read.
- Based on: PLAN.md design items 4 to 6, upstream `GlobalObserver.swift`, `refresh.swift`, `MenuBar.swift`
- Changed: `wm/mac.blood` (`MacEvent`, `MacEvents`, tray data, more `Mac` operations), `wm/fake_mac.blood`, `mac/shim.h`

## Q2: Which license files does the repo have?
- Asked by: orchestrator, 2026-12-28
- Answer: Only `LICENSE` at the root, with the copyright lines of Mika Turunen and Nikita Bobko. The app bundle includes it. Code copied from another project must be reported so that its notice can be handled.
- Based on: the user's words
- Changed: `tools/done.sh` checks both copyright lines and that `legal/` stays away

## Q3: What must the live layer put into `AxSnapshot` when a value is missing?
- Asked by: 1f, 2026-12-28
- Answer: Keep `Absent` separate from `Present(false)` for `is_focused` and `is_main`; a missing value counts against a popup. `is_focused_window_of_app` is `Timeout` if the app's focused window or the window's own id times out, and `Present(false)` if the app has no focused window. An unknown window level is `Absent`, which rules treat as "not normal".
- Based on: `AxUiElementWindowType.swift`, all 139 upstream dumps
- Changed: nothing

## Q4: Should a composed accent in a regex match a decomposed one in a title or app name?
- Asked by: 1a, 2026-12-28
- Answer: Yes, because Swift's regexes do. `common` has no Unicode normalisation, so the macOS layer gets an operation that composes text, and the matchers use it on the text and the pattern. To do after 1d is merged; until then it is an `open` row in `docs/CONFORMANCE.md`.
- Based on: `CaseInsensitiveRegex.swift`, 1a's comparison with `swift`
- Changed: nothing yet

## Q5: Who parses `exec-and-forget`?
- Asked by: 1a, 2026-12-28
- Answer: The string parser in `wm`, before the shell lexer, and only where the config allows it. `common.parse_cmd` rejects it, so the CLI can't run it.
- Based on: `parseCommand.swift`
- Changed: nothing

## Q6: May `server_fake` allow FFI, so that tests in `mac` can use the shim?
- Asked by: 1d, 2026-12-28
- Answer: No. Only the new package `app` depends on `mac`. The fake server must not be able to reach the real macOS layer.
- Based on: the safety rule in `CLAUDE.md`
- Changed: package `app` added, `server` no longer depends on `mac`, `tools/done.sh` checks it

## Q7: How often may a command read its stdin?
- Asked by: 1b, 2026-12-28
- Answer: Once. Use `std.mem.take(mut io.stdin)`, so that a second read gives nothing.
- Based on: `CmdIo.swift`, `CmdStdin.readAll`
- Changed: nothing

## Q8: Is one normalisation pass enough to settle a tree?
- Asked by: 1c, 2026-12-28
- Answer: No. A chain of containers with one child each needs several passes in AeroSpace too. We port that as it is. The property test checks that repeated passes settle and keep every window.
- Based on: `normalizeContainers.swift`, 1c's property test
- Changed: nothing

## Q9: What does a command do about stale state after it ran?
- Asked by: 1b, 2026-12-28
- Answer: Nothing. `run_shell` resets the closed-windows cache for the commands that need it and refreshes the model after every single command. Tests of a command go through `run_shell`, as upstream's do.
- Based on: `Shell.swift`, `refresh.swift`, `shouldResetClosedWindowsCache` of every command
- Changed: `wm/refresh_model.blood`, `wm/shell_run.blood`

## Q10: How does the layout survive a crash, if the core can't run after a trap?
- Asked by: 1e, 2026-12-28
- Answer: After each session the core gives the host a snapshot marked as a crash (`World.keep_world_for_crash`). The host writes it only after a trap, once the windows are back on screen. The next start then asks whether to restore it, as AeroSpace does.
- Based on: `dieT` in `commonUtil.swift`, `beforeTermination` in `appBundleUtil.swift`
- Changed: `write_file_on_crash` in `wm/mac.blood`; since phase 6 the watchdog writes it, `mac/watchdog.blood`

## Q11: Who writes the callbacks such as `on-window-detected`?
- Asked by: 3b, 2026-12-28
- Answer: 3b, in `wm/callbacks.blood`, because `run-callback` and `debug-windows` need them. Phase 2 decides when they run.
- Based on: `docs/PLAN.md`; phase 2 had not started them
- Changed: nothing

## Q12: Should the error about implicit stdin still name AeroSpace?
- Asked by: 3c, 2026-12-28
- Answer: Yes. It describes a change in AeroSpace v0.20.0, and Bloodspace has no such version.
- Based on: `Sources/Cli/_main.swift`
- Changed: nothing

## Q13: What happens to a queued key press when the mode changes?
- Asked by: 2 and 1d, 2026-12-28
- Answer: It runs the new mode's binding of the same key, and is dropped if there is none. So a quickly typed `alt-r`, `h` works. The orchestrator first said to drop all of them; that was wrong.
- Based on: `HotkeyBinding.swift`, which looks up the binding when the handler runs
- Changed: the comment of `set_hotkeys` in `wm/mac.blood`

## Q14: How does read-only mode avoid changing windows?
- Asked by: 2, 2026-12-28
- Answer: The layer `wm.ReadOnlyMac` drops the calls that upstream guards. The server wraps its macOS layer in it.
- Based on: the `isReadOnly` checks upstream
- Changed: nothing yet

## Q15: May a command interrupt another command?
- Asked by: 3c, 2026-12-28
- Answer: No. Only a refresh in the background can be interrupted; it stays pending and runs again. A command always finishes and gives its answer. Only the layout after it can be cut short, because the waiting command or the pending refresh lays out the windows again. While the server is disabled no refresh runs, so there the layout always finishes.
- Based on: `runLightSession` in `refresh.swift`, which cancels only `activeRefreshTask`; `wm/session.blood`
- Changed: the layout while disabled, in phase 2

## Q16: Who answers what in a client's request?
- Asked by: 3c, 2026-12-28
- Answer: `World.run_request` runs a parsed command. The server decodes the request, handles `subscribe` first, then asks `World.error_when_disabled`, and only then answers `--help` and wrong arguments. The answer goes out before the server quits.
- Based on: `newConnection` in `server.swift`
- Changed: nothing

## Q17: May the macOS layer stay in Objective-C?
- Asked by: the user, 2026-12-28
- Answer: No. The user's words: "if we have what it needs, part of the first version is to rip out all the objective-c and replace it all with blood." See Q20 for parts that are hard.
- Based on: the user's words; spikes by the main session
- Changed: phase 6 in `docs/PLAN.md`

## Q18: How long may a slow app take?
- Asked by: 4b, 2026-12-28
- Answer: One second for all requests of a read, and ten for the first look at the start, so that its windows find their old places. A late answer isn't lost: it counts for the next look. A hung app can't hold up the start for long, because subscribing to it already fails after a second.
- Based on: `MacApp.swift` and `initAppBundle.swift`, where every request has one second and the sum has no limit; `mac/jobs_tests.blood`
- Changed: `ReadMode.Startup` in `wm/mac.blood`; `mac/jobs.blood`

## Q19: Does a pattern match a title that can't be read?
- Asked by: 4b, 2026-12-28
- Answer: It is compared with the empty text, so `.*` matches.
- Based on: `MacWindow.swift` (`getTitle ... ?? ""`)
- Changed: `wm/callbacks.blood`

## Q20: Are Blood's gaps and its age a reason to keep Objective-C or to use another language?
- Asked by: the main session, 2026-12-28 (**User**, answered)
- Answer: No. The user's words: "I don't care about the inherent risk with blood, that's the whole point of this excersise". Where there is a choice, take Blood, and work around compiler gaps in Blood. Only something that is truly impossible, shown by a compiler message or a failing test after trying the workarounds, goes back to the user. Tests, crash recovery and the limits on touching the desktop stay as they are.
- Based on: the user's words
- Changed: nothing; `docs/BLOOD_REVIEW.md` still records the costs

## Q21: Do the review, the notes and the user documents compare Blood with Swift?
- Asked by: the main session, 2026-12-28 (**User**, answered)
- Answer: No, they don't mention Swift at all, and nobody runs a comparison.

## Q22: What happens to a window title that contains half a surrogate pair?
- Asked by: 6b, 2026-12-28
- Answer: The lone half becomes U+FFFD and the rest of the title stays. The Objective-C layer made the whole title empty by mistake.
- Based on: small programs by 6b for the conversion itself. That AeroSpace shows the same is expected from how its language converts text, and not run
- Changed: the text conversion in `mac/ax_api.blood`
