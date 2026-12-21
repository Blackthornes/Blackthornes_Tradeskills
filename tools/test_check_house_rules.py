"""The house rules check flags what it should and lets the rest through.

    python tools/test_check_house_rules.py

The same file lives in all five addons.
"""

import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import check_house_rules as rules  # noqa: E402


def flags(line):
    return rules.problems_in_line(line)


def _git(folder, *args):
    subprocess.run(["git", *args], cwd=folder, check=True, capture_output=True)


def translated_lines():
    """A new key needs a line in every language; an old key missing one does not."""
    if not shutil.which("git"):
        print("skip: no git for the translation check")
        return 0
    bad = 0
    here = os.path.dirname(os.path.abspath(__file__))
    with tempfile.TemporaryDirectory() as root:
        os.makedirs(os.path.join(root, "tools"))
        os.makedirs(os.path.join(root, "UI"))
        os.makedirs(os.path.join(root, "Locale"))
        for name in ("check_house_rules.py", "check_locale.py"):
            shutil.copy(os.path.join(here, name), os.path.join(root, "tools", name))

        def write(path, text):
            with open(os.path.join(root, path), "w", encoding="utf-8") as handle:
                handle.write(text)

        write("UI/Main.lua", 'a:SetText(L["Old Words"])\n')
        write("Locale/deDE.lua", 'L["Other"] = "Andere"\n')
        write("Locale/frFR.lua", 'L["Other"] = "Autre"\n')
        _git(root, "init", "-q", "-b", "main")
        _git(root, "-c", "user.name=t", "-c", "user.email=t@t", "add", ".")
        _git(root, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base")
        _git(root, "branch", "base")
        sys.path.insert(0, os.path.join(root, "tools"))
        try:
            import importlib
            import check_locale as fresh
            fresh = importlib.reload(fresh)

            def missing():
                return [key for key, _, _ in fresh.new_keys_missing(root, "base")]

            # An old key, missing before, written again on a new line: fine.
            write("UI/Main.lua", 'a:SetText(L["Old Words"])\nb:SetText(L["Old Words"])\n')
            if missing():
                bad += 1
                print("FAIL: an old key with no translation was flagged")
            # A new key with no translation: flagged, by both tools.
            write("UI/Main.lua", 'a:SetText(L["Old Words"])\nb:SetText(L.Format("New %s", x))\n')
            if missing() != ["New %s"]:
                bad += 1
                print("FAIL: a new key with no translation was not flagged: %r" % missing())
            with contextlib.redirect_stdout(io.StringIO()):
                if fresh.main(["--new", "--base", "base"]) != 1:
                    bad += 1
                    print("FAIL: check_locale.py --new should fail on a new key")
            # Marked on purpose: let through.
            write("UI/Main.lua", 'b:SetText(L["New %s"]) -- house-ok\n')
            if missing():
                bad += 1
                print("FAIL: a house-ok line was flagged")
            # Only in German: still flagged, and French is named.
            write("UI/Main.lua", 'b:SetText(L.Format("New %s", x))\n')
            write("Locale/deDE.lua", 'L["New %s"] = "Neu %s"\n')
            lacking = [files for _, _, files in fresh.new_keys_missing(root, "base")]
            if lacking != [["Locale/frFR.lua"]]:
                bad += 1
                print("FAIL: a new key with only a German line should name frFR: %r" % lacking)
            # In every language: fine.
            write("Locale/frFR.lua", 'L["New %s"] = "Nouveau %s"\n')
            if missing():
                bad += 1
                print("FAIL: a new key in every language was flagged")
            with contextlib.redirect_stdout(io.StringIO()):
                if fresh.main(["--new", "--base", "base"]) != 0:
                    bad += 1
                    print("FAIL: check_locale.py --new should pass")
            # Keys in comments and in tools/ are not player words.
            write("tools/x.lua", 'print(L["Tool Words"])\n')
            write("UI/Main.lua", 'b:SetText(L.Format("New %s", x)) -- L["Note"]\n')
            if missing():
                bad += 1
                print("FAIL: a key in a comment or tools/ was flagged")
            # No base to compare with: nothing checked, passes.
            with contextlib.redirect_stdout(io.StringIO()):
                if fresh.main(["--new", "--base", "nowhere"]) != 0:
                    bad += 1
                    print("FAIL: no base should pass")
        finally:
            sys.path.remove(os.path.join(root, "tools"))
            sys.modules.pop("check_locale", None)
            import check_locale  # noqa: F401  the real one again
    return bad


def main():
    cases = [
        ('label:SetText(L["Sell this now"])', 0),
        ('label:SetText(L["Sell this now — fast"])', 1),
        ('label:SetText(L["Sell this now -- fast"])', 1),
        ('label:SetText(L["Farm seamlessly"])', 1),
        ('label:SetText(L["Now you can sell it"])', 1),
        ('label:SetText(L["Want to sell it?"])', 1),
        ('chat(L.Format("Sold %s?", name))', 1),
        ('chat(L.Format("Sold %s.", name))', 0),
        ('label:SetText(L["Want to sell it?"]) -- house-ok', 0),
        ('local q = "Ready?" -- not player words through L', 0),
        ('row:SetColor(C.rowAlt)', 1),
        ('row:SetColor(Theme.Color("rowAlt"))', 1),
        ('row:SetColor(Theme.Color("row"))', 1),
        ('row:SetColor(C.glassAlt)', 0),
        ('local row = rows[i]', 0),
        ('local rowAltered = 1', 0),
        ('    rowAlt      = { 0.125, 0.125, 0.133 },', 0),
        # Stray colors belong in Theme.lua.
        ('tex:SetColorTexture(0.12, 0.08, 0.03)', 1),
        ('fs:SetTextColor(.9, .8, .1, 1)', 1),
        ('icon:SetVertexColor(0.61, 0.45, 0.15)', 1),
        ('frame:SetBackdropColor(0.1, 0.1, 0.1, 0.9)', 1),
        ('frame:SetBackdropBorderColor(0.3, 0.2, 0.1)', 1),
        ('bar:SetStatusBarColor(0.2, 0.6, 0.3)', 1),
        ('local c = CreateColor(0.2, 0.6, 0.3, 1)', 1),
        ('fs:SetText("|cff857c68" .. name .. "|r")', 1),
        ('local hex = "#4FD18B"', 1),
        ('tex:SetColorTexture(0.12, 0.08, 0.03) -- house-ok', 0),
        ('-- tex:SetColorTexture(0.12, 0.08, 0.03)', 0),
        ('tex:SetColorTexture(Theme.Color("glass"))', 0),
        ('tex:SetColorTexture(r, g, b, 0.5)', 0),
        ('tex:SetColorTexture(1, 1, 1, 0.4)', 0),
        ('tex:SetColorTexture(0, 0, 0, 0.6)', 0),
        ('fs:SetTextColor(1, 0.82, 0)', 0),
        ('fs:SetTextColor(0.12, 1, 0)', 0),
        ('fs:SetText("|cffffd700" .. gold .. "|r")', 0),
        ('fs:SetText("|cFFA335EE" .. name .. "|r")', 0),
        # Dots: text is written whole, never cut with "...".
        ('btn:SetText(L["Buying..."])', 1),
        ('chat(L.Format("checking %s…", name))', 1),
        ('fs:SetText(name:sub(1, 12) .. "...")', 1),
        ("fs:SetText('…')", 1),
        ('btn:SetText(L["Buying"])', 0),
        ('local function f(...) return select("#", ...) end', 0),
        ('fs:SetText(L["Buy"]) -- never "..."', 0),
        ('-- a long name wraps, never "..."', 0),
        # Labels: short words ending in ":" are Title Case.
        ('label:SetText(L["Sell Price:"])', 0),
        ('label:SetText(L["Keep on This Character:"])', 0),
        ('label:SetText(L["Sell price:"])', 1),
        ('label:SetText(L["gold edge:"])', 1),
        ('label:SetText(L["Use TomTom:"])', 0),
        ('label:SetText(L["Show On:"])', 0),
        ('label:SetText(L["Show on:"])', 1),
        ('label:SetText(L["Sell these items before you leave town today:"])', 0),
        ('tip:AddLine(L.Format("Buy %d materials for %s:", n, cost))', 0),
        ('ns.Print(L["your goals:"])', 0),
        ('label:SetText(L["Sell price"])', 0),
        ('label:SetText(L["Sell price:"]) -- house-ok', 0),
    ]
    page_cases = [
        # Settings use switches, never check boxes.
        ("UI/Settings.lua", 'local box = Widgets.CreateCheckbox(page, L["Show It:"])', 1),
        ("UI/SettingsPages.lua", 'local b = CreateFrame("CheckButton", nil, page)', 1),
        ("UI/Tab_Settings.lua", 'local box = Widgets.CreateCheckbox(page, L["Show It:"])', 1),
        ("UI/WeightsPage.lua", 'local box = Widgets.CreateCheckbox(page, L["Show It:"])', 1),
        ("UI/Settings.lua", 'local sw = Widgets.CreateSwitch(page, L["Show It:"])', 0),
        ("UI/Rankings.lua", 'local box = Widgets.CreateCheckbox(bar, L["My Data Only:"])', 0),
        ("UI/Settings.lua", '-- no Widgets.CreateCheckbox here', 0),
    ]
    sound_cases = [
        # A sound asks ns.Muted() first, or goes through ns.PlaySound.
        ([], 'pcall(PlaySound, 888, "Master")', [], 1),
        ([], 'PlaySoundFile(path, "Master")', [], 1),
        ([], '_G.PlaySound(888)', [], 0),
        ([], 'local play = rawget(_G, "PlaySound")', [], 1),
        ([], 'local play = rawget(_G, "PlaySound")',
         ['if type(play) == "function" and not (ns.Muted and ns.Muted()) then pcall(play, 1) end'], 0),
        ([], 'if not ns.Muted() then pcall(PlaySound, 888) end', [], 0),
        (['function X:Ping()', '    if ns.Muted and ns.Muted() then return end', '    local kit = 888'],
         '    pcall(PlaySound, kit, "Master")', [], 0),
        (['function X:Mute()', '    if ns.Muted() then return end', 'end', 'function X:Ping()'],
         '    pcall(PlaySound, 888, "Master")', [], 1),
        ([], 'ns.PlaySound(888, "Master")', [], 0),
        ([], 'pcall(ns.PlaySound or PlaySound, 888, "Master")', [], 0),
        ([], 'if type(PlaySound) ~= "function" then return end', [], 0),
        ([], 'pcall(PlaySound, 888) -- house-ok', [], 0),
    ]
    bad = 0
    for line, want in cases:
        got = len(flags(line))
        if got != want:
            bad += 1
            print("FAIL: %r flagged %d, wanted %d" % (line, got, want))
    for path, line, want in page_cases:
        got = len(rules.problems_in_line(line, path))
        if got != want:
            bad += 1
            print("FAIL: %s %r flagged %d, wanted %d" % (path, line, got, want))
    for before, line, after, want in sound_cases:
        got = len(rules.problems_in_line(line, "Logic/X.lua", before, after))
        if got != want:
            bad += 1
            print("FAIL: sound %r flagged %d, wanted %d" % (line, got, want))
    bad += translated_lines()
    for path, want in [
        ("UI/Main.lua", True),
        ("Locale/deDE.lua", False),
        ("Data/Items.lua", False),
        ("tools/test_x.lua", False),
        ("UI/Main.xml", False),
    ]:
        if rules.checked_path(path) != want:
            bad += 1
            print("FAIL: checked_path(%r) should be %s" % (path, want))
    # Theme.lua names the colors, so its numbers are never flagged.
    if rules.problems_in_line("tex:SetColorTexture(0.12, 0.08, 0.03)", "UI/Theme.lua"):
        bad += 1
        print("FAIL: a color in UI/Theme.lua was flagged")
    # --all is a report of older lines and never fails.
    with contextlib.redirect_stdout(io.StringIO()):
        report = rules.main(["--all"])
    if report != 0:
        bad += 1
        print("FAIL: --all should report without failing")
    if bad:
        print("%d house rules checks failed" % bad)
        return 1
    print("house rules check: all %d cases pass"
          % (len(cases) + len(page_cases) + len(sound_cases) + 12))
    return 0


if __name__ == "__main__":
    sys.exit(main())
