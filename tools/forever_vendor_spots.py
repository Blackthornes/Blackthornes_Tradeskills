"""Writes Data/ForeverVendorSpots.lua: where vendors and trainers stand on
WoW: Forever, as the game showed them, so every player gets the spots the
owner's play found.

Run from the repository root:

    python tools/forever_vendor_spots.py [saved file ...]

A saved file is the addon's account save, Blackthornes_TS.lua from the
game's WTF/Account/<account>/SavedVariables folder. Only its `vendorSpots`
and `trainerSpots` tables are read (Logic/VendorPins.lua: NPC ID -> name,
map ID, x, y, side and, for a vendor, the materials it sells and the
recipes it sells with their gold or currency price and the standing they
need; kept whenever
a vendor or trainer window opens), so nothing about the player or their
characters is copied.

The spots already in Data/ForeverVendorSpots.lua are kept, and a reading
from a save replaces them (the newest when several saves name one vendor).
When it was seen is not written out. A spot the game saw always wins
over Classic's (Data/VendorSpots.lua, Data/LearnSpots.lua).

Recipe sellers Forever added that no save has seen yet can be laid in with

    python tools/forever_vendor_spots.py --sellers <sellers.json> [saved file ...]

where sellers.json is a list of { "npc", "name", "mapID", "x", "y", "side",
"recipes": { recipe item ID: copper } } made from the game's own data. A
seller is only added when neither a save nor the shipped file has that NPC,
so a spot the game showed always wins, and a later save replaces it.

Options:
    --stdout   print the file instead of writing it
"""

import json

import os
import sys

from lupa import lua51
from lupa.lua51 import lua_type

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTPUT = os.path.join(ROOT, "Data", "ForeverVendorSpots.lua")
SIDES = ("A", "H", "")
MOST_RECIPES = 150
MOST_COSTS = 3


# A save is read as data: run in an empty table with nothing to call, so a
# file that is not what it seems can reach neither the disk nor Python.
# Compiled chunks are refused, since they could get round that.
READ_SAVE = """
function(text)
    if text:sub(1, 1) == "\\27" then return nil, "a compiled file, not a save" end
    local chunk, err = loadstring(text, "=save")
    if not chunk then return nil, err end
    local env = {}
    setfenv(chunk, env)
    local ok, why = pcall(chunk)
    if not ok then return nil, why end
    return env.BlackthornesTSDB, false
end
"""


def short_text(value, most=60):
    """Plain text of at most `most` characters, else None."""
    if isinstance(value, str) and value and len(value) <= most and "\n" not in value:
        return value
    return None


def whole(value, low=0, high=10 ** 9):
    """A whole number in range, else None."""
    try:
        n = int(value)
    except (TypeError, ValueError):
        return None
    if n != value and not (isinstance(value, float) and value.is_integer()):
        return None
    return n if low <= n <= high else None


def clean_recipes(table):
    """A vendor's recipe offers as {itemID: {gold, costs, faction, standing}}:
    only plain fields of the right kind, at most MOST_RECIPES."""
    found = {}
    for item_id in keys(table):
        if len(found) >= MOST_RECIPES:
            break
        item = whole(item_id, 1)
        offer = table[item_id]
        if item is None or lua_type(offer) != "table":
            continue
        gold = whole(offer["gold"], 1) if offer["gold"] is not None else None
        # Seen with a Bartering discount (`off`): shipped at full price.
        off = offer["off"]
        if gold and isinstance(off, (int, float)) and 0 < off < 1:
            gold = whole(int(gold / (1 - off) + 0.5), 1)
        costs = []
        for i in range(1, MOST_COSTS + 1):
            cost = offer["costs"][i] if lua_type(offer["costs"]) == "table" else None
            if lua_type(cost) != "table":
                break
            name, amount = short_text(cost["name"]), whole(cost["amount"], 1)
            if not name or amount is None:
                continue
            kept = {"name": name, "amount": amount}
            currency = whole(cost["currency"], 1) if cost["currency"] is not None else None
            if currency:
                kept["currency"] = currency
            item_cost = whole(cost["item"], 1) if cost["item"] is not None else None
            if item_cost:
                kept["item"] = item_cost
            costs.append(kept)
        faction, standing = short_text(offer["faction"]), short_text(offer["standing"])
        if not (faction and standing):
            faction = standing = None
        if gold is None and not costs and not faction:
            continue
        found[item] = {"gold": gold, "costs": costs, "faction": faction, "standing": standing}
    return found


