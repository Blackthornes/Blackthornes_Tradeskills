"""Writes Data/Travel.lua: the flight masters, flights, docks and rides the
arrow plans a trip with (Logic/Travel.lua).

Run from the repository root with the Forever client's game tables exported
as CSV, one file per table, in one folder:

    python tools/make_travel.py <tables> <build>

It reads TaxiNodes (each flight master: its name, continent, spot and side),
TaxiPath (the flights between them), TaxiPathNode (the points each flight
goes through, for how long it is; looked for beside the tables or in their
extra/ folder, and also where each boat and zeppelin waits and how long its loop
is). What it writes:

- flights[id] = { name, side, continent, north, west, zone }: every flight
  master of the Alliance ("A"), the Horde ("H") or both ("AH"). Rows the
  client keeps for transports, quest flights, tests and cut content are
  left out, and so are nodes neither side can use or
  no flight reaches.
- paths = { from, to, ... }: one flight a pair, between kept flight masters.
- lengths = { yards, ... }: how far each flight in paths really goes, along
  its points, one a pair in the same order; 0 when the tables have no points
  for it (the arrow then guesses from the straight line).
- docks[key] = { name, continent, north, west, zone }: where each boat and
  zeppelin waits (DOCKS below), or the boarding spot seen in game on a
  zone's map, which beats the tables' row. Never a made up spot.
- rides = { { a, b, kind, side, loop, there, back, turn }, ... }: the boats and
  zeppelins between docks, both ways, with the seconds the ship's loop takes.
- tram = { map, ends }: the Deeprun Tram, its own map in the tables (Map),
  and each end { key, name, zone, continent, north, west }. The Stormwind
  end is where the tables put a ghost who died on the tram (Map's corpse
  spot), which is the door you go in by. An end the tables don't place has
  no spot here; the addon learns it the first time you come out there.
- islands = { { continent, north, west, yards }, ... }: ISLANDS below.
- teleports[spell] = { name, side, continent, north, west, zone }: the Mage
  and Druid "Teleport:" spells a class learns (SpellName and
  SkillLineAbility on the Arcane and Balance lines), side from the races
  that learn it, spot the flight master in that town (TaxiNodes) until the
  addon sees where the spell really lands. A town with no flight master
  has no spot here and waits for that landing.

The client's world coordinates are kept as they are: north and west, in
yards, on continent 0 (Eastern Kingdoms) or 1 (Kalimdor), as
C_Map.GetWorldPosFromMapPos gives them.

Tables needed besides: Map, SpellName, SkillLineAbility.

Never edit the output by hand; rerun this when the client's tables change.
"""

import csv
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_package import PRIVATE  # noqa: E402

OUT = Path("Data/Travel.lua")

CONTINENTS = (0, 1)
ALLIANCE, HORDE = 1, 2
LEFT_OUT = ("Transport,", "Generic,", "Quest Path", "zzOLD", "Programmer Isle")

