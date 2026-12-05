"""Draw Media/OneSettings/*.tga, the emblem in the one Settings window's left
column (UI/OneSettings.lua), from the owner's own icon, split in two:

    python tools/make_emblem_art.py <emblem-ring.png> <emblem-center.png>

Ring.tga is the thorn ring, which turns; Center.tga is the B, which stays;
Disc.tga is the dark round plate behind both. The art is never redrawn: the
two pictures are only scaled to 256 px, a size the game can load. The same
file in all five Blackthornes addons.
"""

import os
import sys

from PIL import Image, ImageDraw

SIZE = 256
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media", "OneSettings")


def save(image, name):
    os.makedirs(OUT, exist_ok=True)
    image.save(os.path.join(OUT, name + ".tga"))


def scaled(path):
    image = Image.open(path).convert("RGBA")
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def disc():
    # Drawn four times larger, then shrunk, for a smooth edge.
    big = SIZE * 4
    image = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.ellipse((4, 4, big - 5, big - 5), fill=(0x4A, 0x3C, 0x24, 255))
    draw.ellipse((10, 10, big - 11, big - 11), fill=(29, 29, 26, 255))
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def main(argv):
    if len(argv) != 3:
        print(__doc__)
        return 1
    save(scaled(argv[1]), "Ring")
    save(scaled(argv[2]), "Center")
    save(disc(), "Disc")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
