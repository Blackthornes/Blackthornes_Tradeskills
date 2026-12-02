"""Catch house rule slips in the lines a change adds, before a PR opens.

    python tools/check_house_rules.py              lines added since origin/main
    python tools/check_house_rules.py --base REF   lines added since REF
    python tools/check_house_rules.py --all        every line, as a report that
                                                   never fails (older lines may
                                                   still break a rule)

What it looks at:

- Player words: the English text inside L["..."] and L.Format("...") in the
  addon's .lua files. It flags em-dashes, hype words and questions to the
  reader ("Writing for players" under "Standing rules in full" in
  Docs/claude-notes.md).
- List colors: the old `row` and `rowAlt` bands, which every list replaced
  with dark glass ("Every list is dark glass").
- Stray colors: color numbers written outside UI/Theme.lua. A call such as
  SetColorTexture, SetTextColor, SetVertexColor or SetBackdropColor given
  three plain numbers, or a "|cffRRGGBB" or "#RRGGBB" color in a string, is
  flagged; take the color from a Theme key instead. Colors the game itself
  sets are let through (STOCK_COLORS: white, black, the item quality colors,
  the gold, silver and copper coin colors and the game's yellow).

A line that must break a rule on purpose (a slash command's "?" help word, a
quote of the game's own text) ends with the comment `-- house-ok` and is
skipped. Locale files, Data/, Libs/ and tools/ are never checked: the English
is the key, so the translations follow the English.

Exit code 1 when anything is flagged, 0 otherwise. With no git base to compare
against (a shallow checkout), it says so and passes.

The same file lives in all five addons; a fix belongs in all.
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SKIP_DIRS = ("Locale/", "Data/", "Libs/", "libs/", "tools/", ".github/", "Docs/")

PLAYER_TEXT = re.compile(r'L(?:\.Format\s*\(\s*|\s*\[\s*)"((?:[^"\\]|\\.)*)"')

HYPE = (
    "seamless", "effortless", "now you can", "powerful", "game-changer",
    "game changer", "supercharge", "cutting-edge", "cutting edge",
    "revolutionary", "unleash", "elevate your", "at a glance of",
    "streamline", "robust",
)

OLD_ROWS = re.compile(r'(?<![A-Za-z_])(?:rowAlt|C\.row)(?![A-Za-z_])|["\']row["\']\s*[,)\]]')

# The theme itself still names the old colors; defining them is fine.
ROW_DEFINED = re.compile(r"\s*(?:C\.)?(?:row|rowAlt)\s*=")

OK_MARK = "-- house-ok"

# Stray colors. Theme.lua is where colors are named, so it is never checked.
COLOR_CALLS = (
    "SetColorTexture", "SetTextColor", "SetVertexColor", "SetBackdropColor",
    "SetBackdropBorderColor", "SetStatusBarColor", "SetShadowColor",
    "CreateColor",
)
NUMBER = r"(\d*\.?\d+)"
COLOR_CALL = re.compile(
    r"(?<![A-Za-z_])(%s)\s*\(\s*%s\s*,\s*%s\s*,\s*%s"
    % ("|".join(COLOR_CALLS), NUMBER, NUMBER, NUMBER)
)
HEX_COLOR = re.compile(r"\|c[0-9a-fA-F]{2}([0-9a-fA-F]{6})|[\"']#([0-9a-fA-F]{6})[\"']")

# Colors the game sets, not the house: white, black, item quality colors
# (poor to heirloom), the coin colors and the game's own yellow text.
STOCK_COLORS = (
    "ffffff", "000000",
    "9d9d9d", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff",
    "ffd700", "c7c7cf", "eda55f",
    "ffd100",
)


def _hex_to_rgb(hexcode):
    return tuple(int(hexcode[i:i + 2], 16) / 255 for i in (0, 2, 4))


STOCK_RGB = [_hex_to_rgb(h) for h in STOCK_COLORS] + [
    (0.62, 0.62, 0.62), (0.12, 1, 0), (0, 0.44, 0.87), (0.64, 0.21, 0.93),
    (1, 0.5, 0), (1, 0.82, 0),
]


def stock_rgb(rgb):
    return any(all(abs(a - b) <= 0.011 for a, b in zip(rgb, known)) for known in STOCK_RGB)


def stray_colors(line):
    """Color numbers on one line that belong in Theme.lua, as short reasons."""
    if line.lstrip().startswith("--"):
        return []
    found = []
    for match in COLOR_CALL.finditer(line):
        rgb = tuple(float(match.group(i)) for i in (2, 3, 4))
        if not stock_rgb(rgb):
            found.append("color numbers in %s(%s, %s, %s); use a Theme key"
                         % (match.group(1), match.group(2), match.group(3), match.group(4)))
    for match in HEX_COLOR.finditer(line):
        hexcode = (match.group(1) or match.group(2)).lower()
        if hexcode not in STOCK_COLORS:
            found.append("color %s in a string; use a Theme key" % hexcode)
    return found


def problems_in_line(line, path="UI/Main.lua"):
    """The rule slips on one line of Lua, as short reasons."""
    if OK_MARK in line:
        return []
    found = []
    if not path.replace("\\", "/").endswith("/Theme.lua"):
        found.extend(stray_colors(line))
    for match in PLAYER_TEXT.finditer(line):
        text = match.group(1)
        low = text.lower()
        if "—" in text or " -- " in text:
            found.append("em-dash in player words: %s" % text[:60])
        for word in HYPE:
            if word in low:
                found.append('hype word "%s": %s' % (word, text[:60]))
        if text.rstrip().endswith("?"):
            found.append("question to the player: %s" % text[:60])
    if OLD_ROWS.search(line) and not ROW_DEFINED.match(line):
        found.append("old row/rowAlt band; lists use glass and glassAlt")
    return found


def checked_path(path):
    path = path.replace("\\", "/")
    return path.endswith(".lua") and not path.startswith(SKIP_DIRS)


def git(*args):
    return subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )


def added_lines(base):
    """(path, line number, text) for every line added since base, or None."""
    merge_base = git("merge-base", base, "HEAD")
    if merge_base.returncode != 0:
        return None
    diff = git("diff", "--unified=0", "--no-color", merge_base.stdout.strip(), "--", "*.lua")
    if diff.returncode != 0:
        return None
    out, path, number = [], None, 0
    for raw in diff.stdout.splitlines():
        if raw.startswith("+++ "):
            path = raw[6:] if raw.startswith("+++ b/") else None
        elif raw.startswith("@@"):
            hunk = re.search(r"\+(\d+)", raw)
            number = int(hunk.group(1)) if hunk else 0
        elif raw.startswith("+") and path:
            out.append((path, number, raw[1:]))
            number += 1
    return out


def every_line():
    out = []
    for folder, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for name in files:
            full = os.path.join(folder, name)
            rel = os.path.relpath(full, ROOT).replace("\\", "/")
            if not checked_path(rel):
                continue
            with open(full, encoding="utf-8", errors="replace") as handle:
                for number, text in enumerate(handle, 1):
                    out.append((rel, number, text.rstrip("\n")))
    return out


def main(args):
    report_only = "--all" in args
    if report_only:
        lines = every_line()
    else:
        base = args[args.index("--base") + 1] if "--base" in args else "origin/main"
        lines = added_lines(base)
        if lines is None:
            print("House rules: no %s to compare with, nothing checked." % base)
            return 0
    flagged = 0
    for path, number, text in lines:
        if not checked_path(path):
            continue
        for reason in problems_in_line(text, path):
            flagged += 1
            print("%s:%d: %s" % (path, number, reason))
    if flagged and report_only:
        print("House rules: %d found in every line (a report; it does not fail)." % flagged)
        return 0
    if flagged:
        print("House rules: %d to fix (or mark the line %s if it is on purpose)." % (flagged, OK_MARK))
        return 1
    print("House rules: clean.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
