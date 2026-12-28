# Status of the build

For whoever continues the build if the orchestrator stops. Deleted when `tools/done.sh` prints DONE.

- **Merged into `port`:** phases 0 to 5 (window manager, macOS layer in Objective-C, server, client, installation,
  reviews, all documents).
- **Running:** phase 6, the macOS layer in Blood. Design and contract: "Phase 6" in [PLAN.md](PLAN.md) and
  `native/parts.blood`. One branch and worktree below `.claude/worktrees/` for each part:
  `w/6b-ax`, `w/6c-system`, `w/6d-ui`, `w/6e-host`.
- **After that:**
  1. Merge 6b, 6c, 6d; connect them in `native/live.blood` and the new app of 6e.
  2. Delete `mac/`, `app/main.m`, `tools/login-item.m` and the old tests; rename `native` to `mac` and the new app to `app`.
  3. Change `tools/done.sh` to the new test scripts, and CHECKS.md with it.
  4. Rewrite what names Objective-C: ARCHITECTURE (last four sections, quitting), DESIGN ("The Objective-C layer", "Bringing
     windows back", the last table), BEHAVIOR and CONFORMANCE (file names, the watchdog), INSTALL ("What you need", "How to
     stop it"), UNINSTALL ("What it does").
  5. Write the conclusion of BLOOD_REVIEW.md. Run `tools/done.sh`.
