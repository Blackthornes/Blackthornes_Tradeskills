"""Writes Data/ForeverRecipes.lua: the recipes WoW: Forever added, which the
Classic book in Data/RecipeBook.lua does not have, so they show among the
recipes to learn before anyone has opened a profession window (the owner,
2026-10-17).

Run from the repository root:

    python tools/make_forever_recipes.py <tables folder> [--build 1.60.1.70450] [--stdout]

The tables folder holds the Forever client's game tables as CSV, one file
per table. Read: SkillLineAbility (which recipe belongs to which
profession, when it turns yellow and grey), SpellName, SpellEffect (what it
makes), SpellReagents (what it takes), Item, ItemEffect, ItemXItemEffect
(which recipe item teaches it) and ItemSparse (the recipe item's skill and
vendor price). The tables are never copied into the repository; only the
rows below go in the data file.

Road to 300 also reads four more, when the folder has them:
SpellCastingRequirements and SpellFocusObject (which recipes need a camp
station the player builds, such as a Tanning Rack, Loom or Iron Oven, and
which recipe makes that station), and SpellTotems and TotemCategory
(which enchants need which Runed Rod, and which recipe makes each rod).
From the last two and ItemSparse it also lists the other tools a recipe
needs in the bags (a Blacksmith Hammer, an Arclight Spanner) and every item
that does each tool's job, so a queued craft's tool comes out of the bank.
Without them the file keeps the station and rod lists it had.

Only recipes in Forever's own spell range (FOREVER_FIRST and up) are kept.
The client also carries recipes from other Classic seasons below it, which
are not part of Forever. A recipe the book already has is left alone, and
so is one whose name says it is a test or unused.

A recipe that makes or takes an item with no ItemSparse row is left out
too: the game has no such item, so the recipe is a leftover from another
season that no player can learn or make. So is a recipe that only a recipe item with no
ItemSparse row teaches. Items a server update adds have their row laid in
the tables before this runs, so a new item is not lost.

A Classic recipe in the book whose spell the Forever client no longer has
(no SpellName row) is gone on Forever: the file takes it, and the recipe
items that teach it, back out of the book. Forever moved the healing
potions from Alchemy to First Aid this way, so Alchemy's old rows must not
be offered to an alchemist.

A Classic recipe the book marks as coming with the profession (s = 1)
that the client says a trainer teaches (AcquireMethod 0 on every one of
its rows) is no starter on Forever: the file takes the mark off (trained
below).

A Classic recipe the client still has takes its profession (from
SkillLineAbility) and its materials (from SpellReagents) from the client
whenever they differ from the book's: Forever changed some amounts and
moved a few recipes to another profession, so the file puts those rows
right. The book's line stays when it is one of the spell's lines; a spell
with no materials in the tables keeps the book's. Material lists are
compared as pairs, so a different order alone changes nothing.

The data file adds its recipes to ns.RECIPE_BOOK, in the book's own row
shape, each marked f = 1, with y and g for when it turns yellow and grey.
Nothing says where most of them are learned; a profession window seen in
game still wins over them (Logic/RecipeBook.lua). Rerun this whenever the
client tables are pulled again, and after tools/make_recipe_book.py.

Options:
    --build    the client build, written in the file's header
    --stdout   print the file instead of writing it
"""

import collections
import csv
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTPUT = os.path.join(ROOT, "Data", "ForeverRecipes.lua")
BOOK = os.path.join(ROOT, "Data", "RecipeBook.lua")

# The professions that craft, by Classic skill line, as in the book.
PROFESSIONS = {129, 164, 165, 171, 185, 186, 197, 202, 333}

# Forever's own spells start here; below are other Classic seasons' leftovers.
FOREVER_FIRST = 1000000

CREATE_ITEM = "24"
LEARN_SPELL = "36"
ENCHANT_ITEM = "53"
RECIPE_CLASS = "9"

