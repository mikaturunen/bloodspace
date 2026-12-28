# Build notes

Raw material for a three-part LinkedIn write-up about building Bloodspace. Facts and moments, not
finished text. Evidence about the language itself is in `BLOOD_REVIEW.md`; don't repeat it here.

Rules: say where each fact comes from. Write down failures and wrong guesses too, when they happen.
Mark what is measured, reported by an agent, or opinion. No private details. Check every number again
before anything is posted, because the project keeps changing.

## Possible split

1. **Why, and the plan.** Porting a real macOS window manager to a pre-alpha language, on purpose.
2. **How agents built it.** The orchestrator, contracts first, questions written down, mistakes turned into checks.
3. **What Blood was like, and ripping out Objective-C.** What worked, what hurt, what the first live run showed.

## Part 1: why, and the plan

- The original: AeroSpace, 599 files (counted at `fa7f7c0`).
- The user on the risk of a pre-alpha language: "that's the whole point of this excersise".
- A fresh agent criticised the first plan and had 15 findings. All were accepted. The biggest: a crash in Blood
  runs no cleanup, so hidden windows would have stayed off screen (critique log in `PLAN.md`).
- A small prototype answered that before any real code was written.

## Part 2: how agents built it

- One orchestrator hands out work, answers questions and merges. Workers have their own worktrees and files.
- Shared types came first: 46 command stubs and a simulated macOS, 9 tests. The base commit is from 09:19 on
  2026-12-28. At 10:18 the server and the end-to-end test were merged. Tests on `port`: 9, then 490, 834 and 907
  (490 is the orchestrator's report, the others were run by the main session).
- "Done" is a script, not an opinion. `tools/done.sh` started with 19 gaps.
- Questions and answers are kept in `QUESTIONS.md`: 22 in the first build. An example that mattered: may one command interrupt
  another? The answer came from AeroSpace's source, not from a guess.
- **What went wrong**
  - Two workers sent questions to the wrong agent. Their briefs didn't say who answers. The orchestrator's address is now in every brief.
  - `CLAUDE.md` pointed to four documents that didn't exist, and its commands failed in a fresh shell. A
    fresh agent found this by trying everything in a clone.
  - The first pre-commit hook checked the files on disk and not what was staged, so broken code could
    pass. The same review proved it with a commit.
- **What we do better now**
  - Every plan goes to an agent without context before anyone builds it.
  - An issue that comes up twice becomes a hook, lint rule or test (`CHECKS.md`).
  - Reviewers get the sources but not our opinion.
  - An agent's "done" counts only after someone else has run the checks.

## Part 3: Blood, and ripping out Objective-C

- **A wrong assumption.** The plan said "some Objective-C is unavoidable". The user asked whether we could get rid of
  it. A few short spikes showed that a class written in Blood can be
  called by macOS, and that Accessibility calls and run-loop callbacks work without any Objective-C file.
  Lesson: we wrote "unavoidable" down without trying it.
- Crash recovery without the Objective-C host: a Blood parent process sees the child exit with code 101 and carries on (spike).
- Blood doesn't let a downloaded package touch raw memory, not even its own `objc` package. Ours may, if it says so.
- Expected promise: "faster and smaller changes with agents". We didn't find that sentence in Blood's
  material. Checks after a one-line edit took 1.6 to 1.8 s in the main session's test and 0.35 to 1.0 s in an
  agent's. Smaller changes: not shown so far.

## Log

Newest last. One line per event worth telling: date, what happened, why it matters, source.

- 2026-12-28: Objective-C goes. Version one is to be all Blood, with a check that fails if a C or Objective-C file is left.
- 2026-12-28: The last review found a real bug that 940 passing tests had missed: an app that needs more than a second to start stayed
  unmanaged, because its late answer was thrown away. The reviewer proved it with a small program. The bug was in the Objective-C part.
  (Reported by the review agent; fix and three new tests run by the orchestrator, commit 93a155d.)
- 2026-12-28: The same review found 17 open points in 91 files. Four needed no change, because they waited for code that was merged
  meanwhile. The conformance table now has 352 rows, none open. (Counted, commit 93a155d.)
- 2026-12-28: Dropping Blood's own `objc` package made the Objective-C removal easier. An outside project can't use its class builder, and
  our own declarations needed fewer than 60 lines in the spike. (Compiler message and spike, orchestrator.)
- 2026-12-28: Replacing the Objective-C host led to a better design. A watchdog process also brings windows back
  after a force quit, which neither AeroSpace nor our first version can do. (Design, not built yet.)
- 2026-12-28: The critic of the all-Blood design ran small programs instead of only reading, and found that our plan would never have quit: a
  main loop of our own hangs once macOS asks "may I terminate?". The first experiment had missed it, because its app always
  answered "no". (Measured by the critique agent; the fixed version measured by the orchestrator.)
- 2026-12-28: The same critique showed that sending error output through a pipe to the helper process would have killed programs that the user
  started from Bloodspace, minutes later and without a trace. Now it is a file. (Measured by the critique agent: exit by SIGPIPE.)
- 2026-12-28: macOS constants have traps for new languages. A run loop mode built from the text "kCFRunLoopCommonModes" compiles, runs and
  never fires; the real constant works. (Measured by the critique agent.)
- 2026-12-28: The first part of the macOS layer is Blood: screens, apps, mouse, hotkeys, programs, volume and file watch, 1,087 lines and
  25 new tests, also under the address and thread sanitizers. It took its agent 13 minutes. (Lines counted, tests run by the agent and the
  orchestrator, time from the task record.)
- 2026-12-28: The menu bar item and all windows are Blood now. 42 of 44 test pictures matched the old version at the first comparison. The other two,
  of the message window, looked wrong, but the port was right: macOS picks the button style from the SDK version stamped into the program. With
  the same stamp all 44 are identical. (Measured by the agent.)
- 2026-12-28: Rewriting the Accessibility part found a bug in the reviewed Objective-C. A line with the comment "Lossy, because an app can send half
  a surrogate pair" erased the whole window title in exactly that case. The agent first suspected its own port, and then ran the original
  calls in a small program. (Measured by the agent. Whether a real app sends such titles is not known.)
- 2026-12-28: The last Objective-C file is gone (commit 3c0db7d). 24 files with 5,169 lines, tests included, were replaced by Blood
  in one day. All 1,077 tests of that commit pass. (Counted and run by the orchestrator.)
- 2026-12-28: A review with planted mistakes showed what green tests are worth. 10 deliberate bugs in the macOS layer, such as a misspelled
  notification name, left all 119 tests green. (Measured by the review agent.) They became a work order: a test must fail for each one.
- 2026-12-28: The same review found the one real difference between old and new: `1` was sent to apps where they expect a true boolean.
  It compiled and passed every test. (Type proven by the review agent; the effect on apps isn't known.)
- 2026-12-28: The orchestrator's own reading of the watchdog code found a rare but nasty case: the app would have sent `kill -9` to the
  number of a process that had already ended, and that number could belong to another program by then. (By reading, fixed in a16c11e.)
- 2026-12-28: A test tool caused the failure it was looking for. The thread sanitizer waits one second when a program ends, and the test
  gave the app one second to quit. (Measured by the agent; the cause is its reading.)
- 2026-12-28: A second reviewer, who knew nothing of the author's reasons, had the crash helper on the bench: stopped it, filled its pipe, killed the
  app 100 times during startup. Ten findings, five proven with a run. The best one: stop the helper, quit normally, let it go on, and
  it treats the clean quit as a crash. (Measured by the review agent; fixes in progress.)
- 2026-12-28: The uninstaller deleted the whole folder `/tmp/bloodspace`, where somebody could keep a clone of this very repo. Now it deletes only the
  report it wrote. (Found by reading, fixed and tested by the orchestrator.)
- 2026-12-28: All 10 planted mistakes now make a test fail, and 24 tests are new. (Run by the agent; the tests also by the orchestrator, with sanitizers.)
- 2026-12-28: A reviewer calculated that a hung app loses windows after a crash from about 7 windows on. The test written to check that found
  worse: at one moment only 1 of 40 came back. Now all 40 are told their place within 2.8 of 3 seconds. (Measured on a simulated clock.)
- 2026-12-28: A fix can carry the next bug. macOS reports a process that is only stopped as if it had ended, although the program
  asked for ended ones only. The first fix for "don't signal a stranger's process" therefore took a stopped helper for a dead one. The test for
  another finding caught it. (Measured by the agent: `waitid` returned after 0.31 s with the code for "stopped".)
- 2026-12-28: `tools/done.sh` printed DONE for the first time, at commit 5b46e02: 1,102 tests, the sanitizer runs, the end-to-end test, build,
  install and removal, documents, 355 conformance rows without an open one. The app has still never run on a real desktop. (Run by the orchestrator.)
- 2026-12-28: The main session ran `tools/done.sh` and all tests again in a fresh clone of commit 4b95a6b: DONE, 1,102 tests pass. The
  conformance table has 354 rows, not 355: 286 the same and 68 deliberate differences. (Counted by the main session.)
- 2026-12-28: Bloodspace is a product of its own from here on. The documents speak for it, and `SWITCHING.md` has what matters to people who come
  from AeroSpace. The check of the documents against the code found one wrong sentence: `subscribe` also works while Bloodspace is disabled.
  (The user's decision; the check by the main session.)
- 2026-12-28: The first wish of its own: one window on a 6K screen shouldn't be stretched over the full width. (The user.)
- 2026-12-28, 15:17: The first live run. The user started the app, and its watchdog runs next to it. (Seen in the list of processes. What
  worked and what didn't isn't recorded yet.)
- 2026-12-28: The first installation on a real Mac broke a test: `tools/test-install.sh` assumes that Bloodspace isn't installed or running.
- 2026-12-28: The user's verdict after installing it and the first live run: "it works nicely". First stumbling block: the guides said `alt`, and
  no key on the user's keyboard has that name. Now they say that it is the Option key. (The user. The checklist in `LIVE_RUN.md` is still open.)
- 2026-12-28: First changes after the first live run: the menu names the monitor only if there are several, because "Built-in Retina Display" looked
  like an app to the user, and `single-window-max-width-percent` centers a lone window on wide screens. (Asked for by the user on the same day.)
- 2026-12-28: The frame around the active window. The plan went to an agent without context, which tried its assumptions with two small windows of its
  own and found that the frame would have been hidden behind the menu bar, updated too late, and left behind whenever a window came to the front.
  All three were fixed before any code existed. (The user asked for the frame; the measurements are the agent's.)
- 2026-12-28: `docs/hero.gif` is drawn by a Blood program of 260 lines, `tools/hero.blood`, including the GIF encoder. (Main session.)
