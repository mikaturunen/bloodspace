# Automatic checks

Checks that catch repeat issues early, before a full build, a test run, a sub-agent or a push.
Lean heavily on them: a check runs every time, while a written rule has to be remembered.

## Setup

Git hooks need this once per clone:

```sh
git config core.hooksPath .githooks
```

## Existing checks

| Check | Catches | Doesn't cover |
|---|---|---|
| `.githooks/commit-msg` | AI attribution in commit messages: any `Co-Authored-By` line, or "Generated with/by" and an AI tool's name | Pull request text; check it by hand |
| `.githooks/pre-commit` | Staged Blood code that doesn't typecheck; a `docs/`, `tools/` or `.githooks/` path in `CLAUDE.md` that doesn't exist | Lint and tests; run them yourself |
| `.githooks/pre-merge-commit` | The same in a merge, such as two branches that define the same name | Merges with conflicts; `pre-commit` runs when you commit those |
| `tools/check-merge.sh [branch]` | A branch that conflicts or doesn't typecheck once merged with `port` (or `branch`). Run it before you hand a branch over | Behaviour; run the tests after the merge |
| `server_fake/docs_tests.blood`, part of `blood test` | A user guide that differs from the program in commands, flags, usage texts, config keys or defaults; a `toml` or `sh` example in the documents that doesn't parse | Prose, `bash` blocks and links |
| `tools/check-docs.py`, part of `tools/done.sh` | A file, function, link or heading in the README, ARCHITECTURE, DESIGN or BEHAVIOR that doesn't exist; a deliberate difference that is only in CONFORMANCE or only in BEHAVIOR; a dead link or heading in any document of `docs/` | Whether the text is right |
| `tools/done.sh` | An unfinished build: Objective-C, C or Swift files, scripts that call their compilers, stubs, missing packages or documents, a `LICENSE` without both copyright lines, failing check, lint, tests, app build or end-to-end test, open conformance findings | Whether the documents are right |

## Tests that `blood test` doesn't run

| Script | Tests |
|---|---|
| `mac/test/run.sh` | The shim's event queue, app threads, byte format, processes and file watch, without calling other apps; also with the address, undefined behaviour and thread sanitizers |
| `mac/test_ui/run.sh` | Menu, windows and alerts without showing them, and how the host ends after a quit, a signal or a trap; also with sanitizers |
| `cli/test/run.sh` | The built client against a scripted server on a temporary socket |
| `tools/e2e.sh` | The real client against the server on a fake macOS: commands, events, hung apps, quitting, crash recovery. Uses its own socket and home |
| `tools/test-install.sh` | Builds the app, then installs, updates and removes it in a temporary folder; also the shell completion. Never starts the app |

## Adding a check

1. Pick the earliest and cheapest place that can catch the issue: a `blood lint` rule or a
   `blood rewrite` pattern, a git hook in `.githooks/`, a Claude Code hook in
   `.claude/settings.json`, or a Blood test (`blood test`).
2. Make the failure message say what is wrong and how to fix it.
3. Prove it works: show that it rejects the bad case and accepts a good one.
4. Keep hooks fast (about a second). Slower checks belong in the test suite.
5. Add it to the table above.

Write a rule in `CLAUDE.md` only when no lint rule, hook or test can catch the issue. If a check can
catch part of it, add the check and write down only the rest.
