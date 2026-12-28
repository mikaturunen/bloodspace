# Questions and answers

Every question an agent raised during the build, with its answer. Look here before asking. The
orchestrator adds entries; agents send questions to it.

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