def clean(row):
    """One vendor as (name, mapID, x, y, side, at, {itemID: unlimited},
    {itemID: recipe offer}), or None when a field is not what it should be."""
    try:
        name = row["name"]
        if not isinstance(name, str) or not name or len(name) > 60:
            return None
        map_id = int(row["mapID"])
        x, y = float(row["x"]), float(row["y"])
        if map_id <= 0 or not (0 <= x <= 100 and 0 <= y <= 100):
            return None
        side = row["side"] if row["side"] in SIDES else ""
        at = int(row["at"] or 0)
        items = {}
        for item_id in keys(row["items"]):
            items[int(item_id)] = bool(row["items"][item_id])
        recipes = clean_recipes(row["recipes"])
        return (name, map_id, round(x, 1), round(y, 1), side, at, items, recipes)
    except (TypeError, ValueError, KeyError):
        return None


def keys(table):
    """A Lua table's keys. Never its truth: a table keyed by IDs has no
    length, so lupa calls it false."""
    return list(table.keys()) if lua_type(table) == "table" else []


def read_save(lua, path, errors="strict"):
    """The account table in a save, or None with a word on why."""
    with open(path, encoding="utf-8", errors=errors) as f:
        db, why = lua.eval(READ_SAVE)(f.read())
    if why:
        print(f"could not read {path}: {why}", file=sys.stderr)
    return db


def load_shipped(lua, path):
    """What a shipped data file puts on its addon table."""
    ns = lua.eval("{}")
    lua.eval("function(path) return assert(loadfile(path)) end")(path)("Blackthornes_TS", ns)
    return ns


def from_save(lua, path, key):
    """One spots table (vendorSpots or trainerSpots) in one account save,
    checked row by row."""
    db = read_save(lua, path)
    spots = db and db[key]
    found = {}
    for npc_id in keys(spots):
        spot = clean(spots[npc_id])
        try:
            npc = int(npc_id)
        except (TypeError, ValueError):
            spot = None
        if spot:
            found[npc] = spot
        else:
            print(f"skipped a row that could not be read: {npc_id}", file=sys.stderr)
    return found


def shipped(lua, table):
    """What Data/ForeverVendorSpots.lua already holds in one table."""
    if not os.path.exists(OUTPUT):
        return {}
    data = load_shipped(lua, OUTPUT)[table]
    found = {}
    for npc_id in keys(data):
        row = data[npc_id]
        items = {}
        for item_id in keys(row[6]):
            items[int(item_id)] = bool(row[6][item_id])
        found[int(npc_id)] = (row[1], int(row[2]), float(row[3]), float(row[4]),
                              row[5] or "", 0, items, clean_recipes(row[7]))
    return found


def lua_string(s):
    s = s.replace("\\", "\\\\").replace('"', '\\"')
    return '"' + s.replace("\n", "\\n").replace("\r", "\\r") + '"'


def num(x):
    return ("%.1f" % x).rstrip("0").rstrip(".")


def offer_text(offer):
    parts = []
    if offer["gold"]:
        parts.append(f"gold = {offer['gold']}")
    if offer["costs"]:
        costs = []
        for cost in offer["costs"]:
            fields = [f"name = {lua_string(cost['name'])}", f"amount = {cost['amount']}"]
            if cost.get("currency"):
                fields.append(f"currency = {cost['currency']}")
            if cost.get("item"):
                fields.append(f"item = {cost['item']}")
            costs.append("{ " + ", ".join(fields) + " }")
        parts.append("costs = { " + ", ".join(costs) + " }")
    if offer["faction"]:
        parts.append(f"faction = {lua_string(offer['faction'])}, standing = {lua_string(offer['standing'])}")
    return "{ " + ", ".join(parts) + " }"


def rows(spots):
    lines = []
    for npc_id in sorted(spots):
        name, map_id, x, y, side, _, items, recipes = spots[npc_id]
        sells = ", ".join(f"[{i}] = {'true' if items[i] else 'false'}" for i in sorted(items))
        sells = "{ " + sells + " }" if sells else "{}"
        line = (f"    [{npc_id}] = {{ {lua_string(name)}, {map_id}, {num(x)}, {num(y)}, "
                f"{lua_string(side)}, {sells}")
        if recipes:
            offers = ", ".join(f"[{i}] = {offer_text(recipes[i])}" for i in sorted(recipes))
            line += ", { " + offers + " }"
        lines.append(line + " },")
    return lines


