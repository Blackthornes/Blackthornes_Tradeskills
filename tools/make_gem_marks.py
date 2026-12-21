"""Draw the family of small marks: Media/Frame/MarkFold.tga (the fold
gem's bar), MarkRing.tga (the See-Through button's ring), MarkLockShut.tga
and MarkLockOpen.tga (Farmer's Lock Panels gem) and their small versions
MarkLockShutSmall.tga and MarkLockOpenSmall.tga (no keyhole, for a gem 17
across or less), MarkSwapJoin.tga and MarkSwapSplit.tga (the swap gem: one
window, two windows), ChevronDown.tga and ChevronRight.tga (a drop-down's
arrow), UpgradeArrow.tga (a gain: better gear),
UpgradeBadge.tga (the same arrow with a dark edge, for an item's icon),
MarkClose.tga (a small button's X), MarkSearch.tga (a search box's glass)
and MarkCheck.tga (a menu's picked line).

    python tools/make_gem_marks.py

Every mark is drawn on a grid of 24 squares across the gem, with one stroke
three squares wide (the close X's weight; the swap gem's windows are a
little thinner, see window) and round ends. Each file is
white with a soft alpha edge and spans the whole gem, so the game lays it
over the gem and tints it: the gem's own ink in the house look, the close
X's white in the glass look. Shape, not only color, shows a state: the
lock's shackle sits down when shut and lifts with its right leg free when
open; the See-Through ring is empty when off and has its left half filled
in gold when on (HouseKit.PaintSee shows the gold).

Blackthornes UI's tools/make_glass_art.py draws its fold and lock marks
and its right chevron from the same shapes, so the marks match in every
addon; Butler's tools/make_mark_art.py (the upgrade and check cells)
does the same. Our own drawing,
uncompressed 32-bit TGA, first row at the top. The same file in all five
Blackthornes addons. Rerun it rather than editing a TGA.
"""

import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Media", "Frame")

SIZE = 64            # pixels across the file, the whole gem
GRID = 24.0          # squares across the gem
STROKE = 3.0         # the close X's weight, in squares
HALF = STROKE / 2
SAMPLES = 4          # per side, so 16 samples a pixel


def tga_bytes(width, height, rows, light=None):
    """An uncompressed 32-bit TGA, top row first. rows: lists of alphas.
    light: how white each pixel is, 0 to 255; all white when left out."""
    header = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                    width & 255, width >> 8, height & 255, height >> 8, 32, 0x28])
    body = bytearray()
    for y, row in enumerate(rows):
        for x, alpha in enumerate(row):
            white = 255 if light is None else light[y][x]
            body += bytes([white, white, white, alpha])
    return header + bytes(body)


def render(cover):
    """Sample cover(u, v) -> True or False, in squares, over each pixel."""
    rows = []
    for py in range(SIZE):
        row = []
        for px in range(SIZE):
            hits = 0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    u = (px + (sx + 0.5) / SAMPLES) * GRID / SIZE
                    v = (py + (sy + 0.5) / SAMPLES) * GRID / SIZE
                    if cover(u, v):
                        hits += 1
            row.append(round(255 * hits / (SAMPLES * SAMPLES)))
        rows.append(row)
    return rows


def disc(u, v, cx, cy, r):
    return math.hypot(u - cx, v - cy) <= r


def capsule(u, v, ax, ay, bx, by, half=HALF):
    """Within `half` of the segment a-b: a stroke with round ends."""
    dx, dy = bx - ax, by - ay
    length = dx * dx + dy * dy
    t = 0.0 if length == 0 else max(0.0, min(1.0, ((u - ax) * dx + (v - ay) * dy) / length))
    return math.hypot(u - (ax + t * dx), v - (ay + t * dy)) <= half


def rounded(u, v, x0, y0, x1, y1, r):
    """Inside a box with its corners rounded by r."""
    if not (x0 <= u <= x1 and y0 <= v <= y1):
        return False
    qu = min(max(u, x0 + r), x1 - r)
    qv = min(max(v, y0 + r), y1 - r)
    return math.hypot(u - qu, v - qv) <= r


def fold(u, v):
    """The fold gem's bar, about as wide as the lock's body."""
    return capsule(u, v, 6.75, 12, 17.25, 12)


def ring(u, v):
    """See-Through: a ring, a little thinner than the stroke so the gold
    half fits inside it."""
    return abs(math.hypot(u - 12, v - 12) - 5.6) <= 1.3


# The shackle's legs stand this far either side of the middle: wide enough
# that the hole under a shut shackle stays clear down to a gem 14 pixels
# across.
LEG = 3.25


def lock(shut, keyhole=True):
    """One body for both, a little shorter than a square so the solid
    shape weighs about as much as the strokes, with a small keyhole cut
    clear. The shackle is an arch on two legs: down into the body when
    shut; lifted when open, its top as far in from the gem's edge as the
    other marks', its right leg ending in a round end three squares over
    the body."""
    top = 9.0 if shut else 6.5
    left, right = 12 - LEG, 12 + LEG

    def cover(u, v):
        if rounded(u, v, 6.5, 12.5, 17.5, 19.75, 1.75):
            if keyhole and (disc(u, v, 12, 15.5, 1.15) or rounded(u, v, 11.45, 15.5, 12.55, 17.8, 0.3)):
                return False
            return True
        if v <= top and abs(math.hypot(u - 12, v - top) - LEG) <= HALF:
            return True
        if abs(u - left) <= HALF and top <= v <= 13.5:
            return True
        if shut:
            return abs(u - right) <= HALF and top <= v <= 13.5
        return (abs(u - right) <= HALF and top <= v <= 8.0) or disc(u, v, right, 8.0, HALF)
    return cover