# Where each ride leaves from. "stop" is where the ship itself waits, from
# its path in TaxiPathNode: (path ID, which of its waits). "seen" is
# the boarding spot read off the game's map in play, (UiMap ID, x, y) in
# percent; a spot seen in game beats the tables' row. A dock's sign or
# flight master is no use: they stand up to 320 yards from the ship.
# Each ride has a dock of its own at each end, so two ships at one harbor or
# tower are told apart; the name is the same.
DOCKS = [
    ("auberdine", "Auberdine", "Darkshore", ("stop", (11167, 2))),
    ("auberdineruttheran", "Auberdine", "Darkshore", ("stop", (293, 1))),
    ("menethil", "Menethil Harbor", "Wetlands", ("stop", (292, 0))),
    ("menethilauberdine", "Menethil Harbor", "Wetlands", ("stop", (11167, 0))),
    ("theramore", "Theramore", "Dustwallow Marsh", ("stop", (292, 1))),
    ("ratchet", "Ratchet", "The Barrens", ("stop", (241, 0))),
    ("bootybay", "Booty Bay", "Stranglethorn Vale", ("stop", (241, 1))),
    ("ruttheran", "Rut'theran Village", "Teldrassil", ("stop", (293, 0))),
    ("orgrimmar", "Orgrimmar", "Durotar", ("seen", (1411, 50.8, 13.7))),
    ("orgrimmargromgol", "Orgrimmar", "Durotar", ("seen", (1411, 50.6, 12.8))),
    ("undercity", "Undercity", "Tirisfal Glades", ("seen", (1420, 60.7, 58.8))),
    ("undercitygromgol", "Undercity", "Tirisfal Glades", ("stop", (301, 1))),
    ("gromgol", "Grom'gol", "Stranglethorn Vale", ("stop", (285, 0))),
    ("gromgolundercity", "Grom'gol", "Stranglethorn Vale", ("stop", (301, 0))),
    ("southshore", "Southshore", "Hillsbrad Foothills", ("stop", (11167, 1))),
    ("auberdinestormwind", "Auberdine", "Darkshore", ("stop", (11616, 0))),
    ("stormwindharbor", "Stormwind Harbor", "Stormwind City", ("stop", (11616, 1))),
    ("feathermoon", "Feathermoon Stronghold", "Feralas", ("stop", (303, 0))),
    ("forgottencoast", "The Forgotten Coast", "Feralas", ("stop", (303, 1))),
    ("steamwheedle", "Steamwheedle Port", "Tanaris", ("stop", (11391, 0))),
    ("powderfuse", "Powderfuse Port", "Riverglades", ("stop", (11391, 1))),
    ("dalaran", "Dalaran", "Alterac Mountains", ("stop", (11398, 0))),
    ("valanaardalaran", "Valanaar Skydocks", "Zephras Isle", ("stop", (11398, 1))),
    ("mulgore", "Mulgore", "Mulgore", ("stop", (11457, 0))),
    ("valanaarmulgore", "Valanaar Skydocks", "Zephras Isle", ("stop", (11457, 1))),
]

# { a, b, kind, side, (path ID, which of its waits is a, which is b) }. The
# path gives the ship's loop. The boat from Menethil Harbor goes on by
# Southshore to Auberdine and straight back, so it is three rides. (The tables
# still hold its old path, 295, without Southshore.)
RIDES = [
    ("menethil", "theramore", "boat", "A", (292, 0, 1)),
    ("menethilauberdine", "auberdine", "boat", "A", (11167, 0, 2)),
    ("menethilauberdine", "southshore", "boat", "A", (11167, 0, 1)),
    ("southshore", "auberdine", "boat", "A", (11167, 1, 2)),
    ("stormwindharbor", "auberdinestormwind", "boat", "A", (11616, 1, 0)),
    ("auberdineruttheran", "ruttheran", "boat", "A", (293, 1, 0)),
    ("feathermoon", "forgottencoast", "boat", "A", (303, 0, 1)),
    ("bootybay", "ratchet", "boat", "AH", (241, 1, 0)),
    ("steamwheedle", "powderfuse", "boat", "AH", (11391, 0, 1)),
    ("orgrimmar", "undercity", "zeppelin", "H", (302, 0, 1)),
    ("orgrimmargromgol", "gromgol", "zeppelin", "H", (285, 1, 0)),
    ("undercitygromgol", "gromgolundercity", "zeppelin", "H", (301, 1, 0)),
    ("valanaardalaran", "dalaran", "skycutter", "A", (11398, 1, 0)),
    ("valanaarmulgore", "mulgore", "skycutter", "H", (11457, 1, 0)),
]

# Islands with a boat to the rest of their own continent, where the straight
# line on foot is a swim: a flight master on it, and yards round them.
ISLANDS = [(41, 650)]

# How a ship moves, as the game gives it for every boat and zeppelin
# (30 yards a second, gaining 1 yard a second each second). In
# TaxiPathNode's Flags, 1 is a jump to the next point and 2 a wait.
SHIP_SPEED, SHIP_GAIN = 30.0, 1.0
JUMP, WAIT = 1, 2


