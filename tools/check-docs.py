#!/usr/bin/python3 -I
"""Checks that the files, functions and links that the developer documents name exist.

Usage: tools/check-docs.py [--self-test] [DOCUMENT]...   (default: the documents in DOCUMENTS)

It reads the text in backticks, code blocks and links:
- a path such as `wm/tree.blood` has to exist
- a name such as `World.refresh`, `bs_core` or `run_core` has to be defined in the sources
- a name of macOS such as `NSStatusItem` has to be used in the packages that talk to macOS
- a name followed by "in" or a parenthesis and a path has to be defined in that file. The same holds
  for the names and paths in one table row or one line of a code block
- a link needs its file and its heading. This one holds for every document in docs/

docs/SWITCHING.md also needs one row for each deliberate difference in docs/CONFORMANCE.md. They are
matched by the number of rows that name the same file of ours, without line numbers.
"""
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCUMENTS = ["README.md", "docs/ARCHITECTURE.md", "docs/DESIGN.md", "docs/BEHAVIOR.md", "docs/SWITCHING.md"]

FILE_NAME = r"[\w.-]+\.(?:blood|m|h|sh|py|md|plist|lock)"
PATH = re.compile(rf"(?![~/$])(?:[\w.*-]+/)+[\w.*-]*|{FILE_NAME}")
PATH_IN_TEXT = re.compile(rf"(?<![\w/~$.-])(?:[\w-]+/)+{FILE_NAME}\b")
NAME = re.compile(r"\.?_?[A-Za-z]\w*(?:\.\w+)*(?:\(\))?")
NAME_IN_CODE_BLOCK = re.compile(r"\bbs_\w+|\b(?:[a-z_]+\.)?[A-Z]\w+\.[a-z]\w*")
SPAN = re.compile(r"`([^`]+)`")
LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
# Names of macOS. They only have to appear in the code of the packages that talk to it.
APPLE = re.compile(r"_?(?:NS|CF|AX|CG|SM|IO|kAX)[A-Z]\w+|application[A-Z]\w+|Register\w+")
MACOS_PACKAGES = ("mac/", "app/", "login_item/")

MODIFIERS = r"(?:(?:pub|priv|shareable|linear|extern) )*"
DEFINITION = re.compile(rf"^(\s*){MODIFIERS}(fn|struct|enum|service|layer|bundle|const) ([\w.]+)")


