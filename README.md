# Bloodspace

Bloodspace is a tiling window manager for macOS on Apple Silicon. It places your windows side by side
without overlap, groups them in workspaces, and is controlled with keyboard shortcuts, a text file
with your settings and a command line tool.

It is written in the programming language [Blood](https://github.com/anomalyco/blood), as a port of
[AeroSpace](https://github.com/nikitabobko/AeroSpace). It aims to have all of AeroSpace's
commands, settings and behaviour. [docs/BEHAVIOR.md](docs/BEHAVIOR.md#differences-from-aerospace) lists
every deliberate difference.

## Status

Bloodspace is built and tested against a fake macOS: a stand-in in memory with windows, screens and
apps. It **has not yet run on a real desktop**. The first real run can show problems with the
parts that only macOS has, such as moving windows, hotkeys and the permission dialog. It is also untested
whether your windows come back after a crash, although the code for that exists.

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
AeroSpace.

## Documents

For users:

- [Installation](docs/INSTALL.md)
- [User guide](docs/USER_GUIDE.md): concepts, commands and settings
- [Effective use](docs/EFFECTIVE_USE.md): a first setup, daily work, moving from AeroSpace
- [Removal](docs/UNINSTALL.md)

For developers:

- [Architecture](docs/ARCHITECTURE.md): the parts and how they work together. Start here
- [Design](docs/DESIGN.md): the decisions and their reasons
- [Behaviour](docs/BEHAVIOR.md): what it does, and the differences from AeroSpace
- [Conformance](docs/CONFORMANCE.md): the comparison with AeroSpace, file by file
- [Checks](docs/CHECKS.md): the automatic checks and how to add one
- [Blood review](docs/BLOOD_REVIEW.md): where Blood helped this project and where it cost

## Licence

MIT, see [LICENSE](LICENSE). Bloodspace is derived from AeroSpace, copyright Nikita Bobko, which has the
same licence.
