#!/usr/bin/env python3
"""A dried fish (小魚乾) for feeding, facing left, in three stages as it is eaten:
fish0 whole, fish1 half gone, fish2 just the bones. Writes sprites/fish*.png."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "source"))
from pngio import write_png

PAL = {
    ".": (0, 0, 0, 0),
    "o": (52, 58, 72, 255),      # outline
    "b": (112, 128, 150, 255),   # blue-grey back
    "s": (190, 202, 214, 255),   # silver side
    "w": (236, 240, 244, 255),   # shine
    "k": (20, 22, 28, 255),      # eye
    "g": (214, 196, 150, 255),   # bone
    "y": (150, 132, 96, 255),    # bone shade
}
WHOLE = [
    "...ooooooooo....oo",
    "..obbbbbbbbbo..obo",
    ".okbbbbbbbbbboobbo",
    "obwsssssssssssbbo.",
    ".osssssssssssoobbo",
    "..ooooooooooo..obo",
    "................oo",
]
HALF = [
    "........ooo.....oo",
    "......oobbbo...obo",
    ".....ogybbbbooobbo",
    "..ggggyssssssbbbo.",
    ".....ogysssssoobbo",
    "......oooo.....obo",
    "................oo",
]
BONES = [
    "................oo",
    "...g.g.g.g.g...oyo",
    "..ygggggggggggggyo",
    ".y.g.g.g.g.g.g.yo.",
    "................yo",
    "................oo",
    "..................",
]
for i, rows in enumerate((WHOLE, HALF, BONES)):
    write_png(os.path.join(HERE, "..", "sprites", f"fish{i}.png"), [[PAL[c] for c in r] for r in rows])
print("ok")