# Names that mark a row the game never uses.
SKIP_NAME = re.compile(r"\[DNT\]|\bUNUSED\b|\(OLD\)|^Test\b|\bTEST\b|^zz", re.I)

# A real client has thousands of profession rows; fewer means a bad export.
FEWEST_ROWS = 1000
# And tens of thousands of spell names.
FEWEST_NAMES = 20000
# And of items.
FEWEST_ITEMS = 10000


# Stations every town has, though Forever lets a camp build them too: never
# a reason to leave a recipe off. (Classic's own Alchemy Lab, which the
# flasks need, keeps its name; the camp's is an Alchemy Laboratory.)
WORLD_STATIONS = {"Anvil", "Forge", "Cooking Fire"}
# TotemCategory's type for the enchanter's Runed Rods. A rod's mask holds
# every lower rod's, so a better rod does what a lower one does.
ROD_TYPE = "3"
# The tables the station and rod lists come from.
STATION_TABLES = ("SpellCastingRequirements", "SpellFocusObject", "SpellTotems", "TotemCategory")


def has_tables(folder, names):
    return all(os.path.exists(os.path.join(folder, n + ".csv")) for n in names)


def rows(folder, name):
    path = os.path.join(folder, name + ".csv")
    with open(path, newline="", encoding="utf-8") as f:
        yield from csv.DictReader(f)


def number(value):
    try:
        return int(float(value or 0))
    except (TypeError, ValueError):
        return 0


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def book_recipes(path, rows_out):
    """The recipes Data/RecipeBook.lua already has ({ ID: name }) and the
    recipe items it already has ({ item ID: recipe ID }). Fills rows_out with
    each recipe's skill line and materials ({ ID: (line,
    [item, count, ...]) })."""
    text = open(path, encoding="utf-8").read()
    split = text.index("Book.ITEMS")
    recipes = {}
    for m in re.finditer(r"^\s+\[(\d+)\] = \{ \d+,[^\n]*?\"((?:[^\"\\]|\\.)*)\"", text[:split], re.M):
        recipes[int(m.group(1))] = m.group(2)
    for m in re.finditer(r"^\s+\[(\d+)\] = \{ (\d+), -?\d+, -?\d+, -?\d+, -?\d+, \{([^}]*)\}",
                         text[:split], re.M):
        mats = [int(v) for v in re.findall(r"-?\d+", m.group(3))]
        rows_out[int(m.group(1))] = (int(m.group(2)), mats)
    items = {int(a): int(b) for a, b in re.findall(r"^\s+\[(\d+)\] = \{ (\d+),", text[split:], re.M)}
    return recipes, items


def book_starters(path):
    """The recipes Data/RecipeBook.lua marks as coming with the profession
    ({ ID: name })."""
    text = open(path, encoding="utf-8").read()
    split = text.index("Book.ITEMS")
    starters = {}
    for line in text[:split].splitlines():
        m = re.match(r"\s+\[(\d+)\] = \{ \d+,.*?\"((?:[^\"\\]|\\.)*)\"(.*)$", line)
        if m and re.search(r"\bs = 1\b", m.group(3)):
            starters[int(m.group(1))] = m.group(2)
    return starters


def trained_starters(folder, starters, gone=None):
    """Book starters the client says a trainer teaches: every profession
    row of the spell has AcquireMethod 0. A spell with no row, or one row
    that comes with the profession (1) or another way, keeps the mark."""
    gone = gone or {}
    methods = collections.defaultdict(set)
    for r in rows(folder, "SkillLineAbility"):
        spell = number(r["Spell"])
        if spell in starters and number(r["SkillLine"]) in PROFESSIONS:
            methods[spell].add(number(r["AcquireMethod"]))
    return {spell: starters[spell] for spell, seen in methods.items()
            if spell not in gone and seen == {0}}


