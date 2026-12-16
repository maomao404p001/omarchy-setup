#!/usr/bin/env python3
"""Read or set [font] base-size in ~/.config/omarchy/shell.toml.

  bar_size.py get        -> prints the current size
  bar_size.py set <n>    -> writes it (10..24), prints the new size
Other lines of the file are kept as they are.
"""
import os
import re
import sys
import tempfile

PATH = os.path.expanduser("~/.config/omarchy/shell.toml")
DEFAULT, LO, HI = 12, 10, 24
KEY = re.compile(r"^\s*base-size\s*=\s*(\d+)")
SECTION = re.compile(r"^\s*\[([^\]]+)\]")


def read_lines():
    try:
        with open(PATH, encoding="utf-8") as f:
            return f.read().splitlines()
    except FileNotFoundError:
        return []


def current(lines):
    section = None
    for line in lines:
        m = SECTION.match(line)
        if m:
            section = m.group(1).strip()
            continue
        m = KEY.match(line)
        if m and section == "font":
            return int(m.group(1))
    return DEFAULT


def write(lines, size):
    out, section, done, font_end = [], None, False, None
    for line in lines:
        m = SECTION.match(line)
        if m:
            if section == "font" and not done:
                font_end = len(out)
            section = m.group(1).strip()
            out.append(line)
            continue
        if section == "font" and not done and KEY.match(line):
            out.append(f"base-size = {size}")
            done = True
            continue
        out.append(line)
    if not done:
        if section == "font":
            out.append(f"base-size = {size}")
        elif font_end is not None:
            out.insert(font_end, f"base-size = {size}")
        else:
            if out and out[-1].strip():
                out.append("")
            out += ["[font]", f"base-size = {size}"]
    os.makedirs(os.path.dirname(PATH), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(PATH), prefix=".shell.toml.")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    os.replace(tmp, PATH)


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "get":
        print(current(read_lines()))
    elif len(sys.argv) == 3 and sys.argv[1] == "set" and sys.argv[2].isdigit():
        size = max(LO, min(HI, int(sys.argv[2])))
        write(read_lines(), size)
        print(size)
    else:
        print("usage: bar_size.py get | set <n>", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
