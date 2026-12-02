"""The house rules check flags what it should and lets the rest through.

    python tools/test_check_house_rules.py

The same file lives in all five addons.
"""

import contextlib
import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import check_house_rules as rules  # noqa: E402


def flags(line):
    return rules.problems_in_line(line)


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
    ]
    bad = 0
    for line, want in cases:
        got = len(flags(line))
        if got != want:
            bad += 1
            print("FAIL: %r flagged %d, wanted %d" % (line, got, want))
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
    print("house rules check: all %d cases pass" % (len(cases) + 7))
    return 0


if __name__ == "__main__":
    sys.exit(main())