# The Deeprun Tram: its map and its two ends, by the zone each opens into.
TRAM_MAP = 369
TRAM_ENDS = [
    ("stormwind", "Stormwind", "Stormwind City"),
    ("ironforge", "Ironforge", "Ironforge"),
]
# The end the tables place: the corpse spot of the tram's map.
TRAM_CORPSE_END = "stormwind"

# The class lines whose "Teleport:" spells take the caster to a town.
TELEPORT_LINES = {237: "Arcane", 574: "Balance"}
TELEPORT_PREFIX = "Teleport: "
ALLIANCE_RACES = (1 << 0) | (1 << 2) | (1 << 3) | (1 << 6)
HORDE_RACES = (1 << 1) | (1 << 4) | (1 << 5) | (1 << 7)


def rows(folder, name):
    with open(Path(folder) / f"{name}.csv", newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def private(text):
    return any(pattern.search(text) for _, pattern in PRIVATE)


def side_of(row):
    flags = int(row["Flags"] or 0)
    side = ""
    if flags & ALLIANCE or int(row["MountCreatureID_1"] or 0):
        side += "A"
    if flags & HORDE or int(row["MountCreatureID_0"] or 0):
        side += "H"
    return side


def zone_of(name):
    return name.split(", ", 1)[1] if ", " in name else name


def read_flights(folder):
    flights = {}
    for row in rows(folder, "TaxiNodes"):
        name = row["Name_lang"].strip()
        continent = int(row["ContinentID"] or -1)
        if not name or name.startswith(LEFT_OUT) or continent not in CONTINENTS:
            continue
        if private(name):
            continue
        side = side_of(row)
        north, west = float(row["Pos_0"]), float(row["Pos_1"])
        if not side or (north == 0 and west == 0):
            continue
        flights[int(row["ID"])] = (name, side, continent, round(north, 1), round(west, 1), zone_of(name))
    return flights


def read_paths(folder, flights):
    """Each flight between kept flight masters: { (from, to): path ID }."""
    paths = {}
    for row in rows(folder, "TaxiPath"):
        a, b = int(row["FromTaxiNode"]), int(row["ToTaxiNode"])
        if a in flights and b in flights and a != b:
            paths.setdefault((a, b), int(row["ID"]))
    return paths


def path_nodes(folder):
    for place in (Path(folder), Path(folder) / "extra"):
        if (place / "TaxiPathNode.csv").exists():
            return rows(place, "TaxiPathNode")
    raise SystemExit("make_travel: no TaxiPathNode.csv beside the tables or in extra/")


def read_lengths(folder, wanted):
    """How far each path goes, in yards, along its points: { path ID: yards }.
    A step to another continent is a jump, not flown, so it adds nothing."""
    points = {}
    for row in path_nodes(folder):
        path = int(row["PathID"])
        if path in wanted:
            points.setdefault(path, []).append((
                int(row["NodeIndex"]), int(row["ContinentID"]),
                float(row["Loc_0"]), float(row["Loc_1"]), float(row["Loc_2"]),
            ))
    lengths = {}
    for path, nodes in points.items():
        nodes.sort()
        yards = 0.0
        for before, after in zip(nodes, nodes[1:]):
            if before[1] == after[1]:
                yards += sum((after[i] - before[i]) ** 2 for i in (2, 3, 4)) ** 0.5
        lengths[path] = round(yards)
    return lengths


def seen_spot(maps, ui_map, x, y):
    """A spot on a zone's map (percent, as the game shows it) in world
    north and west, by the map's corners in UiMapAssignment."""
    row = maps.get(ui_map)
    if not row:
        return None
    north_lo, west_lo = float(row["Region_0"]), float(row["Region_1"])
    north_hi, west_hi = float(row["Region_3"]), float(row["Region_4"])
    north = north_hi - (y / 100) * (north_hi - north_lo)
    west = west_hi - (x / 100) * (west_hi - west_lo)
    return int(row["MapID"]), round(north, 1), round(west, 1)


def ship_points(folder, wanted):
    """The points of each ship's path in order: { path ID: rows }."""
    points = {}
    for row in path_nodes(folder):
        if int(row["PathID"]) in wanted:
            points.setdefault(int(row["PathID"]), []).append(row)
    for path in wanted:
        if path not in points:
            raise SystemExit(f"make_travel: no points for the ship's path {path}")
        points[path].sort(key=lambda row: int(row["NodeIndex"]))
    return points


def spot_of(row):
    return tuple(float(row[f"Loc_{axis}"]) for axis in range(3))


def curve(before, start, end, after, steps=60):
    """Yards along the smooth curve from start to end, which the points on
    either side bend."""
    def at(t):
        return tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                            + (3 * b - a - 3 * c + d) * t ** 3)
                     for a, b, c, d in zip(before, start, end, after))
    spots = [at(step / steps) for step in range(steps + 1)]
    return sum(math.dist(one, two) for one, two in zip(spots, spots[1:]))


