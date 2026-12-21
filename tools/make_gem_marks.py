"""Draw the marks on the small round gems: Media/Frame/MarkFold.tga (the
fold gem's bar), MarkRing.tga (the See-Through button's ring) and
MarkLockShut.tga and MarkLockOpen.tga (Farmer's Lock Panels gem).

    python tools/make_gem_marks.py

Every mark is drawn on a grid of 24 squares across the gem, with one stroke
three squares wide (the close X's weight) and round ends. Each file is
white with a soft alpha edge and spans the whole gem, so the game lays it
over the gem and tints it: the gem's own ink in the house look, the close
X's white in the glass look. Shape, not only color, shows a state: the
lock's shackle sits down when shut and lifts with its right leg free when
open; the See-Through ring is empty when off and has its left half filled
in gold when on (HouseKit.PaintSee shows the gold).

Blackthornes UI's tools/make_glass_art.py draws its fold and lock marks
from the same numbers, so the gems match in every addon. Our own drawing,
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


def tga_bytes(width, height, rows):
    """An uncompressed 32-bit TGA, top row first. rows: lists of alphas."""
    header = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                    width & 255, width >> 8, height & 255, height >> 8, 32, 0x28])
    body = bytearray()
    for row in rows:
        for alpha in row:
            body += bytes([255, 255, 255, alpha])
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


def lock(shut):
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
            if disc(u, v, 12, 15.5, 1.15) or rounded(u, v, 11.45, 15.5, 12.55, 17.8, 0.3):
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


MARKS = {
    "MarkFold": fold,
    "MarkRing": ring,
    "MarkLockShut": lock(True),
    "MarkLockOpen": lock(False),
}


def main(argv):
    os.makedirs(OUT, exist_ok=True)
    for name, cover in sorted(MARKS.items()):
        with open(os.path.join(OUT, name + ".tga"), "wb") as handle:
            handle.write(tga_bytes(SIZE, SIZE, render(cover)))
    print("wrote %d marks to Media/Frame/" % len(MARKS))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
