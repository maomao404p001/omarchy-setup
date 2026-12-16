#!/usr/bin/env python3
"""The eating pose, made from the standing frame (sprites/walk0.png, facing right):
the cat crouches (the upper legs are folded away, so the body sits 7 rows lower)
and drops its head a further few rows towards the floor in front of its paws.
eat0 and eat1 differ by one row of the head, which reads as chewing.
Writes eat0.png and eat1.png into sprites/ and every sprites-<coat>/, each from its own walk0.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "source"))
from pngio import read_png, write_png

SPR = os.path.join(HERE, "..", "sprites")
T = (0, 0, 0, 0)
CROUCH = 7          # rows of upper leg folded away
NECK_X = 25         # the head is everything right of this ...
HEAD_BOTTOM = 21    # ... and above this row, in walk0

def make(d, head_drop):
    w, h, px = read_png(os.path.join(d, "walk0.png"))
    px = [[tuple(p) for p in r] for r in px]
    keep = h - 8                                   # the paws: the bottom 8 rows stay where they are
    body = [[T] * w for _ in range(h)]
    for y in range(h):
        src = y if y >= keep else y - CROUCH       # everything above the paws moves down
        if 0 <= src < h:
            for x in range(w):
                if src <= HEAD_BOTTOM and x >= NECK_X:
                    continue                       # the head is placed separately
                body[y][x] = px[src][x]
    for y in range(HEAD_BOTTOM + 1):               # the head, lower still
        for x in range(NECK_X, w):
            p = px[y][x]
            ty = y + CROUCH + head_drop
            if p[3] and 0 <= ty < h:
                body[ty][x] = p
    return body

import glob
for d in [SPR] + sorted(glob.glob(SPR.rstrip("/") + "-*")):
    for i, drop in enumerate((5, 6)):
        write_png(os.path.join(d, f"eat{i}.png"), make(d, drop))
print("ok")
