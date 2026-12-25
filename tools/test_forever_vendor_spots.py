"""Checks tools/forever_vendor_spots.py: only the spots tables are read from
a save, bad rows are skipped, a save beats what is shipped, and when it was
seen is never written out.

    python tools/test_forever_vendor_spots.py
"""

import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import forever_vendor_spots as tool  # noqa: E402

SAVE = """
BlackthornesTSDB = {
  ["vendorSpots"] = {
    [340] = { ["name"] = "Kendor Kabonka", ["mapID"] = 1453, ["x"] = 70.1, ["y"] = 30.2,
      ["side"] = "A", ["at"] = 1790000000, ["items"] = { [2678] = true } },
    [341] = { ["name"] = "Bad Spot", ["mapID"] = 1453, ["x"] = 400, ["y"] = 30 },
    [342] = { ["name"] = 12, ["mapID"] = 1453, ["x"] = 1, ["y"] = 1 },
    [343] = { ["name"] = "Camp Quartermaster", ["mapID"] = 1433, ["x"] = 40.5, ["y"] = 60.25,
      ["side"] = "A", ["at"] = 1790000001, ["items"] = {},
      ["recipes"] = {
        [190001] = { ["costs"] = { { ["name"] = "Merchant's Favor", ["amount"] = 25, ["currency"] = 3001 } },
          ["faction"] = "Azeroth Commerce Authority", ["standing"] = "Honored" },
        [190002] = { ["gold"] = 5000 },
        [190004] = { ["gold"] = 900, ["off"] = 0.1 },
        [190003] = { ["gold"] = "lots", ["costs"] = { { ["name"] = 5 } } },
      } },
  },
  ["trainerSpots"] = {
    [1430] = { ["name"] = "Tomas", ["mapID"] = 1453, ["x"] = 77.5, ["y"] = 53.1, ["side"] = "A", ["at"] = 1 },
  },
  ["myPrices"] = { [2678] = 999 },
}
"""

failures = 0


def check(label, got, want):
    global failures
    ok = got == want
    failures += 0 if ok else 1
    print(f"  {'ok  ' if ok else 'FAIL'}  {label:<48} {got!r}" + ("" if ok else f", wanted {want!r}"))


with tempfile.TemporaryDirectory() as folder:
    save = os.path.join(folder, "Blackthornes_TS.lua")
    with open(save, "w", encoding="utf-8") as f:
        f.write(SAVE)
    tool.OUTPUT = os.path.join(folder, "ForeverVendorSpots.lua")
    with open(tool.OUTPUT, "w", encoding="utf-8") as f:
        f.write('local _, ns = ...\nns.FOREVER_VENDOR_SPOTS = {\n'
                '    [340] = { "Kendor Kabonka", 1453, 74.7, 36.5, "A", {} },\n'
                '    [99] = { "Old Shop", 1429, 1, 2, "", {} },\n'
                '    [98] = { "Kept Camp", 1433, 3, 4, "H", {}, { [190009] = { gold = 700 } } },\n}\n'
                'ns.FOREVER_TRAINER_SPOTS = {\n}\n')
    tool.main([save])
    with open(tool.OUTPUT, encoding="utf-8") as f:
        text = f.read()

check("the save's spot replaces the shipped one, with no recipe table when it sells none",
      '[340] = { "Kendor Kabonka", 1453, 70.1, 30.2, "A", { [2678] = true } },' in text, True)
check("a shipped spot the save lacks stays", '[99] = { "Old Shop", 1429, 1, 2, "", {} },' in text, True)
check("a spot off the map is skipped", "Bad Spot" in text, False)
check("a row with no name is skipped", "[342]" in text, False)
check("trainers are kept", '[1430] = { "Tomas", 1453, 77.5, 53.1, "A", {} },' in text, True)
check("when it was seen is not written", "1790000000" in text, False)
check("nothing else from the save", "999" in text, False)
check("a recipe sold for a currency is kept",
      '[190001] = { costs = { { name = "Merchant\'s Favor", amount = 25, currency = 3001 } }, '
      'faction = "Azeroth Commerce Authority", standing = "Honored" }' in text, True)
check("a recipe sold for gold is kept", "[190002] = { gold = 5000 }" in text, True)
check("one seen at 10% off is shipped at full price", "[190004] = { gold = 1000 }" in text, True)
check("a recipe with nothing readable is skipped", "190003" in text, False)
check("a shipped vendor keeps its recipes", "[190009] = { gold = 700 }" in text, True)

# Recipe sellers from the game's data: added only where no save and no
# shipped row has the NPC; gold only; a bad row is skipped.
import json  # noqa: E402

with tempfile.TemporaryDirectory() as folder:
    tool.OUTPUT = os.path.join(folder, "ForeverVendorSpots.lua")
    with open(tool.OUTPUT, "w", encoding="utf-8") as f:
        f.write('local _, ns = ...\nns.FOREVER_VENDOR_SPOTS = {\n'
                '    [500] = { "Seen Shop", 2521, 60.7, 72.7, "", { [159] = true } },\n}\n'
                'ns.FOREVER_TRAINER_SPOTS = {\n}\n')
    sellers = os.path.join(folder, "sellers.json")
    with open(sellers, "w", encoding="utf-8") as f:
        json.dump([
            {"npc": 266901, "name": "Pexmit", "mapID": 2482, "x": 58.8, "y": 41.8, "side": "",
             "recipes": {"254124": 100000}},
            {"npc": 500, "name": "Seen Shop", "mapID": 2521, "x": 1, "y": 1, "side": "",
             "recipes": {"6342": 300}},
            {"npc": 501, "name": "Off The Map", "mapID": 2482, "x": 400, "y": 1, "side": "",
             "recipes": {"1": 5}},
            {"npc": 502, "name": "No Recipes", "mapID": 2482, "x": 1, "y": 1, "side": "", "recipes": {}},
            {"npc": 503, "name": "Odd Side", "mapID": 2482, "x": 1, "y": 1, "side": "X",
             "recipes": {"1": 5}},
        ], f)
    tool.main(["--sellers", sellers])
    with open(tool.OUTPUT, encoding="utf-8") as f:
        text = f.read()

check("a seller nobody has seen is added",
      '[266901] = { "Pexmit", 2482, 58.8, 41.8, "", {}, { [254124] = { gold = 100000 } } },' in text, True)
check("a seller the game showed stays as shown",
      '[500] = { "Seen Shop", 2521, 60.7, 72.7, "", { [159] = true } },' in text, True)
check("a seller off the map is skipped", "Off The Map" in text, False)
check("a seller with no recipes is skipped", "No Recipes" in text, False)
check("a seller with an odd side is skipped", "Odd Side" in text, False)

print("")
if failures:
    sys.exit(f"{failures} check(s) failed")
print("  all vendor spot fold-in checks passed")
