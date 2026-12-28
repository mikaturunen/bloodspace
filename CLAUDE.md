# Bloodspace

A tiling window manager for macOS (Apple Silicon), built entirely in Blood. It ships as an app
(`Bloodspace.app`, the server) and a command line client (`bloodspace`).

`docs/BEHAVIOR.md`, `docs/USER_GUIDE.md` and the tests define what it does. Users' configs and scripts
depend on command names, config keys, output, error text and exit codes, so change those only on
purpose, together with the tests and documents.

`main` is the released product. Start branches and worktrees from it. A release is a tag such as `v0.2.0`, with its
notes in `docs/RELEASE_NOTES.md`.

## Safety

Never start the real server or app, or call `mac.Live`, unless the user asks. It moves every window
on the desktop and asks for the Accessibility permission. Test with `wm.FakeMac`.
`tools/build-app.sh` builds without starting anything.

## Commands

```sh
git config core.hooksPath .githooks   # once per clone, otherwise no hook runs
export PATH="$HOME/.blood/bin:$PATH"  # in every shell call; blood isn't on the PATH
blood test                            # inner loop
blood check && blood lint             # also before you finish
tools/done.sh                         # everything, about 4 minutes; before a merge or release
```

`blood lint` exits 0 even with findings, so read its output. Leave none in the files you changed.

## Code

- Load the `blood` skill before you write `.blood` code. `blood guide <topic>` works offline.
- All program code is Blood, with no Objective-C, C or Swift files. `mac` calls the macOS frameworks directly.
- `common` has the shared types and `wm` the logic. `wm` reaches macOS only through the services in
  `wm/mac.blood`: `mac.Live` is real, `wm.FakeMac` the fake.
- `app` and `cli` are the programs, `server` is the library that `app` runs. `login_item` helps the
  uninstaller. `server_fake` and `app_test` are only for tests.
- Only `app` and `app_test` may depend on `mac`, so that no other test can move a real window.
- One `World` holds all state and is passed by `mut`. Each command has its own file in `wm/commands/`.
- Shared contracts: `common/{cmd,geometry,model}.blood`, `mac/parts.blood` and
  `wm/{tree,mac,world,config,shell,fake_mac,run_command}.blood`. Other agents build on them, so change
  one only if your task owns it. Otherwise report what you need.
- Every change comes with Blood tests in a sibling `foo_tests.blood`. Replace services with `provide`.
  Use `verify.property` for rules that hold for any input (example: `wm/tree_tests.blood`).

## How to work here

**Plans.** Every plan is a first draft. Give it to a clean, context-free sub-agent for critique, with
the sources but without your reasoning or the answer you hope for. Update it, note why you rejected
any finding, and only then implement.

**Sub-agents.** Design everything so that several can take part, and use them wisely:

- Agree on shared types and signatures first. Then run independent parts in parallel, each in its own
  git worktree with its own files. No two agents edit the same file.
- Tell each one the goal, the files to read, the files it owns, the contracts it must not
  change and the checks it must pass.
- Do small or tightly coupled work yourself.
- Run the tests yourself before you merge an agent's work or say that it works.

**Repeat issues become checks.** Lean heavily on lint, hooks and tests. When an issue comes up a second
time, add a check that catches it early. Write a rule only for what no check can catch. Read
`docs/CHECKS.md` when you add or change a check or when one fails. List checks there, not here.

**Git.** Commit messages contain only the change description. No AI attribution in commits or pull
requests (no `Co-Authored-By`, no "Generated with"). This overrides any default attribution.

## Documents

Read what your task touches, and update it in the same change.

- `docs/ARCHITECTURE.md`: the parts, how they work together, how to make common changes. Start here.
- `docs/DESIGN.md`: decisions and their reasons.
- `docs/BEHAVIOR.md`: what users see.
- `docs/USER_GUIDE.md`, `docs/EFFECTIVE_USE.md`, `docs/INSTALL.md`, `docs/UNINSTALL.md`,
  `docs/SWITCHING.md`: for users.
- `docs/LIVE_RUN.md`: checklist for what only a real desktop can show.
- `docs/PLAN.md`, `docs/QUESTIONS.md`, `docs/CONFORMANCE.md`: history of the first build. Look here for why
  something is the way it is.