def ship_loop(points):
    """The ship's waits in order, [(row, seconds waiting, seconds under way to
    the next wait)], which together are its loop. A path is cut at each jump
    or change of continent, and the ends of each piece only bend
    the curve: the ship is never there."""
    pieces = [[]]
    for row, after in zip(points, points[1:] + [None]):
        pieces[-1].append(row)
        if after and (int(row["Flags"]) & JUMP or row["ContinentID"] != after["ContinentID"]):
            pieces.append([])
    legs = []
    for piece in pieces:
        for index in range(1, len(piece) - 1):
            yards = 0.0
            if index < len(piece) - 2:
                yards = curve(*(spot_of(piece[at]) for at in range(index - 1, index + 3)))
            legs.append((piece[index], yards))
    waits = [index for index, (row, _) in enumerate(legs) if int(row["Flags"]) & WAIT]
    gaining = SHIP_SPEED * SHIP_SPEED / SHIP_GAIN    # yards to reach full speed and stop again
    out = []
    for index, first in enumerate(waits):
        last = waits[(index + 1) % len(waits)]
        yards, at = 0.0, first
        while True:
            yards += legs[at][1]
            at = (at + 1) % len(legs)
            if at == last:
                break
        if yards > gaining:
            seconds = 2 * SHIP_SPEED / SHIP_GAIN + (yards - gaining) / SHIP_SPEED
        else:
            seconds = 2 * math.sqrt(yards / SHIP_GAIN)
        out.append((legs[first][0], int(legs[first][0]["Delay"]), seconds))
    # A loop can start and end in the middle of one wait: two waits with
    # no way between them are one.
    if len(out) > 2 and out[-1][2] < 1:
        last = out.pop()
        out[0] = (out[0][0], last[1] + out[0][1], out[0][2])
    return out


def read_loops(folder):
    """{ (a, b): (loop, there, back, turn) }, seconds: the whole loop, on
    board from a to b, on board from b to a, and from leaving a until it
    leaves b."""
    points = ship_points(folder, {ride[4][0] for ride in RIDES})
    loops = {}
    for a, b, _, _, (path, first, second) in RIDES:
        stops = ship_loop(points[path])
        loop = sum(wait + sail for _, wait, sail in stops)

        def on_board(start, end):
            seconds, at = stops[start][2], (start + 1) % len(stops)
            while at != end:
                seconds += stops[at][1] + stops[at][2]
                at = (at + 1) % len(stops)
            return seconds

        there, back = on_board(first, second), on_board(second, first)
        loops[(a, b)] = tuple(round(value, 1) for value in (loop, there, back, there + stops[second][1]))
    return loops


