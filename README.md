# Bloodspace

![Bloodspace in pixel letters. Blood flows behind three tiled windows, and a crimson frame moves from one window to the next.](docs/hero.gif)

Bloodspace is a tiling window manager for macOS on Apple Silicon. It places your windows side by side
without overlap, groups them in workspaces, and is controlled with keyboard shortcuts, a text file
with your settings and a command line tool.

It is written entirely in the programming language [Blood](https://github.com/anomalyco/blood), including the
part that talks to macOS.

- 47 commands, for shortcuts, scripts and the terminal
- tiles, accordions, floating windows and named workspaces, also on several monitors
- a crimson frame around the active window, in any color you like
- keyboard modes, rules for new windows, gaps, and events for status bars
- a second process that is there to bring your windows back if the app crashes

## Status

The current version is 0.2.1. The [release notes](docs/RELEASE_NOTES.md) say what it does and why you might want it.

Bloodspace is built and tested against a fake macOS: a stand-in in memory with windows, screens and
apps. It has run on one real desktop since 2026-12-28, where it works well, but the [checklist](docs/LIVE_RUN.md) for that
isn't done yet. So you may find problems with several monitors or unusual apps. It is also open whether your windows come
back after a crash, although the code for that exists.

Blood is young and changes often. The build needs exactly the version in `workspace.blood`.

## Build and install

You need a Mac with Apple Silicon, macOS 15 or later, the Xcode command line tools and Blood 0.0.25. In
a clone of this repository:

```sh
tools/build-app.sh   # builds the app and the command line tool into build/
tools/install.sh     # copies them to ~/Applications and to a folder for commands
```

Neither starts the app. Before you start it, read [docs/INSTALL.md](docs/INSTALL.md): Bloodspace needs the
Accessibility permission, and it moves and resizes all of your windows. Don't run it together with
another window manager.

## Shortcuts

`alt` in the config is the Option key (⌥) of a Mac keyboard. ⇧ is Shift.

| Press | What it does |
|---|---|
| ⌥H, ⌥J, ⌥K, ⌥L | Focus the window to the left, below, above, to the right |
| ⌥⇧H, ⌥⇧J, ⌥⇧K, ⌥⇧L | Move the window in that direction |
| ⌥1 to ⌥9, ⌥ and most letters | Go to that workspace |
| ⌥⇧ and the same keys | Send the window to that workspace |
| ⌥Tab | Go back to the previous workspace |
| ⌥⇧Tab | Move the workspace to the next monitor |
| ⌥- and ⌥= | Make the window smaller or larger |
| ⌥/ | Tiles. Again: switch between side by side and stacked |
| ⌥, | Accordion. Again: switch its direction |
| ⌥⇧; | Service mode, for one of the keys below |

In service mode:

| Press | What it does |
|---|---|
| F | Let the window float, or put it back among the tiles |
| R | Put all windows of the workspace side by side again |
| Backspace | Close all windows of the workspace but this one |
| ⌥⇧H, ⌥⇧J, ⌥⇧K, ⌥⇧L | Join the window with its neighbour in that direction |
| Esc | Reload the config and leave the mode |

These are the keys of a US keyboard. The guide has [the same list for Nordic
keyboards](docs/USER_GUIDE.md#what-the-built-in-config-sets), where `;` is Ö, for example. To change
shortcuts or the space between windows, choose "Open config in ..." in the menu. The
[user guide](docs/USER_GUIDE.md#configuration) explains all settings.

## Documents

For users:

- [Installation](docs/INSTALL.md)
- [User guide](docs/USER_GUIDE.md): concepts, commands and settings
- [Effective use](docs/EFFECTIVE_USE.md): a first setup, daily work, layouts for common tasks
- [Removal](docs/UNINSTALL.md)
- [Release notes](docs/RELEASE_NOTES.md)
- [Switching from AeroSpace](docs/SWITCHING.md)

For developers:

- [Architecture](docs/ARCHITECTURE.md): the parts and how they work together. Start here
- [Design](docs/DESIGN.md): the decisions and their reasons
- [Behaviour](docs/BEHAVIOR.md): what it does, as seen from outside, and its limits
- [Checks](docs/CHECKS.md): the automatic checks and how to add one
- [Blood review](docs/BLOOD_REVIEW.md): where Blood helped this project and where it cost
- [Live run](docs/LIVE_RUN.md): what has to be checked on a real desktop

History of the first build: [plan](docs/PLAN.md), [questions](docs/QUESTIONS.md),
[comparison](docs/CONFORMANCE.md) and [notes](docs/BUILD_NOTES.md).

## Licence

MIT, see [LICENSE](LICENSE).