def collect(folder, book, book_items, book_rows):
    names = {number(r["ID"]): r["Name_lang"] for r in rows(folder, "SpellName")}

    effects = collections.defaultdict(list)
    for r in rows(folder, "SpellEffect"):
        effects[number(r["SpellID"])].append(r)

    abilities, seen = {}, 0
    lines = collections.defaultdict(list)
    for r in rows(folder, "SkillLineAbility"):
        line, spell = number(r["SkillLine"]), number(r["Spell"])
        if line not in PROFESSIONS:
            continue
        seen += 1
        if line not in lines[spell]:
            lines[spell].append(line)
        if spell < FOREVER_FIRST or spell in book or spell in abilities:
            continue
        name = names.get(spell) or ""
        kinds = {e["Effect"] for e in effects.get(spell, [])}
        if not name or SKIP_NAME.search(name) or not ({CREATE_ITEM, ENCHANT_ITEM} & kinds):
            continue
        abilities[spell] = r
    if seen < FEWEST_ROWS:
        raise SystemExit(f"SkillLineAbility has only {seen} profession rows; is the export whole?")
    if len(names) < FEWEST_NAMES:
        raise SystemExit(f"SpellName has only {len(names)} rows; is the export whole?")

    # Classic recipes the client no longer has at all.
    gone = {spell: book[spell] for spell in book if spell not in names}

    reagents = {}
    for r in rows(folder, "SpellReagents"):
        spell = number(r["SpellID"])
        if spell in reagents or (spell not in abilities and spell not in book_rows):
            continue
        mats = []
        for i in range(8):
            item, count = number(r.get(f"Reagent_{i}")), number(r.get(f"ReagentCount_{i}"))
            if item > 0 and count > 0:
                mats += [item, count]
        reagents[spell] = mats

    # Which recipe item teaches which recipe: the item's use spell learns it
    # (or is it).
    classes = {number(r["ID"]): r["ClassID"] for r in rows(folder, "Item")}
    effect_spell = {number(r["ID"]): number(r["SpellID"]) for r in rows(folder, "ItemEffect")}
    sparse = {}
    for r in rows(folder, "ItemSparse"):
        sparse[number(r["ID"])] = (number(r.get("RequiredSkillRank")), number(r.get("BuyPrice")))
    if len(sparse) < FEWEST_ITEMS:
        raise SystemExit(f"ItemSparse has only {len(sparse)} rows; is the export whole?")

    # A recipe that makes or takes an item the game has no row for is a
    # leftover from another season: no player can learn or make it.
    for spell in list(abilities):
        made = [number(e["EffectItemType"]) for e in effects.get(spell, [])
                if e["Effect"] == CREATE_ITEM and number(e["EffectItemType"]) > 0]
        if any(item not in sparse for item in made + reagents.get(spell, [])[0::2]):
            del abilities[spell]
    teaches = collections.defaultdict(set)
    # Recipe items the game has no row for, by the recipe they would teach.
    lost = collections.defaultdict(set)
    for r in rows(folder, "ItemXItemEffect"):
        item = number(r["ItemID"])
        if classes.get(item) != RECIPE_CLASS or item in book_items:
            continue
        spell = effect_spell.get(number(r["ItemEffectID"]))
        if not spell:
            continue
        into = teaches if item in sparse else lost
        if spell in abilities:
            into[spell].add(item)
        for e in effects.get(spell, []):
            taught = number(e["EffectTriggerSpell"])
            if e["Effect"] == LEARN_SPELL and taught in abilities:
                into[taught].add(item)

    # A recipe only a missing recipe item teaches is a leftover too: no
    # player can learn it. One with no recipe item at all (a trainer's),
    # or one that comes with the profession, stays.
    for spell in lost:
        if spell in abilities and not teaches.get(spell) and number(abilities[spell]["AcquireMethod"]) != 1:
            del abilities[spell]

    recipes, items = {}, {}
    for spell, r in abilities.items():
        made, count = 0, 1
        for e in effects.get(spell, []):
            if e["Effect"] == CREATE_ITEM and number(e["EffectItemType"]) > 0:
                made, count = number(e["EffectItemType"]), max(1, number(e["EffectBasePointsF"]))
                break
        yellow = number(r["TrivialSkillLineRankLow"])
        grey = number(r["TrivialSkillLineRankHigh"])
        if grey < yellow:
            grey = 0
        # The skill to learn: the recipe item's own, else the ability's,
        # else when it turns yellow (never earlier than it can be learned).
        skill = 0
        for item in teaches.get(spell, ()):
            skill = max(skill, sparse[item][0])
        if skill <= 0:
            skill = number(r["MinSkillLineRank"])
        if skill <= 1 and yellow > 1 and number(r["AcquireMethod"]) != 1:
            skill = yellow
        skill = max(1, skill)
        starter = number(r["AcquireMethod"]) == 1 and skill <= 1
        recipes[spell] = {
            "line": number(r["SkillLine"]), "skill": skill, "made": made, "count": count,
            "mats": reagents.get(spell, []), "name": names[spell],
            "yellow": yellow, "grey": grey, "starter": starter,
        }
        for item in teaches.get(spell, ()):
            items[item] = (spell, sparse[item][1])
    gone_items = {item: spell for item, spell in book_items.items() if spell in gone}

    # Classic recipes the book has wrong for Forever: the profession it sits
    # under (SkillLineAbility) and what it takes (SpellReagents) come from
    # the client. A spell with no row in a table keeps the book's.
    fixes = {}
    for spell, (line, mats) in book_rows.items():
        if spell in gone:
            continue
        new_line = line
        if lines.get(spell) and line not in lines[spell]:
            new_line = lines[spell][0]
        new_mats = mats
        forever = reagents.get(spell)
        if forever and pairs_of(forever) != pairs_of(mats):
            new_mats = forever
        if new_line != line or new_mats is not mats:
            fixes[spell] = (new_line, new_mats, line, book.get(spell, ""))
    return recipes, items, gone, gone_items, fixes


