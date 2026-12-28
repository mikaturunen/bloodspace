# Bloodspace

A tiling window manager for macOS, written in Blood. It is a port of
[AeroSpace](https://github.com/nikitabobko/AeroSpace) (Swift, MIT) and aims to have all of its
functions and behaviour. macOS on Apple Silicon only.

## How to work here

### Plans get an outside critique

Every time you generate a plan for something:

1. Treat it as your first draft.
2. Hand it to a clean, context-free sub-agent for critique. Give it the plan and where the sources
   are. Don't give it your reasoning or the answer you hope for.
3. Update the plan with the findings you accept, and note why you rejected any others.
4. Only then implement it.

### Design for multiple sub-agents, and use them wisely

- Design everything so that several sub-agents can take part: split work into parts with fixed file
  ownership and agree on the shared types and service signatures before anyone starts.
- Run independent parts in parallel, each in its own git worktree. Don't let two agents edit the
  same file.
- Give each agent the goal, the upstream files to read, the files it owns, the contract it must not
  change, and the checks it must pass.
- Do small or tightly coupled work yourself. An agent costs more than a few tool calls.
- Check what agents report: run the tests yourself before you merge or claim something works.

### Turn repeat issues into checks

Lean heavily on lint rules, hooks and tests. When the same issue comes up a second time, turn it into
one of these so it fails before anything bigger runs. A written rule is the last resort, for things
no check can catch. Read `docs/CHECKS.md` when you add or change a check, or when one fails.
It has the steps and the list of existing checks. Don't list checks here.

### Git

- No AI attribution in commits or pull requests: no `Co-Authored-By`, no "Generated with".
- Commit messages contain only the change description.

## Blood

- Use the `blood` skill (`.claude/skills/blood`) before you write `.blood` code.
- The compiler is `~/.blood/bin/blood`. The version is pinned in `workspace.blood`.
- Inner loop: edit, then `blood test`. Before you finish: `blood check`, `blood lint`, `blood test`.
- Test with Blood's own tests, as a normal part of every change and not only for repeat issues. Put
  `test` blocks in a sibling `foo_tests.blood`, and replace services with `provide` (such as the fake
  macOS layer or `std.sys.MemFs`). Use property tests for rules that must hold for any input, such
  as tree invariants, and the `verify` package for small state machines. See `blood guide testing`.
- `blood guide <topic>` works offline. `blood map --sig 'std.text.*'` shows signatures.

## Safety

- Running the server for real moves and resizes every window on the desktop and asks for the
  Accessibility permission. Don't start it unless the user asks. Use the fake macOS layer instead.

## Documents

Start with `docs/ARCHITECTURE.md`. Behaviour is specified in `docs/BEHAVIOR.md`, design decisions in
`docs/DESIGN.md`, installation in `docs/INSTALL.md`.
