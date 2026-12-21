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
- Dots: "..." or "…" in player words ("Buying..." too), or a "..." string
  set in code. Text wraps or grows; it is never cut short.
- Labels: player words that end in ":" and run six words or fewer are a
  label, written in Title Case ("Sell Price:", "Keep on This Character:").
  Words with a value in them (%s, a comma, brackets) and chat lines that
  lead into a list are left alone.
- Check boxes on Settings pages: Settings use switches
  (Widgets.CreateSwitch), never Widgets.CreateCheckbox or a "CheckButton".
- Sounds: a PlaySound or PlaySoundFile call asks ns.Muted() on its line,
  earlier in the same function or on the next two lines (`local play =
  rawget(_G, "PlaySound")` then the check), or goes through ns.PlaySound /
  ns.PlaySoundFile ("Mute All Sounds").
- Translations: a new L["..."] key (one the code did not use before this change)
  needs a line in every Locale/xxXX.lua (tools/check_locale.py --new).

Names in pull requests are checked by tools/check_pr_text.py on GitHub.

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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import check_locale  # noqa: E402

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

# Cut text: three dots or the one-letter ellipsis.
DOTS = re.compile(r"\.\.\.|…")
DOTS_STRING = re.compile(r"[\"'](?:\.\.\.|…)[\"']")

# Small words that stay lower case inside a Title Case label.
SMALL_WORDS = {
    "a", "an", "the", "and", "but", "or", "nor", "for", "so", "yet", "as",
    "at", "by", "in", "of", "off", "on", "per", "to", "up", "via", "vs",
    "from", "into", "with", "over",
}
LABEL_MAX_WORDS = 6
# Chat lines lead into a list ("your goals:"); they are not labels.
CHAT = re.compile(r"(?<![\w.])(?:ns\.Print\w*|Print\w*|Say|print)\s*\(")

# Settings pages use switches. A page is a file with Settings in its name
# or one that ends in Page.lua (Equipment's WeightsPage, CharactersPage).
CHECKBOX = re.compile(r'CreateCheckbox\s*\(|["\']CheckButton["\']')

# A sound played straight through the game, not through ns.PlaySound.
SOUND_CALL = re.compile(
    r'(?<![.:\w])PlaySound(?:File)?\s*\('
    r'|pcall\s*\(\s*(?:_G\.)?PlaySound(?:File)?\s*[,)]'
    r'|rawget\s*\(\s*_G\s*,\s*["\']PlaySound'
)
SOUND_LOOK_BACK = 60
SOUND_LOOK_AHEAD = 2
FUNCTION_START = re.compile(r"^\s*(?:local\s+)?function\b|=\s*function\s*\(")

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


def code_part(line):
    """The line up to a trailing -- comment, strings kept whole."""
    quote, i = None, 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == quote:
                quote = None
        elif c in "\"'":
            quote = c
        elif line.startswith("--", i):
            return line[:i]
        i += 1
    return line


def title_case_slip(text):
    """The first word of a short label that is not in Title Case, or None."""
    words = text.rstrip()[:-1].split()
    if not words or len(words) > LABEL_MAX_WORDS:
        return None
    if "," in text or "(" in text or "%" in text:
        return None
    for i, word in enumerate(words):
        letters = re.sub(r"^[^A-Za-z]+", "", word)
        if not letters or "%" in word or "|" in word or "\\" in word:
            continue
        first = letters[0]
        if first.isupper():
            continue
        if letters.lower() in SMALL_WORDS and 0 < i < len(words) - 1:
            continue
        return word
    return None


def settings_page(path):
    name = path.replace("\\", "/").rsplit("/", 1)[-1]
    return "Settings" in name or name.endswith("Page.lua")


def sound_unmuted(line, before, after=()):
    """True when the line plays a sound that never asks ns.Muted()."""
    if not SOUND_CALL.search(line) or "Muted" in line:
        return False
    if any("Muted" in later for later in list(after)[:SOUND_LOOK_AHEAD]):
        return False
    for earlier in reversed(list(before)[-SOUND_LOOK_BACK:]):
        if "Muted" in earlier:
            return False
        if FUNCTION_START.search(earlier):
            break
    return True


def problems_in_line(line, path="UI/Main.lua", before=(), after=()):
    """The rule slips on one line of Lua, as short reasons.

    before and after hold the lines around it in its file, for the sound
    check.
    """
    if OK_MARK in line:
        return []
    found = []
    if not path.replace("\\", "/").endswith("/Theme.lua"):
        found.extend(stray_colors(line))
    if line.lstrip().startswith("--"):
        return found
    code = code_part(line)
    for match in PLAYER_TEXT.finditer(code):
        text = match.group(1)
        low = text.lower()
        if "—" in text or " -- " in text:
            found.append("em-dash in player words: %s" % text[:60])
        for word in HYPE:
            if word in low:
                found.append('hype word "%s": %s' % (word, text[:60]))
        if text.rstrip().endswith("?"):
            found.append("question to the player: %s" % text[:60])
        if DOTS.search(text):
            found.append('"..." in player words; write it whole: %s' % text[:60])
        if text.rstrip().endswith(":") and not CHAT.search(code):
            word = title_case_slip(text)
            if word:
                found.append('label not in Title Case ("%s"): %s' % (word, text[:60]))
    if DOTS_STRING.search(PLAYER_TEXT.sub("", code)):
        found.append('a "..." string cuts text short; let it wrap or grow')
    if OLD_ROWS.search(code) and not ROW_DEFINED.match(code):
        found.append("old row/rowAlt band; lists use glass and glassAlt")
    if settings_page(path) and CHECKBOX.search(code):
        found.append("check box on a Settings page; use Widgets.CreateSwitch")
    if sound_unmuted(code, before, after):
        found.append("sound that never asks ns.Muted(); use ns.PlaySound or check it first")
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


_file_cache = {}


def lines_around(path, number):
    """(lines above, lines below) line `number` of path as it stands now."""
    if path not in _file_cache:
        try:
            with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as handle:
                _file_cache[path] = handle.read().split("\n")
        except OSError:
            _file_cache[path] = []
    lines = _file_cache[path]
    start = max(0, number - 1 - SOUND_LOOK_BACK)
    return lines[start:number - 1], lines[number:number + SOUND_LOOK_AHEAD]


def main(args):
    report_only = "--all" in args
    base = None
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
        for reason in problems_in_line(text, path, *lines_around(path, number)):
            flagged += 1
            print("%s:%d: %s" % (path, number, reason))
    if base is not None:
        for key, where, lacking in check_locale.new_keys_missing(ROOT, base):
            flagged += 1
            print('%s: new words with no line in %s: L["%s"]' % (where, ", ".join(lacking), key[:60]))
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