def stations_and_rods(folder):
    """Which recipes need a camp station, and which enchants need a rod.

    Returns (stations, makers, rods, rod_makers):
    stations   { recipe: station } for the stations a profession recipe makes
    makers     { station: (recipe, item, name) }
    rods       { recipe: mask } for the recipes that need a Runed Rod
    rod_makers [ (mask, recipe, item, name) ] from the plainest rod up
    """
    names = {number(r["ID"]): r["Name_lang"] for r in rows(folder, "SpellName")}
    professional = set()
    for r in rows(folder, "SkillLineAbility"):
        if number(r["SkillLine"]) in PROFESSIONS:
            professional.add(number(r["Spell"]))
    made = {}
    for r in rows(folder, "SpellEffect"):
        spell = number(r["SpellID"])
        if spell in professional and r["Effect"] == CREATE_ITEM and number(r["EffectItemType"]) > 0:
            made.setdefault(spell, number(r["EffectItemType"]))

    # A camp station is a spell focus a Forever profession recipe makes.
    by_name = {}
    for spell in professional:
        if spell >= FOREVER_FIRST and spell in made and names.get(spell):
            by_name.setdefault(names[spell], spell)
    makers = {}
    for r in rows(folder, "SpellFocusObject"):
        focus, name = number(r["ID"]), r["Name_lang"]
        spell = by_name.get(name)
        if spell and name not in WORLD_STATIONS:
            makers[focus] = (spell, made[spell], name)
    stations = {}
    for r in rows(folder, "SpellCastingRequirements"):
        spell, focus = number(r["SpellID"]), number(r["RequiresSpellFocus"])
        if focus in makers and spell in professional:
            stations[spell] = focus
    makers = {focus: maker for focus, maker in makers.items() if focus in stations.values()}

    masks = {}
    for r in rows(folder, "TotemCategory"):
        if r["TotemCategoryType"] == ROD_TYPE:
            masks[number(r["ID"])] = number(r["TotemCategoryMask"])
    rods = {}
    for r in rows(folder, "SpellTotems"):
        spell = number(r["SpellID"])
        if spell not in professional:
            continue
        for key in ("RequiredTotemCategoryID_0", "RequiredTotemCategoryID_1"):
            mask = masks.get(number(r.get(key)))
            if mask:
                rods[spell] = max(rods.get(spell, 0), mask)
    item_mask = {}
    for r in rows(folder, "ItemSparse"):
        mask = masks.get(number(r.get("TotemCategoryID")))
        if mask:
            item_mask[number(r["ID"])] = mask
    rod_makers = sorted((item_mask[item], spell, item, names.get(spell, ""))
                        for spell, item in made.items() if item in item_mask)
    return stations, makers, rods, rod_makers


