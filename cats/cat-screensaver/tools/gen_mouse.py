#!/usr/bin/env python3
"""Draw the toy mouse sprites (facing right) -> ../sprites/mouse0.png, mouse1.png."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from pngio import write_png

PAL = {
    ".": (0, 0, 0, 0),
    "o": (58, 50, 60, 255),     # outline
    "g": (150, 146, 158, 255),  # felt grey
    "l": (196, 192, 204, 255),  # highlight
    "d": (116, 112, 126, 255),  # belly shade
    "p": (236, 138, 158, 255),  # pink ear / nose
    "k": (24, 22, 28, 255),     # eye
    "t": (214, 110, 132, 255),  # string tail
    "w": (240, 220, 120, 255),  # wind-up key
}

BODY = [
    "......w...........",
    ".....www...oo.....",
    "......w...oppo....",
    "......o.ooooppo...",
    "....oogglllggoo...",
    "...oggglllgggkoo..",
    "..ogggggllggggppo.",
    "..oggggggggggggoo.",
    "...oddddddddddoo..",
]
FEET = [
    [".t..oo..oo..oo....",
     "t.................",
     ".tt..............."],
    ["..t..oo..oo..oo...",
     "..t...............",
     "...tt............."],
]

def frame(feet):
    rows = BODY + feet
    # tail starts at the body's back end
    rows = [r for r in rows]
    rows[7] = "tt" + rows[7][2:]
    return [[PAL[c] for c in r] for r in rows]

out = os.path.join(HERE, "..", "sprites")
for i, f in enumerate(FEET):
    write_png(os.path.join(out, f"mouse{i}.png"), frame(f))
print("ok", len(BODY) + 3, "x", len(BODY[0]))
