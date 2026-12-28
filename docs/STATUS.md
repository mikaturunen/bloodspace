# Status of the build

For whoever continues the build if the orchestrator stops. Deleted when `tools/done.sh` prints DONE.

- **Merged into `port`:** phases 0 to 5 (window manager, macOS layer in Objective-C, server, client, installation,
  reviews, all documents).
- **Phase 6, the macOS layer in Blood.** Design: "Phase 6" in [PLAN.md](PLAN.md). Merged into `native/`: the foundation, Accessibility,
  system, menu and windows. Running: the host and the watchdog (`w/6e-host`), and a review of `native/` against `mac/`.
- **After that:**
  1. Merge `w/6e-host` and fix what the review finds.
  2. Delete `mac/`, `app/main.m`, `tools/login-item.m` and the old tests; rename `native` to `mac` and the new app to `app`.
  3. Change `tools/done.sh` to the new test scripts, and CHECKS.md with it.
  4. Rewrite what names Objective-C: ARCHITECTURE (last four sections, quitting), DESIGN ("The Objective-C layer", "Bringing
     windows back", the last table), BEHAVIOR and CONFORMANCE (file names, the watchdog), INSTALL ("What you need", "How to
     stop it"), UNINSTALL ("What it does").
  5. Write the conclusion of BLOOD_REVIEW.md. Run `tools/done.sh`.