def tools_needed(folder):
    """The tools recipes need carried, other than the Runed Rods.

    Returns (tools, needs, items):
    tools  { recipe: index into needs, from 1 }
    needs  [ ((kind, mask) or (0, item), ...) ]: all of them are needed;
           kind 0 is one item and nothing else will do
    items  { item: (kind, mask, name) } for every item that does one of them,
           and the rods: it does each job of its kind whose mask its own
           mask holds
    """
    categories = {}
    for r in rows(folder, "TotemCategory"):
        kind, mask = number(r["TotemCategoryType"]), number(r["TotemCategoryMask"])
        if kind > 0 and mask > 0:
            categories[number(r["ID"])] = (kind, mask)
    professional = {number(r["Spell"]) for r in rows(folder, "SkillLineAbility")
                    if number(r["SkillLine"]) in PROFESSIONS}
    # A profession's own spells ("Mining") take no materials: not recipes.
    recipes = professional & {number(r["SpellID"]) for r in rows(folder, "SpellReagents")}
    found = {}
    for r in rows(folder, "SpellTotems"):
        spell = number(r["SpellID"])
        if spell not in recipes:
            continue
        needs = found.setdefault(spell, set())
        for i in (0, 1):
            category = categories.get(number(r.get(f"RequiredTotemCategoryID_{i}")))
            if category and category[0] != int(ROD_TYPE):
                needs.add(category)
            item = number(r.get(f"Totem_{i}"))
            if item > 0:
                needs.add((0, item))
    found = {spell: tuple(sorted(needs)) for spell, needs in found.items() if needs}
    needs = sorted(set(found.values()))
    tools = {spell: needs.index(need) + 1 for spell, need in found.items()}
    jobs = {job for need in needs for job in need}
    items = {}
    for r in rows(folder, "ItemSparse"):
        category = categories.get(number(r.get("TotemCategoryID")))
        if category and (category[0] == int(ROD_TYPE)
                         or any(kind == category[0] and category[1] & mask == mask for kind, mask in jobs)):
            items[number(r["ID"])] = category + (r.get("Display_lang") or "",)
    return tools, needs, items


STATIONS_START = "-- Road to 300: stations and rods"
STATIONS_END = "-- End of stations and rods"


def render_tools(tools, needs, items):
    out = ["-- The tools a recipe needs carried, besides the rods: { kind, mask }, all of",
           "-- them. Kind 0 is one item ID that nothing else stands in for.",
           "Book.TOOL_NEEDS = {"]
    for need in needs:
        out.append("    { " + ", ".join(f"{{ {kind}, {mask} }}" for kind, mask in need) + " },")
    out += ["}", "-- [recipe ID] = its line in TOOL_NEEDS", "Book.TOOLS = {"]
    cells = [f"[{spell}] = {tools[spell]}," for spell in sorted(tools)]
    for i in range(0, len(cells), 6):
        out.append("    " + " ".join(cells[i:i + 6]))
    out += ["}", "-- [item ID] = { kind, mask }: it does every job of its kind that its mask holds",
            "Book.TOOL_ITEMS = {"]
    for item in sorted(items):
        kind, mask, name = items[item]
        out.append(f"    [{item}] = {{ {kind}, {mask} }}, -- {name}")
    return out + ["}"]