def render(vendors, trainers):
    lines = [
        "-- Blackthornes Tradeskills -- Data/ForeverVendorSpots.lua",
        "-- Where vendors and trainers stand on WoW: Forever, as the game showed",
        "-- them. It wins over Classic's spots (Data/VendorSpots.lua,",
        "-- Data/LearnSpots.lua); one the player opens wins over this",
        "-- (Logic/VendorPins.lua).",
        "--",
        "-- Generated by tools/forever_vendor_spots.py from spots seen in game,",
        "-- and recipe sellers Forever added that the game's data names.",
        "-- Do not edit by hand: rerun the tool.",
        "",
        "local _, ns = ...",
        "",
        "-- [npc ID] = { name, map ID, x, y, side (\"A\", \"H\" or \"\"),",
        "--   { [item ID] = never runs out },",
        "--   { [recipe item ID] = { gold, costs = { { name, amount, currency } },",
        "--     faction, standing } } or nothing }",
        "ns.FOREVER_VENDOR_SPOTS = {",
    ]
    lines += rows(vendors)
    lines += ["}", "", "-- [npc ID] = { name, map ID, x, y, side, {} }", "ns.FOREVER_TRAINER_SPOTS = {"]
    lines += rows(trainers)
    lines.append("}")
    return "\n".join(lines) + "\n"


def merge(spots, found):
    for npc_id, spot in found.items():
        old = spots.get(npc_id)
        if not old or old[5] == 0 or spot[5] >= old[5]:
            spots[npc_id] = spot


def from_sellers(path):
    """Recipe sellers from a sellers.json file, checked row by row, in the
    same shape as a save's rows. Gold only: a seller asking for standing or
    other currencies is left for the game to show."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    found = {}
    for row in data if isinstance(data, list) else []:
        try:
            npc = whole(row["npc"], 1)
            name = short_text(row["name"])
            map_id = whole(row["mapID"], 1)
            x, y = float(row["x"]), float(row["y"])
            side = row.get("side", "")
            recipes = {}
            for item_id, gold in (row.get("recipes") or {}).items():
                item, copper = whole(int(item_id), 1), whole(gold, 1)
                if item and copper:
                    recipes[item] = {"gold": copper, "costs": [], "faction": None, "standing": None}
        except (TypeError, ValueError, KeyError, AttributeError):
            npc = None
        if (npc and name and map_id and side in SIDES and 0 <= x <= 100 and 0 <= y <= 100
                and recipes and len(recipes) <= MOST_RECIPES):
            found[npc] = (name, map_id, round(x, 1), round(y, 1), side, 0, {}, recipes)
        else:
            print(f"skipped a seller that could not be read: {row!r:.60}", file=sys.stderr)
    return found


def main(argv):
    to_stdout = "--stdout" in argv
    argv = [a for a in argv if a != "--stdout"]
    sellers = []
    while "--sellers" in argv:
        i = argv.index("--sellers")
        if i + 1 >= len(argv):
            sys.exit(__doc__)
        sellers.append(argv[i + 1])
        del argv[i:i + 2]
    saves = argv
    lua = lua51.LuaRuntime(unpack_returned_tuples=True, register_eval=False)
    vendors = shipped(lua, "FOREVER_VENDOR_SPOTS")
    trainers = shipped(lua, "FOREVER_TRAINER_SPOTS")
    for path in saves:
        merge(vendors, from_save(lua, path, "vendorSpots"))
        merge(trainers, from_save(lua, path, "trainerSpots"))
    for path in sellers:
        for npc_id, spot in from_sellers(path).items():
            if npc_id not in vendors:
                vendors[npc_id] = spot
    text = render(vendors, trainers)
    if to_stdout:
        sys.stdout.write(text)
    else:
        with open(OUTPUT, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print(f"{len(vendors)} vendor and {len(trainers)} trainer spots written to "
              "Data/ForeverVendorSpots.lua")


if __name__ == "__main__":
    main(sys.argv[1:])