WALL = 2.0           # a window's edge in the swap marks


def window(u, v, x0, y0, x1, y1, left=WALL):
    """A window: a box with its inside cut clear, its corners only just
    rounded. `left` makes that side wider, for a rail.

    The one place the stroke is thinner than three squares: two windows
    have four walls across one gem, and at three the insides close up at
    the smallest size and the pair reads as 00.

    No corner is more than 8.5 squares from the middle: the glass gem is
    16.3 across under a mark 22 across, so its face ends at 8.9."""
    return (rounded(u, v, x0, y0, x1, y1, 0.9)
            and not (x0 + left < u < x1 - WALL and y0 + WALL < v < y1 - WALL))


def swap_join(u, v):
    """The swap gem on an addon's own window: the one window, wide, with
    its rail of buttons filled in down the left."""
    return window(u, v, 5.2, 6.7, 18.8, 17.3, left=5.0)


def swap_split(u, v):
    """The swap gem on the one window: two tall windows side by side, a
    clear gap between them."""
    return window(u, v, 4.9, 6.8, 11.25, 17.2) or window(u, v, 12.75, 6.8, 19.1, 17.2)


def chevron_down(u, v):
    """An open V, its tip down: a drop-down's arrow."""
    return capsule(u, v, 6, 9, 12, 15) or capsule(u, v, 12, 15, 18, 9)


def chevron_right(u, v):
    """The same V turned to point right: a menu that opens beside."""
    return capsule(u, v, 9, 6, 15, 12) or capsule(u, v, 15, 12, 9, 18)


def triangle(u, v, ax, ay, bx, by, cx, cy):
    def side(px, py, qx, qy):
        return (qx - px) * (v - py) - (qy - py) * (u - px)
    a, b, c = side(ax, ay, bx, by), side(bx, by, cx, cy), side(cx, cy, ax, ay)
    return (a >= 0 and b >= 0 and c >= 0) or (a <= 0 and b <= 0 and c <= 0)


def upgrade(u, v):
    """Better gear: a solid arrow pointing up, a wide head on a shaft two
    strokes wide, the shaft's foot rounded. Butler's bag mark for an
    upgrade is the same shape (tools/make_mark_art.py there)."""
    if triangle(u, v, 12, 2.6, 20.6, 11.6, 3.4, 11.6):
        return True
    return rounded(u, v, 9, 11.0, 15, 21.0, HALF)


def close(u, v):
    """The X on a small button: the close X's shape, about as wide as the
    fold bar, so a row's minus, plus and X weigh the same."""
    return (capsule(u, v, 7.8, 7.8, 16.2, 16.2) or capsule(u, v, 16.2, 7.8, 7.8, 16.2))


def search(u, v):
    """A magnifying glass: a ring and a short handle down to the right.
    Blackthornes UI's search box has the same one, from the same numbers
    (magnifier in its tools/make_glass_art.py, on a grid of 32)."""
    if 4.5 <= math.hypot(u - 9.75, v - 9.75) <= 7.5:
        return True
    return capsule(u, v, 15, 15, 19.875, 19.875)


def check(u, v):
    """The travel arrow's check (Media/Arrow/Check.tga), white, so a menu
    can tint it."""
    return capsule(u, v, 4.4, 12.9, 9.7, 18.2) or capsule(u, v, 9.7, 18.2, 19.8, 6.6)


# The dark line round UpgradeBadge, in squares: about one pixel at 14 to 16
# across. Black stays black when the game tints the picture.
EDGE = 1.5


def edged(cover):
    """The same shape with a dark line round it: (light, dark) covers."""
    ring = [(EDGE * math.cos(a * math.pi / 8), EDGE * math.sin(a * math.pi / 8)) for a in range(16)]

    def outer(u, v):
        return cover(u, v) or any(cover(u + x, v + y) for x, y in ring)
    return outer


MARKS = {
    "MarkFold": fold,
    "MarkRing": ring,
    "MarkLockShut": lock(True),
    "MarkLockOpen": lock(False),
    "MarkLockShutSmall": lock(True, keyhole=False),
    "MarkLockOpenSmall": lock(False, keyhole=False),
    "MarkSwapJoin": swap_join,
    "MarkSwapSplit": swap_split,
    "ChevronDown": chevron_down,
    "ChevronRight": chevron_right,
    "UpgradeArrow": upgrade,
    "MarkClose": close,
    "MarkSearch": search,
    "MarkCheck": check,
}

# White inside a dark edge.
EDGED = {
    "UpgradeBadge": upgrade,
}


def main(argv):
    os.makedirs(OUT, exist_ok=True)
    for name, cover in sorted(MARKS.items()):
        with open(os.path.join(OUT, name + ".tga"), "wb") as handle:
            handle.write(tga_bytes(SIZE, SIZE, render(cover)))
    for name, cover in sorted(EDGED.items()):
        inside, whole = render(cover), render(edged(cover))
        light = [[round(255 * i / w) if w else 0 for i, w in zip(a, b)] for a, b in zip(inside, whole)]
        with open(os.path.join(OUT, name + ".tga"), "wb") as handle:
            handle.write(tga_bytes(SIZE, SIZE, whole, light))
    print("wrote %d marks to Media/Frame/" % (len(MARKS) + len(EDGED)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