def read_docks(folder):
    points = ship_points(folder, {ref[0] for _, _, _, (kind, ref) in DOCKS if kind == "stop"})
    maps = {
        int(row["UiMapID"]): row
        for row in rows(folder, "UiMapAssignment")
        if int(row["OrderIndex"] or 0) == 0
    }

    docks = {}
    for key, name, zone, (kind, ref) in DOCKS:
        if kind == "seen":
            spot = seen_spot(maps, *ref)
            if not spot:
                raise SystemExit(f"make_travel: no map for the {name} dock ({kind} {ref})")
            docks[key] = (name,) + spot + (zone,)
            continue
        waits = [row for row in points[ref[0]] if int(row["Flags"]) & WAIT]
        row = waits[ref[1]]
        north, west, _ = spot_of(row)
        docks[key] = (name, int(row["ContinentID"]), round(north, 1), round(west, 1), zone)
    return docks


def read_tram(folder):
    """The tram's ends: { key: (name, zone, continent, north, west) }, the
    spot 0, 0, 0 where the tables don't place it."""
    row = next((r for r in rows(folder, "Map") if int(r["ID"]) == TRAM_MAP), None)
    if not row:
        raise SystemExit(f"make_travel: no Map row {TRAM_MAP} for the tram")
    ends = {}
    for key, name, zone in TRAM_ENDS:
        spot = (0, 0.0, 0.0)
        if key == TRAM_CORPSE_END:
            spot = (int(row["CorpseMapID"]), round(float(row["Corpse_0"]), 1), round(float(row["Corpse_1"]), 1))
            if spot[0] not in CONTINENTS or (spot[1] == 0 and spot[2] == 0):
                raise SystemExit("make_travel: the tram's corpse spot is not on a continent")
        ends[key] = (name, zone) + spot
    return ends


def side_of_races(mask):
    mask = int(mask or 0) & 0xFFFFFFFF
    if mask == 0 or mask == 0xFFFFFFFF:
        return "AH"
    side = ("A" if mask & ALLIANCE_RACES else "") + ("H" if mask & HORDE_RACES else "")
    return side or "AH"


