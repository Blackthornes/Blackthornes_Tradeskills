"""Checks the translations against the words the addon shows.

Run from the repository root:

    python tools/check_locale.py

Every string a player reads is wrapped in L["..."] or L.Format("...", ...)
(Locale/Locale.lua), with the English text as the key. This lists:

  * every key the code uses that a translation file (Locale/deDE.lua, and any
    other Locale/xxXX.lua) has no line for, so it would show in English;
  * every line in a translation file whose key the code no longer uses.

It only warns: it always exits 0, so a missing line never stops a build.

    python tools/check_locale.py --new [--base REF]

fails instead, but only for new words: a key written on a line this change
adds (since origin/main, or REF) that the code did not use before and that
any translation file has no line for. Older missing lines stay warnings. A line
ending in `-- house-ok` is let through. With no git base to compare with,
it says so and passes. tools/check_house_rules.py runs the same check.
A key built at run time (L[variable]) cannot be seen here; keep keys as
literals where they are written.

The same file is meant for every Blackthornes addon: it finds the addon's
own folders, and a fix to it belongs in all of them once they have it.
"""

import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Folders that hold the addon's own Lua. Probe/ is for us and stays English;
# tools/ never ships; Locale/ holds the translations themselves.
SKIP = {"tools", "Probe", "Locale", ".git", ".github", "docs", "Libs", "libs"}

STRING = r'"((?:[^"\\\n]|\\.)*)"'
USE = re.compile(r'(?<![\w.])L(?:\[\s*' + STRING + r'\s*\]|\.Format\(\s*' + STRING + r')')
LINE = re.compile(r'^\s*L\[\s*' + STRING + r'\s*\]\s*=', re.M)


def strip_comments(text):
    """The Lua with its comments blanked out, strings kept."""
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c in "\"'":
            j = i + 1
            while j < n and text[j] != c and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            out.append(text[i:j + 1])
            i = j + 1
        elif text.startswith("--[[", i) or text.startswith("--[==[", i):
            close = "]]" if text.startswith("--[[", i) else "]==]"
            j = text.find(close, i)
            j = n if j < 0 else j + len(close)
            out.append("\n" * text.count("\n", i, j))
            i = j
        elif text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def lua_files(root):
    for folder, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP)
        for name in sorted(files):
            if name.endswith(".lua"):
                yield os.path.join(folder, name)


def used_keys(root):
    """{ key: [where it is used] } across the addon's Lua."""
    keys = {}
    for path in lua_files(root):
        with open(path, encoding="utf-8") as handle:
            text = strip_comments(handle.read())
        for number, line in enumerate(text.split("\n"), 1):
            for match in USE.finditer(line):
                key = match.group(1) if match.group(1) is not None else match.group(2)
                where = "%s:%d" % (os.path.relpath(path, root), number)
                keys.setdefault(key, []).append(where)
    return keys


def translation_files(root):
    return sorted(p for p in glob.glob(os.path.join(root, "Locale", "*.lua"))
                  if re.fullmatch(r"[a-z]{2}[A-Z]{2}\.lua", os.path.basename(p)))


def translated_keys(path):
    with open(path, encoding="utf-8") as handle:
        text = strip_comments(handle.read())
    return LINE.findall(text)


def _git(root, *args):
    return subprocess.run(["git", *args], cwd=root, capture_output=True,
                          text=True, encoding="utf-8", errors="replace", check=False)


def _own_lua(path):
    parts = path.replace("\\", "/").split("/")
    return path.endswith(".lua") and not any(p in SKIP for p in parts[:-1])


def _keys_on(line):
    for match in USE.finditer(strip_comments(line)):
        yield match.group(1) if match.group(1) is not None else match.group(2)


def added_lines(root, base):
    """[(path, line number, text)] for every Lua line added since the merge
    base with `base`, or None when there is nothing to compare with."""
    merge_base = _git(root, "merge-base", base, "HEAD")
    if merge_base.returncode != 0:
        return None
    diff = _git(root, "diff", "--unified=0", "--no-color", merge_base.stdout.strip(), "--", "*.lua")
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


def new_keys_missing(root, base="origin/main"):
    """[(key, "path:line", [files])] for keys new since base that a
    translation file has no line for, with the files that lack it.

    A key is new when a line this change adds writes it and the code at the
    merge base never did. Empty when there is no base or no translation.
    """
    translations = translation_files(root)
    if not translations:
        return []
    added = [(key, "%s:%d" % (path, number))
             for path, number, text in added_lines(root, base) or []
             if _own_lua(path) and "-- house-ok" not in text
             for key in _keys_on(text)]
    if not added:
        return []
    old = set()
    mb = _git(root, "merge-base", base, "HEAD").stdout.strip()
    grep = _git(root, "grep", "-I", "-E", r"L(\[|\.Format)", mb, "--", "*.lua")
    for raw in grep.stdout.splitlines():
        parts = raw.split(":", 2)
        if len(parts) == 3 and _own_lua(parts[1]):
            old.update(_keys_on(parts[2]))
    have = {"Locale/" + os.path.basename(path): set(translated_keys(path))
            for path in translations}
    out, seen = [], set()
    for key, where in added:
        if key in old or key in seen:
            continue
        seen.add(key)
        lacking = [name for name, keys in have.items() if key not in keys]
        if lacking:
            out.append((key, where, lacking))
    return out


def main(argv):
    if "--new" in argv:
        base = argv[argv.index("--base") + 1] if "--base" in argv else "origin/main"
        if _git(ROOT, "merge-base", base, "HEAD").returncode != 0:
            print("Translations: no %s to compare with, nothing checked." % base)
            return 0
        missing = new_keys_missing(ROOT, base)
        for key, where, lacking in missing:
            print('%s: new words with no line in %s: L["%s"]' % (where, ", ".join(lacking), key))
        if missing:
            print("Translations: %d new key(s) need a line in every language." % len(missing))
            return 1
        print("Translations: every new key has a line in every language.")
        return 0
    root = argv[0] if argv else ROOT
    keys = used_keys(root)
    files = translation_files(root)
    print("%d keys in the code" % len(keys))
    if not files:
        print("warning: no translation files in Locale/")
        return 0
    for path in files:
        name = os.path.relpath(path, root)
        lines = translated_keys(path)
        have = set(lines)
        missing = sorted(k for k in keys if k not in have)
        unused = sorted(k for k in have if k not in keys)
        twice = sorted({k for k in lines if lines.count(k) > 1})
        print("%s: %d lines, %d missing, %d unused" % (name, len(have), len(missing), len(unused)))
        for key in missing:
            print('  warning: missing in %s: L["%s"]  (%s)' % (name, key, keys[key][0]))
        for key in unused:
            print('  warning: unused in %s: L["%s"]' % (name, key))
        for key in twice:
            print('  warning: twice in %s: L["%s"]' % (name, key))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