def sources():
    listed = subprocess.run(
        ["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, capture_output=True, text=True, check=True
    )
    return [f for f in listed.stdout.splitlines() if (ROOT / f).is_file()]


def members(kind, text):
    """The cases of an enum or the fields of a struct. `text` is what is between the braces."""
    text = re.sub(r"//.*", "", text)
    if kind == "enum":
        text = re.sub(r"\{[^{}]*\}|\([^()]*\)|@\S+", "", text)
        return re.findall(r"\b[A-Z]\w*", text)
    return re.findall(r"(?:^|[{,\n])\s*(?:pub |priv )?(\w+):", text)


def read_blood(path, text, define):
    # What macOS calls by its C name.
    for name in re.findall(r'^@export\("(\w+)"\)', text, re.M):
        define(name)
    lines = text.split("\n")
    package = path.split("/")[0]
    owner = None
    for i, line in enumerate(lines):
        if line.startswith("}"):
            owner = None
        found = DEFINITION.match(line)
        if not found:
            continue
        indent, kind, name = found.groups()
        if indent:
            if owner and kind == "fn":
                define(f"{owner}.{name}")
            continue
        define(name)
        define(f"{package}.{name}")
        if kind in ("fn", "const"):
            continue
        end = i
        if not line.rstrip().endswith("}"):
            owner = name
            end = next((j for j in range(i, len(lines)) if lines[j].startswith("}")), i)
        if kind in ("struct", "enum"):
            body = "\n".join(lines[i : end + 1]).split("{", 1)[-1].rsplit("}", 1)[0]
            for member in members(kind, body):
                define(f"{name}.{member}")


class Sources:
    def __init__(self, files):
        self.files = set(files)
        self.folders = {str(p) for f in files for p in Path(f).parents}
        self.names = defaultdict(set)
        self.code = {}
        for f in files:
            if not f.endswith(".blood") or f.startswith("."):
                continue
            self.code[f] = text = (ROOT / f).read_text()
            read_blood(f, text, lambda name, f=f: self.names[name].add(f))

    def has_path(self, path):
        path = path.rstrip("/")
        if "*" in path:
            pattern = re.compile(re.escape(path).replace(r"\*", "[^/]*"))
            return any(pattern.fullmatch(f) for f in self.files | self.folders)
        return path in self.files | self.folders or any(f.endswith("/" + path) for f in self.files if "/" not in path)

    def files_of(self, name):
        """Where a name is defined. A leading dot stands for any enum."""
        if name.startswith("."):
            return {f for n, files in self.names.items() if n.endswith(name) for f in files}
        if name in self.names or not name[0].isupper() or "." in name:
            return self.names.get(name, set())
        # A case of an enum, such as `Quit` of `MacEvent`.
        return self.files_of("." + name)

    def mentions(self, word, packages=("",)):
        """Whether the code of `packages` has the word outside of comments. The default is all code."""
        word = re.compile(rf"^(?:(?!\s//|^//).)*\b{re.escape(word)}\b", re.M)
        return any(word.search(t) for f, t in self.code.items() if f.startswith(packages))


def is_code_name(text):
    """Whether it can only be a name from the code, unlike a word such as `focus`."""
    return bool(re.search(r"[._A-Z]|\(\)$", text))


def problem_with_name(src, name):
    name = name.removesuffix("()")
    if src.files_of(name) or src.has_path(name) or name.endswith(".app"):
        return None
    if name.startswith(".") and any(f.endswith(name) for f in src.files):
        return None
    if APPLE.fullmatch(name):
        return None if src.mentions(name, MACOS_PACKAGES) else f"macOS's `{name}` isn't used in {', '.join(MACOS_PACKAGES)}"
    # Environment variables, keys of the config and keys in JSON. They are text in the code.
    if re.fullmatch(r"[A-Z][A-Z_]+|[a-z]+(\.[a-z]+)+|[a-z]+([A-Z][a-z]+)+", name):
        if src.mentions(name):
            return None
    return f"`{name}` isn't defined anywhere"


def headings(path):
    text = re.sub(r"^```.*?^```", "", path.read_text(), flags=re.M | re.S)
    out = set()
    for title in re.findall(r"^#+ (.+)$", text, re.M):
        title = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", title).strip().lower()
        out.add(re.sub(r"[^\w\- ]", "", title).replace(" ", "-"))
    return out


def problem_with_link(document, target):
    if re.match(r"[a-z]+:", target):
        return None
    file, _, heading = target.partition("#")
    path = (ROOT / document).parent / file if file else ROOT / document
    if not path.exists():
        return f"the link to {target} leads to no file"
    if heading and heading not in headings(path):
        return f"the link to {target} leads to no heading"
    return None


def together(src, names, paths):
    """Problems with names that should be defined in one of `paths`."""
    known = [p for p in paths if src.has_path(p) and not p.endswith("/")]
    for name in names:
        files = src.files_of(name.removesuffix("()"))
        if files and known and not any(f == p or f.endswith("/" + p) for f in files for p in known):
            yield f"`{name}` is defined in {', '.join(sorted(files))}, not in {', '.join(known)}"


def check_line(src, line, in_code_block):
    if in_code_block:
        names, paths = NAME_IN_CODE_BLOCK.findall(line), PATH_IN_TEXT.findall(line)
        pairs = [(names, paths)]
    else:
        # Files of AeroSpace.
        spans = [s for s in SPAN.findall(line) if not s.endswith(".swift")]
        paths = [s for s in spans if PATH.fullmatch(s)]
        for s in spans:
            if " " in s:
                paths += PATH_IN_TEXT.findall(s)
        names = [s for s in spans if s not in paths and NAME.fullmatch(s) and is_code_name(s)]
        if line.startswith("|"):
            pairs = [(names, paths)]
        else:
            found = re.findall(r"`([^`]+)`(?:,? in | \()`([^`]+)`", line)
            pairs = [([n], [p]) for n, p in found if n in names and p in paths]
    for path in paths:
        if not src.has_path(path):
            yield f"{path} doesn't exist"
    for name in names:
        problem = problem_with_name(src, name)
        if problem:
            yield problem
    for some_names, some_paths in pairs:
        yield from together(src, some_names, some_paths)


def check_text(src, document, text):
    in_code_block = False
    # A name and its file can be on two lines of a paragraph.
    paragraph, start = "", 0
    for number, line in enumerate(text.split("\n") + [""], 1):
        if line.lstrip().startswith("```"):
            in_code_block = not in_code_block
            line = ""
        alone = in_code_block or line.startswith("|") or not line.strip()
        if paragraph and (alone or re.match(r"\s*(?:[-*]|\d+\.) |#", line)):
            yield from ((start, p) for p in check_line(src, paragraph, False))
            paragraph = ""
        if alone:
            yield from ((number, p) for p in check_line(src, line, in_code_block))
        else:
            start = start if paragraph else number
            paragraph = f"{paragraph} {line.strip()}" if paragraph else line.strip()
        if not in_code_block:
            for problem in check_links(document, line):
                yield number, problem


def check_links(document, line):
    problems = (problem_with_link(document, target) for target in LINK.findall(line))
    return [p for p in problems if p]


def check_only_links(document, text):
    in_code_block = False
    for number, line in enumerate(text.split("\n"), 1):
        if line.lstrip().startswith("```"):
            in_code_block = not in_code_block
        elif not in_code_block:
            yield from ((number, p) for p in check_links(document, line))


def rows(text):
    for line in text.split("\n"):
        if line.startswith("|") and not re.match(r"\|[\s|:-]+$", line):
            yield [cell.strip() for cell in re.split(r"(?<!\\)\|", line)[1:-1]]


def missing_differences(conformance, switching):
    """Compares the last column of SWITCHING.md with the differences in CONFORMANCE.md."""
    wanted, there = Counter(), Counter()
    for cells in rows(conformance):
        if cells[-1].startswith("deliberate difference"):
            wanted.update({re.sub(r":\d+$", "", file) for file in SPAN.findall(cells[-2])})
    for cells in rows(switching.partition("\n## All differences")[2]):
        there.update(set(SPAN.findall(cells[-1])))
    for file in sorted(wanted.keys() | there.keys()):
        if wanted[file] != there[file]:
            yield (
                f"docs/CONFORMANCE.md has {wanted[file]} deliberate differences in {file}, "
                f"but docs/SWITCHING.md has {there[file]}. Add or remove the row"
            )


def self_test(src):
    """Every kind of mistake has to be found, and correct text has to pass."""
    row = "| `A.swift` | x | `wm/tree.blood:12` | deliberate difference: y |"
    section = "\n## All differences\n"
    cases = [
        ("a path", "See `wm/no_such_file.blood`.", "doesn't exist"),
        ("a path in a code block", "```\nwm/no_such_file.blood\n```", "doesn't exist"),
        ("a function", "`World.no_such_function` does it", "isn't defined"),
        ("an exported function in a code block", "```\nbs_no_such_function\n```", "isn't defined"),
        ("a function in another file", "`World.light_session` in `wm/tree.blood`", "is defined in wm/session.blood"),
        ("a function on the line before its file", "`World.light_session`\nin `wm/tree.blood`", "is defined in wm/session.blood"),
        ("a function in a table", "| `World.light_session` | `wm/tree.blood` |", "is defined in wm/session.blood"),
        ("a name of macOS", "`NSNoSuchClass`", "isn't used in"),
        ("a name of macOS that only another package has", "`AXSystemDialog`", "isn't used in"),
        ("a file of another language", "`mac/shim.h`", "doesn't exist"),
        ("a link", "[x](NO_SUCH_FILE.md)", "leads to no file"),
        ("a heading", "[x](CHECKS.md#no-such-heading)", "leads to no heading"),
        ("correct text", "`World.light_session` in `wm/session.blood`, `Mac.read`, `bs_core`, `NSScreen`, `focus`, [x](CHECKS.md#setup)", None),
    ]
    failed = 0
    for name, text, expected in cases:
        found = [p for _, p in check_text(src, "docs/x.md", text)]
        good = any(expected in p for p in found) if expected else not found
        if not good:
            print(f"check-docs: self-test '{name}' gave {found}")
            failed += 1
    if len(list(check_only_links("docs/x.md", "[x](NO.md)\n```\n[y](NO.md)\n```\n`no_name`"))) != 1:
        print("check-docs: self-test 'only links' failed")
        failed += 1
    if not list(missing_differences(row, section)) or list(missing_differences(row, section + "| x | `wm/tree.blood` |")):
        print("check-docs: self-test 'a missing difference' failed")
        failed += 1
    return failed


def main(args):
    src = Sources(sources())
    if args == ["--self-test"]:
        failed = self_test(src)
        print("check-docs: the self-test " + ("failed" if failed else "passed"))
        return 1 if failed else 0
    count = 0
    documents = args or DOCUMENTS
    for document in documents:
        if not (ROOT / document).is_file():
            print(f"{document}: there is no such file")
            count += 1
            continue
        for number, problem in check_text(src, document, (ROOT / document).read_text()):
            print(f"{document}:{number}: {problem}")
            count += 1
    # The names in the other documents belong to users or to AeroSpace.
    others = [] if args else sorted({f"docs/{p.name}" for p in (ROOT / "docs").glob("*.md")} - set(documents))
    for document in others:
        for number, problem in check_only_links(document, (ROOT / document).read_text()):
            print(f"{document}:{number}: {problem}")
            count += 1
    if "docs/SWITCHING.md" in documents and (ROOT / "docs/SWITCHING.md").is_file():
        texts = [(ROOT / "docs" / f).read_text() for f in ("CONFORMANCE.md", "SWITCHING.md")]
        for problem in missing_differences(*texts):
            print(problem)
            count += 1
    print(f"check-docs: {count} problems" if count else f"check-docs: ok, {len(documents)} documents, and the links of {len(others)} others")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
