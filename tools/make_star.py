"""Draw Media/SkillUpStar.tga, the marker the Profit list puts on a craft that
raises your skill and turns a profit.

The art is generated rather than hand-drawn so it can be adjusted and rebuilt:
change a number here, run `python tools/make_star.py`, commit the result.

make_frame_art.py renders and writes the file.
"""

import math
import os

import make_frame_art as art

SIZE = 64

OUTER = 30.0
INNER = OUTER * 0.42          # classic five-point proportions
RIM = 0.90                    # the fill is this fraction of the full star

# Gold, lit from above: the same accent the rest of the UI is built from at the
# bottom, brightened towards the top so the star reads as metal rather than a
# flat blob.
TOP_FILL = (1.000, 0.925, 0.690)
BOTTOM_FILL = (0.784, 0.643, 0.302)
RIM_COLOR = (0.286, 0.208, 0.075)


def star_points(scale):
    """Ten alternating outer/inner vertices, first point straight up.

    Centred on the bounding box rather than on the geometry: a star pointing up
    reaches further above its centre than below it, and centring on the centre
    leaves it visibly sitting low in its square.
    """
    outer, inner = OUTER * scale, INNER * scale
    cx = SIZE / 2.0
    # Rows run downwards, so the top point is at -90 degrees, and the star is
    # nudged down by half the difference between how far it reaches above its
    # centre and how far below.
    cy = SIZE / 2.0 + (outer - outer * math.cos(math.radians(36))) / 2.0

    points = []
    for index in range(10):
        angle = math.radians(-90 + index * 36)
        radius = outer if index % 2 == 0 else inner
        points.append((cx + radius * math.cos(angle), cy + radius * math.sin(angle)))
    return points


def main():
    full, core = star_points(1.0), star_points(RIM)
    # The gradient runs down the star's own height, not the image's, so the
    # highlight sits on the top point.
    reach = OUTER * math.cos(math.radians(36))
    top = SIZE / 2.0 + (OUTER - reach) / 2.0 - OUTER

    def shade(x, y):
        if not art.inside(full, x, y):
            return None
        if not art.inside(core, x, y):
            return RIM_COLOR + (1,)
        return art.mix(TOP_FILL, BOTTOM_FILL, (int(y) - top) / (OUTER + reach)) + (1,)

    art.OUT = os.path.join(art.ROOT, "Media")
    art.render("SkillUpStar", SIZE, SIZE, shade)


if __name__ == "__main__":
    main()
