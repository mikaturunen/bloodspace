# Status of the build

For whoever continues the build if the orchestrator stops. Deleted when `tools/done.sh` prints DONE.

- **Merged into `port`:** everything in [PLAN.md](PLAN.md), also phase 6. No Objective-C or C file is left.
- **Running, each in its own worktree:**
  1. `w/7a-ax-tests`: booleans as real booleans, and tests that notice mistakes in the calls to macOS.
  2. `w/7b-docs`: documents that still name the old Objective-C files.
  3. `w/7c-review`: a review of the host, the watchdog and the install scripts. Fix what it finds.
- **After that:** merge, run `tools/done.sh`, and check BLOOD_REVIEW.md against the final numbers.