def render_stations(stations, makers, rods, rod_makers, tool_lines=()):
    out = [
        STATIONS_START,
        "-- [recipe ID] = the camp station it needs (a spell focus ID)",
        "Book.STATIONS = {",
    ]
    for spell in sorted(stations):
        out.append(f"    [{spell}] = {stations[spell]},")
    out += ["}", "-- [station] = { recipe that makes it, its item, \"name\" }", "Book.STATION_MAKERS = {"]
    for focus in sorted(makers):
        spell, item, name = makers[focus]
        out.append(f"    [{focus}] = {{ {spell}, {item}, {lua_string(name)} }},")
    out += ["}", "-- [recipe ID] = the Runed Rod it needs, as its mask (a better rod's mask holds a lower one's)",
            "Book.RODS = {"]
    for spell in sorted(rods):
        out.append(f"    [{spell}] = {rods[spell]},")
    out += ["}", "-- { mask, recipe that makes the rod, the rod's item, \"name\" }, plainest first",
            "Book.ROD_MAKERS = {"]
    for mask, spell, item, name in rod_makers:
        out.append(f"    {{ {mask}, {spell}, {item}, {lua_string(name)} }},")
    out.append("}")
    out += tool_lines
    out.append(STATIONS_END)
    return out


def old_stations(path):
    """The station and rod lines the file has now, or []."""
    try:
        text = open(path, encoding="utf-8").read()
    except OSError:
        return []
    if STATIONS_START not in text or STATIONS_END not in text:
        return []
    start = text.index(STATIONS_START)
    end = text.index(STATIONS_END) + len(STATIONS_END)
    return text[start:end].split("\n")


def pairs_of(mats):
    return sorted(zip(mats[0::2], mats[1::2]))


def render(recipes, items, build, gone=None, gone_items=None, fixes=None, station_lines=None,
           trained=None):
    gone, gone_items, fixes, trained = gone or {}, gone_items or {}, fixes or {}, trained or {}
    out = [
        "-- Blackthornes Tradeskills -- Data/ForeverRecipes.lua",
        "-- The recipes WoW: Forever added, which the Classic book",
        "-- (Data/RecipeBook.lua) does not have, laid into it in the book's own",
        "-- shape. f = 1 marks them; y and g are when they turn yellow and grey.",
        "-- A profession window seen in game still wins (Logic/RecipeBook.lua).",
        "-- Classic recipes the Forever client no longer has are taken back out",
        "-- (gone below), with the recipe items that teach them. Classic recipes",
        "-- whose profession or materials Forever changed are put right (fixes).",
        "--",
        "-- Generated by tools/make_forever_recipes.py from the Forever client's",
        f"-- game tables{f' (build {build})' if build else ''}. Do not edit by hand: rerun the tool.",
        "",
        "local _, ns = ...",
        "",
        "local Book = ns.RECIPE_BOOK",
        "if not Book then return end",
        "local RECIPES, ITEMS = Book.RECIPES, Book.ITEMS",
        "",
        "local recipes = {",
    ]
    for spell in sorted(recipes):
        r = recipes[spell]
        mats = ", ".join(str(v) for v in r["mats"])
        extra = ", f = 1"
        if r["yellow"] > 0:
            extra += f", y = {r['yellow']}"
        if r["grey"] > 0:
            extra += f", g = {r['grey']}"
        if r["starter"]:
            extra += ", s = 1"
        out.append(
            f"    [{spell}] = {{ {r['line']}, {r['skill']}, {r['made']}, {r['count']}, {r['count']}, "
            f"{{ {mats} }}, {lua_string(r['name'])}{extra} }},"
        )
    out += ["}", "", "-- [recipe item] = { recipe ID, what a vendor charges in copper }", "local items = {"]
    for item in sorted(items):
        spell, price = items[item]
        out.append(f"    [{item}] = {{ {spell}, {price}, f = 1 }},")
    out += ["}", "", "-- Classic recipes Forever took out (the healing potions went to First Aid)", "local gone = {"]
    for spell in sorted(gone):
        out.append(f"    [{spell}] = true, -- {gone[spell]}" if gone[spell] else f"    [{spell}] = true,")
    out += ["}", "", "-- [recipe ID] = { profession, { materials } }: Classic recipes Forever changed", "local fixes = {"]
    for spell in sorted(fixes):
        line, mats, _, name = fixes[spell]
        body = f"    [{spell}] = {{ {line}, {{ {', '.join(str(v) for v in mats)} }} }},"
        out.append(f"{body} -- {name}" if name else body)
    out += ["}", "", "-- Classic starters a trainer teaches on Forever", "local trained = {"]
    for spell in sorted(trained):
        out.append(f"    [{spell}] = true, -- {trained[spell]}" if trained[spell] else f"    [{spell}] = true,")
    out += [
        "}",
        "",
        "for id in pairs(gone) do",
        "    RECIPES[id] = nil",
        "end",
        "for id, row in pairs(ITEMS) do",
        "    if type(row) == \"table\" and gone[row[1]] then ITEMS[id] = nil end",
        "end",
        "for id, fix in pairs(fixes) do",
        "    local row = RECIPES[id]",
        "    if type(row) == \"table\" then row[1] = fix[1]; row[6] = fix[2] end",
        "end",
        "for id in pairs(trained) do",
        "    local row = RECIPES[id]",
        "    if type(row) == \"table\" then row.s = nil end",
        "end",
        "for id, row in pairs(recipes) do",
        "    if RECIPES[id] == nil then RECIPES[id] = row end",
        "end",
        "",
    ] + (station_lines or []) + [
        "for id, row in pairs(items) do",
        "    if ITEMS[id] == nil then ITEMS[id] = row end",
        "end",
        "",
    ]
    return "\n".join(out)


