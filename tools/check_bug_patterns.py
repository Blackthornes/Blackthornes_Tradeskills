"""Stop bugs we already fixed from coming back.

Each entry in PATTERNS is a shape of code that once broke the game for
players. The check reads every .lua file the addon ships and fails when one
of those shapes is back. It is the same file in all six addons; keep it the
same.

When a fix's cause is a shape that could be written again, add it here in
the fix's PR: an id, what goes wrong in plain words, the fix that found it,
a line that must be flagged (bad) and a line that must not (good).
tools/test_check_bug_patterns.py runs every entry's two lines.

A line the check gets wrong can carry `-- bug-pattern-ok: <id>` with the
reason, so the next reader sees why it is safe.

    python tools/check_bug_patterns.py          checks the addon, quiet when clean
    python tools/check_bug_patterns.py FILE...  checks only these files
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Folders that are not shipped code, or are written by a tool.
SKIP_DIRS = ("tools/", "Data/", "Locale/", "Libs/", "libs/", ".github/", "Docs/", "docs/")

WAIVER = re.compile(r"--\s*bug-pattern-ok:\s*([\w-]+)")


def split_args(text, start):
    """Top-level arguments of the call whose "(" is at text[start].

    Returns None when the call does not close on this line.
    """
    depth, args, current, i, quote = 0, [], [], start, None
    while i < len(text):
        ch = text[i]
        if quote:
            current.append(ch)
            if ch == "\\":
                current.append(text[i + 1:i + 2])
                i += 2
                continue
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
            current.append(ch)
        elif ch in "([{":
            depth += 1
            if depth > 1:
                current.append(ch)
        elif ch in ")]}":
            depth -= 1
            if depth == 0:
                args.append("".join(current).strip())
                return args
            current.append(ch)
        elif ch == "," and depth == 1:
            args.append("".join(current).strip())
            current = []
        else:
            current.append(ch)
        i += 1
    return None


def calls(code, name_regex):
    """Yield the argument lists of every call to a name matching name_regex."""
    for m in re.finditer(name_regex + r"\s*\(", code):
        args = split_args(code, m.end() - 1)
        if args is not None:
            yield args


MANY_VALUES = re.compile(r"^(select\s*\(|(string\.)?(gsub|find)\s*\(|[\w.\]\[\"']+\s*:\s*(gsub|find)\s*\()")


def tonumber_many(code):
    # tonumber(x, base): every value after the first becomes the base.
    for args in calls(code, r"(?<![\w.:])tonumber"):
        if len(args) == 1 and MANY_VALUES.match(args[0]) and args[0].endswith(")"):
            return True
    return False


def insert_gsub(code):
    # table.insert(t, s:gsub(...)) passes the count too, so it becomes
    # insert(t, position, count) or raises.
    for args in calls(code, r"(?<![\w.:])(table\.insert|tinsert)"):
        if len(args) == 2 and re.match(r"^((string\.)?gsub\s*\(|[\w.\]\[\"']+\s*:\s*gsub\s*\()", args[1]):
            return True
    return False


def tooltip_settext(code):
    # GameTooltip:SetText(text, r, g, b, alpha, wrap): a true in the fifth
    # place is read as alpha and the line does not wrap.
    for args in calls(code, r":\s*SetText"):
        if len(args) == 5 and args[4] in ("true", "false"):
            return True
    return False


GAME_FRAME = (r"(_G\.(?!Blackthornes)[A-Z]\w*|_G\[\s*[\"'](?!Blackthornes)[^\"']+[\"']\s*\]"
              r"|(?<![\w.:])(?!Blackthornes|GameTooltip|ItemRefTooltip)[A-Z]\w*(Frame|Tracker|Cluster)\d*)")

PATTERNS = [
    {
        "id": "tonumber-many-values",
        "why": "tonumber took a call that hands back more than one value; the second one became the number base and raised an error.",
        "found": "Equipment PR 644 (error at a quest giver's greeting list)",
        "test": tonumber_many,
        "bad": "local id = tonumber(select(5, Read(_G.GetAvailableQuestInfo, i)))",
        "good": "local id = tonumber((select(5, Read(_G.GetAvailableQuestInfo, i))))",
    },
    {
        "id": "insert-gsub",
        "why": "table.insert took a gsub, which also hands back its count, so the count went in as the position or the value.",
        "found": "same shape as Equipment PR 644",
        "test": insert_gsub,
        "bad": "table.insert(lines, text:gsub(\"|\", \"\"))",
        "good": "table.insert(lines, (text:gsub(\"|\", \"\")))",
    },
    {
        "id": "tooltip-settext-wrap",
        "why": "GameTooltip:SetText takes alpha before wrap; a true in fifth place errors on hover in this client.",
        "found": "Tradeskills Profit tab yield hover and Goblin Gold size grip hover (fixed twice)",
        "test": tooltip_settext,
        "bad": "GameTooltip:SetText(L[\"Drag to change the size.\"], 1, 1, 1, true)",
        "good": "GameTooltip:SetText(L[\"Drag to change the size.\"], 1, 1, 1, 1, true)",
    },
    {
        "id": "gear-set-locations",
        "why": "Asking where gear set pieces are closed the whole game on a Mac, and a pcall can't catch that.",
        "found": "Butler and Tradeskills Mac crash fix (gear set pieces)",
        "regex": r"\b(GetItemLocations|EquipmentManager_GetLocationData|EquipmentManager_UnpackLocation)\b",
        "bad": "local spots = C_EquipmentSet.GetItemLocations(setID)",
        "good": "local ids = C_EquipmentSet.GetItemIDs(setID)",
    },
    {
        "id": "emote-from-addon",
        "why": "An emote sent from addon code got the addon blocked.",
        "found": "Farmer milestone emote (ADDON BLOCKED)",
        "regex": r"[\"']EMOTE[\"']|\bDoEmote\b",
        "bad": "pcall(send, text, \"EMOTE\")",
        "good": "pcall(send, text, \"SAY\")",
    },
    {
        "id": "protected-target",
        "why": "Targeting is for the game's own buttons; calling it from addon code gets the addon blocked.",
        "found": "Farmer Zone Board click to target",
        "regex": r"(?<![\w.:])(TargetUnit|TargetByName|TargetNearest\w*|FocusUnit|AssistUnit)\s*\(",
        "bad": "TargetUnit(\"mouseover\")",
        "good": "button:SetAttribute(\"type\", \"macro\")",
    },
    {
        "id": "game-frame-call",
        "why": "Hiding, showing or moving the game's own frames from addon code taints them (Edit Mode broke).",
        "found": "Equipment quest tracker and bag button hide (Edit Mode taint)",
        "regex": GAME_FRAME + r"\s*:\s*(Hide|Show|SetShown|SetPoint|ClearAllPoints|SetParent|SetAlpha)\s*\(",
        "bad": "ObjectiveTrackerFrame:Hide()",
        "good": "BlackthornesFarmerFrame:Hide()",
    },
    {
        "id": "game-frame-write",
        "why": "Writing a field on the game's own frames taints them (chat frames broke in battlegrounds).",
        "found": "Tradeskills Hide Sale Messages chat swap (PvP taint)",
        "regex": r"(_G\.(?!Blackthornes|SlashCmdList)[A-Z]\w*|_G\[\s*[\"'](?!Blackthornes)[^\"']+[\"']\s*\])\.\w+\s*=(?!=)|\.AddMessage\s*=(?!=)",
        "bad": "frame.AddMessage = function(self, text, ...) end",
        "good": "hooksecurefunc(frame, \"AddMessage\", Note)",
    },
    {
        "id": "name-compare",
        "why": "A character is its GUID, never a name; names are the same across realms and accounts.",
        "found": "one key per character rule",
        "regex": r"UnitName\(\s*[\"']player[\"']\s*\)\s*[=~]=|[=~]=\s*UnitName\(",
        "bad": "if UnitName(\"player\") == owner then",
        "good": "if Characters:IsPlaying(owner) then",
    },
]


def strip(line, in_long):
    """Drop comments from a line. Returns (code, in_long_comment)."""
    out, i, quote = [], 0, None
    while i < len(line):
        if in_long:
            end = line.find("]]", i)
            if end < 0:
                return "".join(out), True
            i, in_long = end + 2, False
            continue
        ch = line[i]
        if quote:
            out.append(ch)
            if ch == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
            out.append(ch)
        elif line.startswith("--", i):
            if re.match(r"--\[=*\[", line[i:]):
                in_long = True
                i = line.index("[", i + 3) + 1
                continue
            break
        else:
            out.append(ch)
        i += 1
    return "".join(out), False


def hits(code, pattern):
    test = pattern.get("test")
    if test:
        return test(code)
    return re.search(pattern["regex"], code) is not None


def check_file(path, rel):
    found = []
    in_long = False
    with open(path, encoding="utf-8", errors="replace") as fh:
        for n, line in enumerate(fh, 1):
            code, in_long = strip(line, in_long)
            if not code.strip():
                continue
            waived = set(WAIVER.findall(line))
            for p in PATTERNS:
                if p["id"] not in waived and hits(code, p):
                    found.append((rel, n, p, line.strip()))
    return found


def shipped_files():
    try:
        out = subprocess.run(["git", "ls-files", "*.lua"], cwd=ROOT, capture_output=True,
                             text=True, check=True).stdout.split()
    except (OSError, subprocess.CalledProcessError):
        out = []
        for base, _, names in os.walk(ROOT):
            for name in names:
                if name.endswith(".lua"):
                    out.append(os.path.relpath(os.path.join(base, name), ROOT).replace(os.sep, "/"))
    return [f for f in out if not f.startswith(SKIP_DIRS)]


def main(argv):
    files = argv or shipped_files()
    found = []
    for rel in files:
        path = rel if os.path.isabs(rel) else os.path.join(ROOT, rel)
        found.extend(check_file(path, rel))
    for rel, n, p, line in found:
        print(f"{rel}:{n}: [{p['id']}] {p['why']}")
        print(f"    {line[:160]}")
        print(f"    First found: {p['found']}.")
    if found:
        print(f"{len(found)} line(s) bring back a bug we fixed before. Fix them, or add "
              "'-- bug-pattern-ok: <id>' with the reason if the line is safe.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
