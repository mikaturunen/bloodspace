#!/usr/bin/python3
"""Tests the generated shell completion against the client's parser and in the real shells.

Usage: tools/completion/test.py CLIENT COMPLETION_DIR

Starts no server and doesn't read the user's shell configuration. fish is tested only as far as its
code runs in sh, unless it is installed.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

CLIENT, OUT = str(Path(sys.argv[1]).resolve()), Path(sys.argv[2]).resolve()
COMMON = Path(__file__).resolve().parents[2] / "common"
BASH, ZSH, FISH = OUT / "bash/bloodspace", OUT / "zsh/_bloodspace", OUT / "fish/bloodspace.fish"
# Old names that the parser accepts but the usage text leaves out.
OLD_FLAGS = {("list-windows", "--app-id")}
# What a user may type where the completion has nothing to offer.
TYPED = ["5", "window-id"]

# Stands in for the client. The names contain what could break a shell or run code.
NASTY = "$(touch PWNED) `touch PWNED` 'a\" *: \\ ;"
FAKE_CLIENT = r"""#!/bin/sh
echo "$*" >>"$FAKE_LOG"
case $* in
  'list-windows --all --format %{window-id}%{tab}%{app-name} - %{window-title}') printf '7\tApp - %s\nnext line\n8\tB\033[31m\n' "$NASTY" ;;
  'list-apps --format %{app-pid}'*) printf '42\tApp\n' ;;
  'list-apps --format %{app-bundle-id}'*) printf 'com.app\tApp\n' ;;
  'list-monitors --format '*) printf '1\tBuilt-in: Display\n' ;;
  'list-workspaces --monitor all --empty no') printf '1\nmy space\na:b\n%s\n' "$NASTY" ;;
  'config --get mode --keys') printf 'main\nresize\n' ;;
  'config --get mode.main.binding --keys') echo alt-h ;;
  'config --get mode.resize.binding --keys') echo esc ;;
  'config --major-keys') printf 'gaps\nmode\n' ;;
  *) echo "unexpected: $*" ; exit 2 ;;
