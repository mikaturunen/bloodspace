# Bloodspace

A macOS (Apple Silicon) tiling window manager in Blood: a complete port of
[AeroSpace](https://github.com/nikitabobko/AeroSpace) (Swift, MIT) at commit `fa7f7c0`. The Swift
source at that commit defines the behaviour, including error text and exit codes. Read it, don't
guess. It isn't in this repo; clone it outside.

Work is on branch `port`; `main` is far behind. Start branches and worktrees from `port`.

## Safety

Never start the real server or app, or call `mac.Live`, unless the user asks. It moves every window
on the desktop and asks for the Accessibility permission. The user does the first live run. Test
with `wm.FakeMac`.

## Commands

```sh
git config core.hooksPath .githooks   # once per clone, otherwise no hook runs
export PATH="$HOME/.blood/bin:$PATH"  # in every shell call; blood isn't on the PATH
blood test                            # inner loop
blood check && blood lint             # also before you finish
```

`blood lint` exits 0 even with findings, so read its output. Leave none in the files you changed.

## Code

- Load the `blood` skill before you write `.blood` code. `blood guide <topic>` works offline.
- `common` has the shared types and `wm` the logic. `wm` reaches macOS only through the service
  `wm.Mac`: `mac.Live` is real, `wm.FakeMac` the fake. `server` and `cli` are the programs.
- One `World` holds all state and is passed by `mut`. Each command has its own file in `wm/commands/`.
- Shared contracts: `common/{cmd,geometry,model}.blood`, `mac/shim.h` and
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
- Tell each one the goal, the upstream files to read, the files it owns, the contracts it must not
  change and the checks it must pass.
- Do small or tightly coupled work yourself.
- Run the tests yourself before you merge an agent's work or say that it works.

**Repeat issues become checks.** Lean heavily on lint, hooks and tests. When an issue comes up a second
time, add a check that catches it early. Write a rule only for what no check can catch. Read
`docs/CHECKS.md` when you add or change a check or when one fails. List checks there, not here.

**Git.** Commit messages contain only the change description. No AI attribution in commits or pull
requests (no `Co-Authored-By`, no "Generated with"). This overrides any default attribution.

## Documents

- `docs/PLAN.md`: design decisions, packages, work split. Read the parts your task touches.
- `docs/QUESTIONS.md`: answered questions. Look here before you ask one. During the
  build the orchestrator adds the entries; send questions to it.
