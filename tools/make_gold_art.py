"""Draw the two small pieces of Goblin Gold's bar: Media/Frame/GoldGem.tga, the
gold diamond at each end of the bar and on each tenth, and
Media/Frame/GoldSparkle.tga, the four-point star that breathes at the end of
the gold and twinkles along it.

The art is generated rather than hand-drawn so it can be adjusted and rebuilt:
change a number here, run `python tools/make_gold_art.py`, commit the result.
Never edit the TGAs by hand.

make_frame_art.py renders and writes the files.
"""

import math

import make_frame_art as art

SIZE = 32

# The gem: gold lit from the top left, a pale rim and a bright facet, the same
# gold the rest of the UI is built from.
GEM_LIGHT = (1.000, 0.925, 0.690)
GEM_DARK = (0.560, 0.400, 0.140)
GEM_RIM = (1.000, 0.910, 0.660)
GEM_RADIUS = 14.0
GEM_RIM_WIDTH = 1.6

# The sparkle is near white, so the code can tint it and add it as light.
SPARK_ARMS = 15.0
SPARK_WAIST = 2.2


# Both shapes are drawn round (0, 0), y running downwards.
def gem(x, y):
    # A diamond: |x| + |y| under the radius.
    reach = abs(x) + abs(y)
    if reach > GEM_RADIUS:
        return (0, 0, 0, 0)
    if reach > GEM_RADIUS - GEM_RIM_WIDTH:
        return GEM_RIM + (1,)
    # Lit from the top left: the upper left facets bright, the lower right deep.
    light = 0.5 + 0.5 * (-(x + y) / GEM_RADIUS)
    color = art.mix(GEM_DARK, GEM_LIGHT, max(0, min(1, light)))
    # A small bright facet near the top.
    if abs(x + 3) + abs(y + 4) < 3.2:
        color = art.mix(color, (1, 1, 1), 0.7)
    return color + (1,)


def sparkle(x, y):
    # Four thin arms that taper to points, and a soft round core.
    distance = math.hypot(x, y)
    arm = 0.0
    for ax, ay in ((abs(x), abs(y)), (abs(y), abs(x))):
        if ax < SPARK_ARMS:
            width = SPARK_WAIST * (1 - ax / SPARK_ARMS)
            if ay < width:
                arm = max(arm, (1 - ay / max(width, 0.01)) * (1 - ax / SPARK_ARMS) ** 0.5)
    core = max(0.0, 1 - distance / 5.0)
    alpha = max(arm, core)
    if alpha <= 0:
        return (0, 0, 0, 0)
    return (1.0, 0.97, 0.86, alpha)


def main():
    half = SIZE / 2
    art.render("GoldGem", SIZE, SIZE, lambda x, y: gem(x - half, y - half))
    art.render("GoldSparkle", SIZE, SIZE, lambda x, y: sparkle(x - half, y - half))


if __name__ == "__main__":
    main()
