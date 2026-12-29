"""Checks tools/make_forever_recipes.py puts Classic recipes right from the
Forever client's game tables: a recipe moved to another profession takes
the client's line, changed amounts take the client's materials, the same
materials in another order change nothing, and a recipe with no materials
in the tables keeps the book's.

    python tools/test_forever_recipes.py
"""

import csv
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_forever_recipes as tool  # noqa: E402

failures = 0


def check(label, got, want):
    global failures
    if got != want:
        failures += 1
        print(f"  FAIL  {label}: got {got!r}, wanted {want!r}")
    else:
        print(f"  ok    {label}")


def write(folder, name, header, rows):
    with open(os.path.join(folder, name + ".csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


SLA = ["SkillLine", "Spell", "MinSkillLineRank", "TrivialSkillLineRankLow",
       "TrivialSkillLineRankHigh", "AcquireMethod"]
REAG = ["SpellID"] + [f"Reagent_{i}" for i in range(8)] + [f"ReagentCount_{i}" for i in range(8)]


def reagent_row(spell, mats):
    items = [mats[i] for i in range(0, len(mats), 2)]
    counts = [mats[i] for i in range(1, len(mats), 2)]
    items += [0] * (8 - len(items))
    counts += [0] * (8 - len(counts))
    return [spell] + items + counts


with tempfile.TemporaryDirectory() as folder:
    write(folder, "SpellName", ["ID", "Name_lang"],
          [[100, "Moved Recipe"], [101, "Cheaper Recipe"], [102, "Same Recipe"],
           [103, "No Reagents Recipe"], [104, "Shuffled Recipe"]])
    write(folder, "SkillLineAbility", SLA,
          [[165, 100, 1, 1, 1, 0], [164, 101, 1, 1, 1, 0], [164, 102, 1, 1, 1, 0],
           [164, 103, 1, 1, 1, 0], [197, 104, 1, 1, 1, 0], [165, 104, 1, 1, 1, 0]])
    write(folder, "SpellReagents", REAG,
          [reagent_row(100, [8170, 40, 12810, 2]),
           reagent_row(101, [2835, 1]),
           reagent_row(102, [2840, 4]),
           reagent_row(103, []),
           reagent_row(104, [4306, 2, 2321, 1])])
    write(folder, "SpellEffect",
          ["SpellID", "Effect", "EffectItemType", "EffectBasePointsF", "EffectTriggerSpell"], [])
    write(folder, "Item", ["ID", "ClassID"], [])
    write(folder, "ItemEffect", ["ID", "SpellID"], [])
    write(folder, "ItemSparse", ["ID", "RequiredSkillRank", "BuyPrice"], [])
    write(folder, "ItemXItemEffect", ["ItemID", "ItemEffectID"], [])

    tool.FEWEST_ROWS, tool.FEWEST_NAMES, tool.FEWEST_ITEMS = 0, 0, 0
    book = {100: "Moved Recipe", 101: "Cheaper Recipe", 102: "Same Recipe",
            103: "No Reagents Recipe", 104: "Shuffled Recipe", 105: "Gone Recipe"}
    book_rows = {
        100: (164, [7077, 1]),
        101: (164, [2835, 1, 2589, 1]),
        102: (164, [2840, 4]),
        103: (164, [2840, 9]),
        104: (165, [2321, 1, 4306, 2]),
        105: (164, [2840, 1]),
    }
    recipes, items, gone, gone_items, fixes = tool.collect(folder, book, {}, book_rows)

    print("\nput right from the tables")
    check("moved recipe takes the client's profession", fixes.get(100, (None,))[0], 165)
    check("moved recipe takes the client's materials", fixes.get(100, (0, None))[1], [8170, 40, 12810, 2])
    check("cheaper recipe keeps its profession", fixes.get(101, (None,))[0], 164)
    check("cheaper recipe takes the client's materials", fixes.get(101, (0, None))[1], [2835, 1])

    print("\nleft alone")
    check("same materials change nothing", 102 in fixes, False)
    check("no materials in the tables keeps the book's", 103 in fixes, False)
    check("another order alone, on one of its lines, changes nothing", 104 in fixes, False)
    check("a gone recipe is not put right", 105 in fixes, False)
    check("a gone recipe is gone", 105 in gone, True)

    print("\nwritten out")
    text = tool.render(recipes, items, "1.0", gone, gone_items, fixes)
    check("the file lists the fixes", "[100] = { 165, { 8170, 40, 12810, 2 } }" in text, True)
    check("the file lays the fixes over the book", "row[6] = fix[2]" in text, True)


# Road to 300: which recipes need a camp station, and which enchants a rod.
with tempfile.TemporaryDirectory() as folder:
    write(folder, "SpellName", ["ID", "Name_lang"],
          [[1263031, "Tanning Rack"], [1263041, "Anvil"], [3778, "Gem-studded Leather Belt"],
           [2663, "Copper Bracers"], [7421, "Runed Copper Rod"], [7795, "Runed Silver Rod"],
           [13419, "Enchant Cloak - Minor Agility"], [7418, "Enchant Bracer - Minor Health"]])
    write(folder, "SkillLineAbility", SLA,
          [[165, 1263031, 1, 125, 125, 0], [164, 1263041, 1, 1, 1, 0], [165, 3778, 1, 1, 1, 0],
           [164, 2663, 1, 1, 1, 0], [333, 7421, 1, 5, 10, 1], [333, 7795, 100, 130, 170, 0],
           [333, 13419, 110, 135, 155, 0], [333, 7418, 1, 20, 25, 1]])
    write(folder, "SpellEffect",
          ["SpellID", "Effect", "EffectItemType", "EffectBasePointsF", "EffectTriggerSpell"],
          [[1263031, 24, 279941, 1, 0], [1263041, 24, 279988, 1, 0],
           [7421, 24, 6218, 1, 0], [7795, 24, 6339, 1, 0]])
    write(folder, "SpellFocusObject", ["ID", "Name_lang"],
          [[1, "Anvil"], [2249, "Tanning Rack"], [4, "Cooking Fire"]])
    write(folder, "SpellCastingRequirements", ["ID", "SpellID", "RequiresSpellFocus"],
          [[1, 3778, 2249], [2, 2663, 1]])
    write(folder, "TotemCategory", ["ID", "Name_lang", "TotemCategoryType", "TotemCategoryMask"],
          [[373, "Runed Copper Rod", 3, 1], [374, "Runed Silver Rod", 3, 3], [162, "Blacksmith Hammer", 24, 4]])
    write(folder, "SpellTotems", ["ID", "SpellID", "RequiredTotemCategoryID_0", "RequiredTotemCategoryID_1"],
          [[1, 13419, 374, 0], [2, 7418, 373, 0], [3, 2663, 162, 0]])
    write(folder, "ItemSparse", ["ID", "TotemCategoryID"], [[6218, 373], [6339, 374]])

    stations, makers, rods, rod_makers = tool.stations_and_rods(folder)
    print("\nstations and rods")
    check("a recipe that needs a Tanning Rack says so", stations.get(3778), 2249)
    check("an anvil, in every town, leaves nothing off", 2663 in stations, False)
    check("the Tanning Rack's own recipe makes it", makers.get(2249), (1263031, 279941, "Tanning Rack"))
    check("no maker for a town's anvil", 1 in makers, False)
    check("an enchant takes the rod it needs", rods.get(13419), 3)
    check("the plainest rod too", rods.get(7418), 1)
    check("a smith's hammer is not a rod", 2663 in rods, False)
    check("rods from the plainest up", [m[1] for m in rod_makers], [7421, 7795])
    lines = tool.render_stations(stations, makers, rods, rod_makers)
    text = "\n".join(lines)
    check("the file lists the station", "[3778] = 2249," in text, True)
    check("and the rods", "{ 3, 7795, 6339, \"Runed Silver Rod\" }," in text, True)

    # The other tools a recipe needs carried (a player's request, 2026-12-29).
    write(folder, "TotemCategory", ["ID", "Name_lang", "TotemCategoryType", "TotemCategoryMask"],
          [[373, "Runed Copper Rod", 3, 1], [162, "Blacksmith Hammer", 24, 4],
           [161, "Gnomish Army Knife", 24, 127], [166, "Skinning Knife", 24, 16]])
    write(folder, "SpellTotems",
          ["ID", "SpellID", "RequiredTotemCategoryID_0", "RequiredTotemCategoryID_1", "Totem_0", "Totem_1"],
          [[1, 13419, 373, 0, 0, 0], [2, 2663, 162, 0, 0, 0], [3, 3778, 0, 0, 4471, 0],
           [4, 1263041, 162, 0, 0, 0], [5, 99, 162, 0, 0, 0]])
    write(folder, "SpellReagents", ["ID", "SpellID"], [[1, 13419], [2, 2663], [3, 3778], [4, 99]])
    write(folder, "ItemSparse", ["ID", "Display_lang", "TotemCategoryID"],
          [[5956, "Blacksmith Hammer", 162], [260811, "Gnomish Army Knife", 161], [6218, "Runed Copper Rod", 373],
           [7005, "Skinning Knife", 166], [25, "Worn Shortsword", 0]])
    tools, needs, items = tool.tools_needed(folder)
    print("\ntools")
    check("a smith's recipe needs a hammer", needs[tools[2663] - 1], ((24, 4),))
    check("one item nothing else stands in for", needs[tools[3778] - 1], ((0, 4471),))
    check("a rod is listed with the rods, not here", 13419 in tools, False)
    check("nor a spell with no materials, nor one of no profession", 1263041 in tools or 99 in tools, False)
    check("the items that do a job", sorted(items), [5956, 6218, 260811])
    lines = tool.render_stations(stations, makers, rods, rod_makers, tool.render_tools(tools, needs, items))
    text = "\n".join(lines)
    check("the file lists the tool", "[5956] = { 24, 4 }, -- Blacksmith Hammer" in text, True)
    check("inside the part that is kept", text.endswith(tool.STATIONS_END), True)

    # A folder without those tables keeps what the file had.
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="utf-8") as f:
        f.write("local x = 1\n" + text + "\nfor id in pairs(items) do end\n")
        old = f.name
    check("the old lists are kept", tool.old_stations(old), lines)
    os.unlink(old)
    check("no tables, no lists", tool.has_tables(folder, ("Nope",)), False)


# Classic starters a trainer teaches on Forever (a player's report,
# 2026-12-04: Elixir of Minor Strength at Alchemy 15, called a starter).
with tempfile.TemporaryDirectory() as folder:
    write(folder, "SkillLineAbility", SLA,
          [[171, 2329, 1, 55, 95, 0], [165, 2881, 1, 20, 40, 1],
           [171, 7183, 1, 55, 95, 0], [171, 7183, 1, 55, 95, 1], [171, 2330, 1, 55, 95, 0]])
    starters = {2329: "Elixir of Lion's Strength", 2881: "Light Leather",
                7183: "Elixir of Minor Defense", 2330: "Minor Healing Potion", 9999: "No Row"}
    trained = tool.trained_starters(folder, starters, {2330: "Minor Healing Potion"})
    print("\nstarters a trainer teaches")
    check("a trainer recipe loses the starter mark", trained, {2329: "Elixir of Lion's Strength"})
    text = tool.render({}, {}, "1.0", trained=trained)
    check("the file lists it", "[2329] = true, -- Elixir of Lion's Strength" in text, True)
    check("and takes the mark off", "if type(row) == \"table\" then row.s = nil end" in text, True)
    book_starters = tool.book_starters(tool.BOOK)
    check("the book's starters are read", book_starters.get(2329), "Elixir of Lion's Strength")
    check("a trainer recipe in the book is no starter there", 2158 in book_starters, False)

# A recipe whose item the game does not have is a leftover from another
# season (a player's report, 2026-12-18: Glowing Chitin Armor Kit, whose
# kit and material have no ItemSparse row, was offered as an upgrade).
with tempfile.TemporaryDirectory() as folder:
    write(folder, "SpellName", ["ID", "Name_lang"],
          [[1213513, "Glowing Chitin Armor Kit"], [1292920, "Grovekeeper Trousers"],
           [1213616, "Enchant Chest - Living Stats"], [1292999, "Enchant Bracer - Real"],
           [1293000, "Stitched Hood"], [1217189, "Enchant Bracer - Spell Power"],
           [1293001, "Enchant Boots - Taught"]])
    write(folder, "SkillLineAbility", SLA,
          [[165, 1213513, 1, 320, 340, 0], [165, 1292920, 1, 300, 310, 0],
           [333, 1213616, 1, 300, 310, 0], [333, 1292999, 1, 300, 310, 0],
           [197, 1293000, 1, 300, 310, 0], [333, 1217189, 1, 300, 310, 0],
           [333, 1293001, 1, 300, 310, 0]])
    write(folder, "SpellReagents", REAG,
          [reagent_row(1213513, [234007, 5, 14342, 3]),
           reagent_row(1292920, [8170, 4]),
           reagent_row(1213616, [234011, 1, 234010, 2]),
           reagent_row(1292999, [16204, 2]),
           reagent_row(1293000, [234009, 1, 4306, 2]),
           reagent_row(1217189, [16204, 2]),
           reagent_row(1293001, [16204, 2])])
    write(folder, "SpellEffect",
          ["SpellID", "Effect", "EffectItemType", "EffectBasePointsF", "EffectTriggerSpell"],
          [[1213513, 24, 233802, 1, 0], [1292920, 24, 273884, 1, 0],
           [1213616, 53, 0, 0, 0], [1292999, 53, 0, 0, 0], [1293000, 24, 273999, 1, 0],
           [1217189, 53, 0, 0, 0], [1293001, 53, 0, 0, 0]])
    write(folder, "Item", ["ID", "ClassID"],
          [[233802, 0], [273884, 4], [234007, 7], [235526, 9], [280400, 9]])
    write(folder, "ItemEffect", ["ID", "SpellID"], [[1, 1217189], [2, 1293001]])
    write(folder, "ItemSparse", ["ID", "RequiredSkillRank", "BuyPrice"],
          [[273884, 0, 0], [8170, 0, 0], [14342, 0, 0], [16204, 0, 0], [4306, 0, 0], [273999, 0, 0],
           [280400, 300, 0]])
    write(folder, "ItemXItemEffect", ["ItemID", "ItemEffectID"], [[235526, 1], [280400, 2]])

    recipes, items, gone, gone_items, fixes = tool.collect(folder, {}, {}, {})
    print("\nleftovers the game does not have")
    check("a kit the game has no row for is left out", 1213513 in recipes, False)
    check("an enchant whose material the game lacks is left out", 1213616 in recipes, False)
    check("a recipe with one missing material is left out", 1293000 in recipes, False)
    check("a recipe whose item and materials the game has stays", 1292920 in recipes, True)
    check("an enchant whose materials the game has stays", 1292999 in recipes, True)
    check("a recipe only a missing recipe item teaches is left out", 1217189 in recipes, False)
    check("a recipe a real recipe item teaches stays", 1293001 in recipes, True)

if failures:
    sys.exit(f"{failures} check(s) failed")
print("\n  Forever recipe fixes: all checks passed")
