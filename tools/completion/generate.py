#!/usr/bin/python3
"""Writes the shell completion of the `bloodspace` client.

Usage: tools/completion/generate.py CLIENT OUT_DIR

Everything comes from the client itself: the commands from `--help`, their flags and arguments from
the usage text, and the values of a flag from the parser's error message. So the completion always
fits the client that it is built with. Text that this script doesn't understand stops it.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent

# What to offer for a placeholder of the usage text. `<x>` is looked up by `_bloodspace_lookup`, and
# `<any>` gives nothing.
VALUES = {
    "window-id": "<window-id>",
    "workspace": "<workspace>",
    "workspace-name": "<workspace>",
    "workspace...": "focused|visible|<workspace>",
    "monitor...": "all|mouse|focused|<monitor>",
    "binding-mode": "<mode>",
    "mode-id": "<mode>",
    "binding": "<binding>",
    "pid": "<pid>",
    "app-bundle-id": "<app-bundle-id>",
    "name": "<config-key>",
}
ANYTHING = {"output-format", "number", "dfs-index", "lhs", "rhs", "string", "monitor-pattern", "bloodspace-shell-expr"}
# The parser lists these when it gets a wrong one.
LISTED = {"boundary", "action", "boundary-action", "target-layout", "mouse-position", "event"}


class Client:
    def __init__(self, path):
        self.path = str(Path(path).resolve())
        # No server, so that no command does anything.
        self.env = {**os.environ, "BLOODSPACE_SOCKET": "/nonexistent/socket"}

    def run(self, *args):
        p = subprocess.run([self.path, *args], env=self.env, stdin=subprocess.DEVNULL, capture_output=True, text=True)
        return p.stdout + p.stderr

    def commands(self):
        """The name and summary of every command."""
        table = self.run("--help").split("SUBCOMMANDS:\n")[1]
        found = re.findall(r"^  ([a-z-]+) +(\S.*)$", table, re.M)
        assert len(found) == len(table.strip().splitlines()), table
        return found

    def listed(self, *args):
        """The values that the parser suggests instead of a wrong last argument."""
        error = self.run(*args, "?")
        m = re.search(r"Possible values: \(([a-z_|-]+)\)", error)
        assert m, f"no values in the error of {args}: {error}"
        return m[1]


def value(client, where, placeholder, many):
    if many and placeholder + "..." in VALUES:
        return VALUES[placeholder + "..."] + "+"
    if placeholder in LISTED:
        found = client.listed(*where)
    elif placeholder in ANYTHING:
        found = "<any>"
    else:
        found = VALUES[placeholder]
    return found + ("+" if many else "")


def form(client, command, text):
    """One line of the usage text, as `_bloodspace_usage` prints it."""
    flags = ["--help"]

    def take_flag(m):
        flag, no, placeholder, many = m.groups()
        if no:
            flag += "=no?"
        elif placeholder:
            flag += "=" + value(client, (command, flag), placeholder, many)
        if flag not in flags:
            flags.append(flag)
        return ""

    text = text.replace("[-h|--help]", "").replace("[--]", "").replace("[+|-]", "")
    text = re.sub(r"(--[a-z][a-z-]*)(?: (?:(\[no\])|<([a-z-]+)>(\.\.\.)?))?", take_flag, text)
    # What is left of groups that had only flags.
    while (shorter := re.sub(r"\[[| ]*\]|\([| ]*\)", "", text)) != text:
        text = shorter
    args = []
    for word in text.split():
        placeholder = re.fullmatch(r"[\[(]?<([a-z-]+)>\)?(\.\.\.)?\]?", word)
        if placeholder:
            args.append(value(client, (command,), *placeholder.groups()))
        else:
            assert re.fullmatch(r"\([a-z|-]+\)|[a-z-]+|~?=", word), f"{command}: can't read '{word}'"
            args.append(word.strip("()"))
    return f"{' '.join(flags)} : {' '.join(args)}"


def forms(client, command):
    usage = " ".join(client.run(command, "--help").split())
    assert usage.startswith("USAGE: "), usage
    lines = re.split(r" OR: ", usage[len("USAGE: "):])
    assert all(line.split()[0] == command for line in lines), usage
    return [form(client, command, line[len(command):]) for line in lines]


def tables(client):
    commands = client.commands()
    names = "\n".join(f"{name}\t{summary}" for name, summary in commands)
    names += "\n--help\tPrint help\n--version\tPrint the versions of the client and the server"
    cases = []
    for name, _ in commands:
        lines = forms(client, name)
        assert "'" not in "".join(lines), lines
        cases.append(f"    {name}) printf '%s\\n' " + " \\\n      ".join(f"'{line}'" for line in lines) + " ;;")
    return names, "\n".join(cases)


def main():
    client, out = Client(sys.argv[1]), Path(sys.argv[2])
    names, usage = tables(client)
    code = (HERE / "candidates.sh").read_text().replace("@COMMANDS@", names).replace("@USAGE@", usage)
    in_quotes = code.replace("\\", "\\\\").replace("'", "\\'")
    for template, target, text in (
        ("zsh.sh", "zsh/_bloodspace", code),
        ("bash.sh", "bash/bloodspace", code),
        ("fish.fish", "fish/bloodspace.fish", in_quotes),
    ):
        file = out / target
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text((HERE / template).read_text().replace("@CANDIDATES@", text))


if __name__ == "__main__":
    main()