esac
"""

failures = 0


def check(ok, what):
    global failures
    if not ok:
        failures += 1
        print("FAILED:", what, file=sys.stderr)


def equal(got, want, what):
    check(got == want, f"{what}:\n  got  {got}\n  want {want}")


def run(args, env, cwd):
    p = subprocess.run(args, env=env, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
    return p.stdout, p.stderr


class Shells:
    def __init__(self, tmp):
        self.tmp = tmp
        self.log = Path(tmp) / "log"
        fake = Path(tmp) / "bin/bloodspace"
        fake.parent.mkdir()
        fake.write_text(FAKE_CLIENT)
        fake.chmod(0o755)
        self.env = {"PATH": f"{fake.parent}:/usr/bin:/bin", "HOME": tmp, "ZDOTDIR": tmp, "LC_ALL": "en_US.UTF-8",
                    "FAKE_LOG": str(self.log), "NASTY": NASTY, "BLOODSPACE_SOCKET": "/nonexistent/socket"}

    def parse(self, words):
        """What the real client says without a server."""
        return "".join(run([CLIENT, *words], self.env, self.tmp))

    def candidates(self, words, current=""):
        """The lines of the shared function."""
        out, err = run(["/bin/sh", "-c", '. "$0"; _bloodspace_candidates "$@"', str(self.code), current, *words],
                       self.env, self.tmp)
        equal(err, "", f"errors for {words}")
        return out.splitlines()

    @property
    def code(self):
        return Path(self.tmp) / "candidates.sh"

    def bash(self, shell, words, current=""):
        # The second listing shows whether something stays behind in the user's shell.
        script = """. "$0"; COMP_WORDS=(bloodspace "$@"); COMP_CWORD=$# COMPREPLY=() before='' _=''
            state() { compgen -v; shopt; set -o; }
            before=$(state); _bloodspace; [ "$before" = "$(state)" ] || echo leaked; printf '%s\\n' "${COMPREPLY[@]}" """
        out, err = run([shell, "--norc", "--noprofile", "-c", script, str(BASH), *words, current], self.env, self.tmp)
        equal(err, "", f"errors of {shell} for {words}")
        return out.splitlines()

    def zsh(self, words, current=""):
        script = """compdef() { :; }; _describe() { print -rl -- "${(@P)2}"; }; . "$1"; shift
            words=(bloodspace "$@"); CURRENT=$#words; PREFIX=${words[-1]}; before=''; before=$(set +o; print -l ${(ko)parameters})
            _bloodspace; [[ $before == "$(set +o; print -l ${(ko)parameters})" ]] || echo leaked"""
        out, err = run(["/bin/zsh", "-f", "-c", script, "zsh", str(ZSH), *words, current], self.env, self.tmp)
        equal(err, "", f"errors of zsh for {words}")
        return out.splitlines()


def shared_code(tmp):
    """The function that all three files embed."""
    fish = FISH.read_text()
    quoted = re.search(r"/bin/sh -c '(.*)\n_bloodspace_candidates \"\$@\"' sh", fish, re.S)[1]
    code = re.sub(r"\\([\\'])", r"\1", quoted)
    for file in (BASH, ZSH):
        check(code in file.read_text(), f"{file.name} embeds other code than fish")
    (Path(tmp) / "candidates.sh").write_text(code)


def is_flag(word):
    return re.match(r"--?[a-z]", word) is not None


def test_flags(shells, commands):
    """The completion has exactly the flags that the parser knows."""
    sources = "".join(f.read_text() for f in COMMON.glob("*.blood") if not f.name.endswith("_tests.blood"))
    flags = sorted(set(re.findall(r'"(--[a-z][a-z-]*)"', sources)))
    check(len(flags) > 30, f"only {len(flags)} flags found in {COMMON}")
    for command in commands:
        offered = set(shells.candidates([command], "-"))
        known = {f for f in flags if f"Unknown flag '{f}'" not in shells.parse([command, f])}
        known -= {f for c, f in OLD_FLAGS if c == command}
        equal(sorted(offered), sorted(known), f"flags of {command}")


def test_lines(shells, commands):
    """Every candidate can be completed to a line that the parser accepts."""
    known = {}

    def accepted(words):
        if words not in known:
            known[words] = not re.search("ERROR:|Unrecognized|must be|Possible values", shells.parse(words))
        return known[words]

    def leads_somewhere(words, depth):
        if accepted(words):
            return True
        if depth == 0:
            return False
        following = [c.split("\t")[0] for c in shells.candidates(words)]
        plain = [c for c in following if not is_flag(c)][:1]
        # Last the flags, such as the `--get` that `config --json` needs.
        return any(leads_somewhere((*words, w), depth - 1) for w in plain + TYPED + [f for f in following if is_flag(f)][:3])

    for command in commands:
        for candidate in shells.candidates([command]):
            words = (command, candidate.split("\t")[0])
            check(leads_somewhere(words, 4), f"no valid line starts with {words}")


def test_context(shells):
    for words, current, want in (
        ("focus --boundaries", "", ["workspace", "all-monitors-outer-frame"]),
        ("focus --window-id 7", "", ["--help"]),
        ("focus left", "-", ["--help", "--ignore-floating", "--wrap-around", "--boundaries", "--boundaries-action",
                             "--fail-if-fullscreen", "--fail-if-macos-native-fullscreen"]),
        ("fullscreen off", "-", ["--help", "--window-id", "--fail-if-noop"]),
        ("fullscreen --fail-if-noop", "", ["on", "off", "--help", "--window-id", "--no-outer-gaps"]),
        ("single-window-full-width", "", ["on", "off", "--help", "--workspace", "--fail-if-noop"]),
        ("enable toggle", "-", ["--help"]),
        ("list-windows --all", "-", ["--help", "--format", "--count", "--json"]),
        ("list-monitors --focused", "", ["no", "--help", "--mouse", "--format", "--count", "--json"]),
        ("list-monitors --focused no", "", ["--help", "--mouse", "--format", "--count", "--json"]),
        ("list-workspaces --monitor", "", ["all", "mouse", "focused", "1\tBuilt-in: Display"]),
        ("list-workspaces --monitor 1 all", "", ["all", "mouse", "focused", "1\tBuilt-in: Display", "--help", "--visible",
                                                 "--empty", "--format", "--count", "--json"]),
        ("list-windows --pid", "", ["42\tApp"]),
        ("list-windows --app-bundle-id", "", ["com.app\tApp"]),
        ("list-windows --format", "", []),
        ("resize width -10", "", ["--help", "--window-id"]),
        ("echo", "", ["--", "--help", "--stderr", "--window-id"]),
        ("echo -- a", "", []),
        ("volume set", "", ["--help", "--no-gui"]),
        ("test a", "", ["=", "~=", "--help"]),
        ("trigger-binding --mode main", "", ["alt-h", "esc", "--help"]),
        ("mode --", "", ["main", "resize"]),
        ("config --get", "", ["gaps", "mode"]),
        ("layout h_tiles v_tiles", "", ["accordion", "tiles", "horizontal", "vertical", "h_accordion", "v_accordion", "h_tiles",
                                        "v_tiles", "tiling", "floating", "--help", "--window-id", "--workspace", "--root",
                                        "--fail-if-noop"]),
        ("no-such-command", "", []),
        ("focus --no-such-flag", "", []),
    ):
        equal(shells.candidates(words.split(), current), want, f"after '{words}'")
    equal(shells.candidates(["close", "--window-id"])[1:], ["8\tB[31m"], "ids are only numbers, without control characters")
    shells.log.unlink()
    shells.candidates(["workspace"], "--")
    check(not shells.log.exists(), "typing a flag asks the server for values")


def test_shells(shells):
    bashes = {"/bin/bash", shutil.which("bash")}
    for bash in bashes:
        equal(shells.bash(bash, [], "work"), ["workspace", "workspace-back-and-forth"], f"{bash}: commands")
        equal(shells.bash(bash, ["layout"], "v_"), ["v_accordion", "v_tiles"], f"{bash}: layouts")
        equal(shells.bash(bash, ["workspace"], "my"), ["my\\ space"], f"{bash}: a name with a space")
        equal(shells.bash(bash, ["close", "--window-id"]), ["7", "8"], f"{bash}: windows")
        nasty = shells.bash(bash, ["workspace"], "$")
        equal(len(nasty), 1, f"{bash}: names with special characters")
        equal(run([bash, "-c", f"printf %s {nasty[0]}"], shells.env, shells.tmp)[0], NASTY, f"{bash}: quoting")
    equal(shells.zsh(["workspace"])[:4], ["1", "my space", "a\\:b", NASTY.replace("\\", "\\\\").replace(":", "\\:")], "zsh: workspaces")
    equal(shells.zsh(["list-workspaces", "--monitor"])[-1], "1:Built-in: Display", "zsh: descriptions")
    equal(len(shells.zsh([])), len(shells.candidates([])), "zsh: commands")
    check(not list(Path(shells.tmp).rglob("PWNED")), "a window title or workspace name ran as code")
    # Without a server.
    (Path(shells.tmp) / "bin/bloodspace").write_text("#!/bin/sh\necho \"Can't connect\" >&2\nexit 2\n")
    equal(shells.candidates(["mode"]), ["--help"], "without a server")
    if shutil.which("fish"):
        equal(run(["fish", "--no-config", "-c", f"source {FISH}; complete -C 'bloodspace layout v_'"], shells.env, shells.tmp),
              ("v_accordion\nv_tiles\n", ""), "fish")
    else:
        print("fish isn't installed: its own few lines aren't tested")


def main():
    with tempfile.TemporaryDirectory() as tmp:
        shells = Shells(tmp)
        shared_code(tmp)
        commands = re.findall(r"^  ([a-z-]+) ", shells.parse(["--help"]).split("SUBCOMMANDS:")[1], re.M)
        check(len(commands) > 40, f"only {len(commands)} commands")
        equal([c.split("\t")[0] for c in shells.candidates([])], commands + ["--help", "--version"], "commands")
        test_flags(shells, commands)
        test_lines(shells, commands)
        test_context(shells)
        test_shells(shells)
    print(f"{failures} failed" if failures else "ok: shell completion")
    sys.exit(failures != 0)


main()