def main(argv):
    args = list(argv)
    build, stdout = None, False
    if "--build" in args:
        i = args.index("--build")
        build = args[i + 1]
        del args[i:i + 2]
    if "--stdout" in args:
        args.remove("--stdout")
        stdout = True
    if len(args) != 1:
        raise SystemExit(__doc__)

    book_rows = {}
    book, book_items = book_recipes(BOOK, book_rows)
    recipes, items, gone, gone_items, fixes = collect(args[0], book, book_items, book_rows)
    trained = trained_starters(args[0], book_starters(BOOK), gone)
    if has_tables(args[0], STATION_TABLES):
        station_parts = stations_and_rods(args[0])
        tools, needs, tool_items = tools_needed(args[0])
        station_lines = render_stations(*station_parts, render_tools(tools, needs, tool_items))
    else:
        station_parts = None
        station_lines = old_stations(OUTPUT)
        print("No station or rod tables in the folder; keeping the file's station and rod lists",
              file=sys.stderr)
    text = render(recipes, items, build, gone, gone_items, fixes, station_lines, trained)
    if stdout:
        sys.stdout.write(text)
        return
    with open(OUTPUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"Wrote {len(recipes)} recipes and {len(items)} recipe items to {OUTPUT};"
          f" took out {len(gone)} recipes and {len(gone_items)} recipe items Forever no longer has")
    by_line = collections.Counter(old for _, _, old, _ in fixes.values())
    print(f"Put right {len(fixes)} Classic recipes: " +
          ", ".join(f"{line}: {n}" for line, n in sorted(by_line.items())))
    print(f"Took the starter mark off {len(trained)} recipes a trainer teaches: " +
          (", ".join(trained[s] or str(s) for s in sorted(trained)) or "none"))
    if station_parts:
        stations, makers, rods, rod_makers = station_parts
        print(f"{len(stations)} recipes need one of {len(makers)} camp stations"
              f" ({', '.join(m[2] for m in makers.values())}); {len(rods)} need a rod,"
              f" {len(rod_makers)} rods; {len(tools)} need another tool")


if __name__ == "__main__":
    main(sys.argv[1:])