def read_teleports(folder):
    """{ spell: (name, side, continent, north, west, zone) }."""
    names = {int(r["ID"]): r["Name_lang"] for r in rows(folder, "SpellName")}
    nodes = sorted(rows(folder, "TaxiNodes"), key=lambda r: int(r["ID"]))
    teleports = {}
    for row in rows(folder, "SkillLineAbility"):
        spell = int(row["Spell"])
        name = names.get(spell, "")
        if int(row["SkillLine"]) not in TELEPORT_LINES or not name.startswith(TELEPORT_PREFIX):
            continue
        town = name[len(TELEPORT_PREFIX):].strip()
        spot = (0, 0.0, 0.0, town)
        for node in nodes:
            node_name = node["Name_lang"].strip()
            if node_name.split(",")[0].strip() != town or int(node["ContinentID"] or -1) not in CONTINENTS:
                continue
            if not side_of(node):
                continue
            spot = (int(node["ContinentID"]), round(float(node["Pos_0"]), 1), round(float(node["Pos_1"]), 1),
                    zone_of(node_name))
            break
        teleports[spell] = (town, side_of_races(row["RaceMasks_0"])) + spot
    return teleports


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write(build, flights, paths, lengths, docks, loops, tram, teleports):
    out = [
        "-- Blackthornes Farmer -- Data/Travel.lua",
        "-- Generated by tools/make_travel.py from the Forever client's game tables",
        f"-- (build {build}); never edit by hand. Flight masters, flights, docks,",
        "-- rides, the tram and class teleports only, for the arrow's trips",
        "-- (Logic/Travel.lua).",
        "",
        "local _, ns = ...",
        "",
        "ns.TRAVEL_DATA = {",
        f"    build = {lua_string(build)},",
        "",
        "    -- [node] = { name, side, continent, north, west, zone }",
        "    flights = {",
    ]
    for node in sorted(flights):
        name, side, continent, north, west, zone = flights[node]
        out.append(f"        [{node}] = {{ {lua_string(name)}, \"{side}\", {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "", "    -- from, to: one flight a pair.", "    paths = {"]
    for index in range(0, len(paths), 8):
        chunk = paths[index:index + 8]
        out.append("        " + " ".join(f"{a}, {b}," for a, b in chunk))
    out += ["    },", "", "    -- How far each flight above goes, yards, in the same order (0: not known).", "    lengths = {"]
    for index in range(0, len(paths), 12):
        chunk = paths[index:index + 12]
        out.append("        " + " ".join(f"{lengths.get(pair, 0)}," for pair in chunk))
    out += ["    },", "", "    -- [key] = { name, continent, north, west, zone }", "    docks = {"]
    for key in sorted(docks):
        name, continent, north, west, zone = docks[key]
        out.append(f"        {key} = {{ {lua_string(name)}, {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "", "    -- { a, b, kind, side, loop, there, back, turn }: both ways. Seconds: the",
            "    -- ship's whole loop, on board from a to b, from b to a, and from leaving",
            "    -- a until it leaves b.", "    rides = {"]
    for a, b, kind, side, _ in RIDES:
        times = "".join(f", {value}" for value in loops[(a, b)])
        out.append(f"        {{ \"{a}\", \"{b}\", \"{kind}\", \"{side}\"{times} }},")
    out += ["    },", "", "    -- { continent, north, west, yards }: a walk on or off is a swim.", "    islands = {"]
    for node, yards in ISLANDS:
        _, _, continent, north, west, _ = flights[node]
        out.append(f"        {{ {continent}, {north}, {west}, {yards} }},")
    out += ["    },", "",
            "    -- The Deeprun Tram: its map, and each end { key, name, zone, continent, north, west }",
            "    -- An end with no spot is learned in play.",
            "    tram = {", f"        map = {TRAM_MAP},", "        ends = {"]
    for key, _, _ in TRAM_ENDS:
        name, zone, continent, north, west = tram[key]
        if north == 0 and west == 0:
            out.append(f"            {{ \"{key}\", {lua_string(name)}, {lua_string(zone)} }},")
        else:
            out.append(f"            {{ \"{key}\", {lua_string(name)}, {lua_string(zone)}, {continent}, {north}, {west} }},")
    out += ["        },", "    },", "",
            "    -- [spell] = { town, side, continent, north, west, zone }: Mage and Druid teleports;",
            "    -- the spot is the town's flight master until the landing is seen (none: learned).",
            "    teleports = {"]
    for spell in sorted(teleports):
        town, side, continent, north, west, zone = teleports[spell]
        if north == 0 and west == 0:
            out.append(f"        [{spell}] = {{ {lua_string(town)}, \"{side}\" }},")
        else:
            out.append(f"        [{spell}] = {{ {lua_string(town)}, \"{side}\", {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "}", ""]
    OUT.write_text("\n".join(out), encoding="utf-8", newline="\n")


def main(argv):
    if len(argv) != 3:
        raise SystemExit("usage: python tools/make_travel.py <tables> <build>")
    folder, build = argv[1], argv[2]
    flights = read_flights(folder)
    ids = read_paths(folder, flights)
    paths = sorted(ids)
    # A flight master no flight reaches is no use on a trip.
    used = {node for pair in paths for node in pair}
    flights = {node: row for node, row in flights.items() if node in used}
    by_path = read_lengths(folder, set(ids.values()))
    lengths = {pair: by_path[ids[pair]] for pair in paths if ids[pair] in by_path}
    docks = read_docks(folder)
    tram = read_tram(folder)
    teleports = read_teleports(folder)
    loops = read_loops(folder)
    write(build, flights, paths, lengths, docks, loops, tram, teleports)
    print(f"make_travel: {len(flights)} flight masters, {len(paths)} flights "
          f"({len(lengths)} with their real length), {len(docks)} docks, "
          f"{len(teleports)} teleports -> {OUT}")


if __name__ == "__main__":
    main(sys.argv)
