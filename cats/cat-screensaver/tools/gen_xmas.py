#!/usr/bin/env python3
"""Christmas sprites for the cat screensaver: Santa hat, tree, gifts.

Run from the screensaver folder:  python3 -I tools/gen_xmas.py [preview.png]
Writes sprites/hat.png, mousehat.png, tree.png, gifts.png, snowman.png, lamp.png. With a path, also
writes an enlarged preview of the hat on each pose next to the tree and gifts.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio  # noqa: E402

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPR = os.path.join(HERE, "sprites")

C = {
    ".": (0, 0, 0, 0),
    "r": (214, 38, 49, 255),    # hat red
    "R": (240, 80, 80, 255),    # hat highlight
    "d": (150, 18, 36, 255),    # hat shadow
    "w": (246, 246, 242, 255),  # fur trim
    "g": (198, 208, 220, 255),  # trim shadow
    "G": (46, 140, 76, 255),    # tree green
    "L": (78, 176, 98, 255),    # tree light green
    "D": (26, 92, 56, 255),     # tree dark green
    "s": (236, 244, 250, 255),  # snow on branches
    "y": (255, 214, 64, 255),   # star / gold ribbon
    "Y": (255, 246, 170, 255),  # star centre
    "b": (120, 74, 40, 255),    # trunk
    "B": (84, 50, 28, 255),     # trunk shadow
    "1": (204, 40, 52, 255),    # red box
    "2": (150, 24, 40, 255),
    "3": (40, 140, 90, 255),    # green box
    "4": (24, 96, 62, 255),
    "5": (60, 110, 200, 255),   # blue box
    "6": (40, 76, 150, 255),
    "o": (255, 214, 64, 255),   # gold ribbon
    "O": (214, 160, 40, 255),
    "e": (240, 70, 80, 255),    # red ribbon
    "E": (180, 40, 52, 255),
    "S": (246, 249, 255, 255),  # snowman
    "h": (199, 214, 234, 255),  # snowman shade
    "u": (150, 170, 200, 255),  # snowman outline
    "k": (27, 27, 34, 255),     # coal / top hat
    "K": (60, 60, 74, 255),     # top hat highlight
    "n": (240, 138, 36, 255),   # carrot
    "t": (110, 70, 40, 255),    # twig arms
    "m": (42, 47, 58, 255),     # lamp iron
    "M": (78, 86, 102, 255),    # lamp iron highlight
    "l": (255, 233, 168, 255),  # lamp glass
    "Z": (255, 250, 220, 255),  # lamp flame
}

# Faces right like the cat; the tip flops back over the head with a pom-pom.
HAT = [
    "...........rrRR.......",
    ".........rrrrrRRR.....",
    ".......drrrrrrrRRR....",
    ".....ddrrrrrrrrrRRr...",
    "...dddddddrrrrrrrRrr..",
    "..ddd..dddrrrrrrrrrrr.",
    ".www.dddddrrrrrrrrrrr.",
    "wwwwwddddddrrrrrrrrrr.",
    "wwwgwddddddrrrrrrrrrrr",
    ".gggdddddddrrrrrrrrrrr",
    "....wwwwwwwwwwwwwwwwww",
    "....wwwwwwwwwwwwwwwwww",
    "....gwggwwgwwgwwggwwgg",
]
# Where the brim's left end and bottom row land, sprite-local, per pose.
# (Matches HAT_ANCHOR in shell.qml.)
HAT_BRIM_COL, HAT_BRIM_ROW = 4, 12

# Mini hat for the toy mouse: placed at mouse sprite (7, -2), the brim covers
# the ear (cols 9-15, rows 2-3) and leaves the eye and the wind-up key clear.
MOUSE_HAT = [
    "ww....RR.",
    "wwdd.rrRR",
    "..ddrrrrR",
    "...drrrrr",
    "..wwwwwww",
    "..gwwgwwg",
]

GIFTS = [
    "..........eE.Ee.............",
    "...........eEe..............",
    "....1111111eo111111.........",
    "....2111111oo111112.........",
    "....2111111oo111112..oO.Oo..",
    "....oooooooooooooo2...oOo...",
    "....OOOOOOOOOOOOOO2.555o5556",
    "....2111111oo111112.555o5556",
    "...33333e333E333336.ooooooo6",
    "...43333e333E333334.OOOOOOO6",
    "...eeeeeeeeeeeeeee4.555o5556",
    "...EEEEEEEEEEEEEEE4.555o5556",
    "...43333e333E333334.666O6666",
    "...44444E444E444444.........",
]


def tree():
    """A tall tree with baked-in baubles. Returns (pixels, light positions)."""
    w, h, cx = 71, 104, 35
    g = [["." for _ in range(w)] for _ in range(h)]
    inside = [[False] * w for _ in range(h)]

    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            g[y][x] = c

    star = ["...y...", "...y...", "yyyYyyy", ".yyYyy.", "..yYy..", ".yy.yy.", ".y...y."]
    for y, row in enumerate(star):
        for x, c in enumerate(row):
            if c != ".":
                put(cx - 3 + x, y, c)
    tiers = [(7, 30, 1, 15), (24, 57, 5, 25), (49, 90, 8, 34)]
    for top, bot, h0, h1 in tiers:
        for y in range(top, bot + 1):
            half = round(h0 + (h1 - h0) * (y - top) / (bot - top))
            for x in range(cx - half, cx + half + 1):
                rel = (x - cx) / max(half, 1)
                c = "L" if rel < -0.4 else ("D" if rel > 0.4 else "G")
                if rel > 0.15 and (x * 7 + y * 3) % 11 == 0:
                    c = "D"
                if rel < -0.1 and (x * 5 + y * 3) % 13 == 0:
                    c = "L"
                put(x, y, c)
                inside[y][x] = True
            # snow resting on the left slope
            if (y - top) % 6 in (0, 1, 2):
                put(cx - half, y, "s")
                put(cx - half + 1, y, "s")
        for x in range(cx - h1, cx + h1 + 1):     # jagged hem
            if (x - cx) % 4 in (1, 2):
                put(x, bot + 1, "D")
                inside[bot + 1][x] = True
    for y in range(91, 102):
        for x in range(cx - 5, cx + 6):
            put(x, y, "B" if x >= cx + 3 else "b")
    # baubles
    for bx, by, c in [(30, 20, "e"), (42, 40, "o"), (24, 45, "5"), (38, 64, "e"), (20, 72, "o"),
                      (50, 78, "5"), (32, 84, "e"), (14, 86, "5"), (55, 54, "o"), (28, 33, "5")]:
        for dx, dy in [(0, 0), (1, 0), (0, 1), (1, 1)]:
            put(bx + dx, by + dy, c)
        put(bx, by, "w")
    # garland lights: one sagging string across each tier
    lights = []
    for top, bot, h0, h1 in tiers:
        for frac in (0.45, 0.85):
            y0 = top + (bot - top) * frac
            for x in range(3, w - 3, 5):
                y = round(y0 + 6 * ((x - cx) / h1) ** 2 - 3 * (x - cx) / h1)
                if 0 <= y < h and inside[y][x] and x > 0 and inside[y][x - 1] and x < w - 1 and inside[y][x + 1]:
                    lights.append((x, y))
    return [[C[c] for c in row] for row in g], lights


def snowman():
    """Faces right, like the cat. Returns pixels (46x66)."""
    w, h, cx = 46, 66, 22
    g = [["." for _ in range(w)] for _ in range(h)]

    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            g[y][x] = c

    for cy, r in [(52, 13), (33, 9.5), (17, 7.5)]:            # bottom, middle, head
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            for x in range(int(cx - r) - 1, int(cx + r) + 2):
                dx, dy = x + 0.5 - cx - 0.5, y + 0.5 - cy
                d = (dx * dx + dy * dy) ** 0.5
                if d > r:
                    continue
                c = "u" if d > r - 1 else ("h" if dx > r * 0.3 and dy > -r * 0.4 or dy > r * 0.7 else "S")
                put(x, y, c)
    for x in range(cx - 9, cx + 10):                             # top hat
        put(x, 9, "k"); put(x, 10, "k")
    for y in range(0, 9):
        for x in range(cx - 5, cx + 6):
            put(x, y, "K" if x == cx - 4 else "k")
    for x in range(cx - 5, cx + 6):
        put(x, 7, "e"); put(x, 8, "E")
    for x, y in [(cx + 2, 15), (cx + 5, 15)]:                    # eyes
        put(x, y, "k"); put(x, y + 1, "k")
    for i, ln in enumerate([5, 4, 2]):                           # carrot
        for x in range(ln):
            put(cx + 6 + x, 18 + i, "n" if i < 2 else "O")
    for x in (cx + 1, cx + 3, cx + 5):                           # smile
        put(x, 21 + (1 if x == cx + 3 else 0), "k")
    for y in range(24, 28):                                      # scarf
        for x in range(cx - 8, cx + 9):
            put(x, y, "3" if (x + y) % 4 < 2 else "e")
    for y in range(28, 38):
        for x in range(cx - 7, cx - 3):
            put(x, y, "3" if (y // 2) % 2 else "e")
    for x in range(cx - 7, cx - 3, 2):
        put(x, 38, "e")
    for y in (31, 35, 40, 45):                                   # buttons
        put(cx + 2, y, "k"); put(cx + 3, y, "k")
    for i in range(10):                                          # twig arms
        put(cx - 9 - i, 32 - i * 3 // 4, "t")
        put(cx + 9 + i, 32 - i * 3 // 4, "t")
    put(cx - 15, 25, "t"); put(cx - 16, 24, "t"); put(cx + 15, 25, "t"); put(cx + 16, 24, "t")
    for x in range(cx - 6, cx + 5):                              # snow on the hat
        put(x, 0, "s")
    return [[C[c] for c in row] for row in g]


LAMP = [
    "......mm......",
    ".....mMMm.....",
    "...ssssssss...",
    "..mmmmmmmmmm..",
    "...mlllllmm...",
    "...mlZZZlmm...",
    "...mlZZZlmm...",
    "...mllZllmm...",
    "...mlllllmm...",
    "..mmmmmmmmmm..",
    "....mmmmmm....",
    ".....mMmm.....",
] + [".....mMmm....."] * 62 + [
    "....mmMmmm....",
    "....mMMmmm....",
    "...mmMMmmmm...",
    "..mmmMMmmmmm..",
    "..mmmmmmmmmm..",
]


def from_ascii(rows):
    w = max(len(r) for r in rows)
    return [[C[(r + "." * w)[x]] for x in range(w)] for r in rows]


def blit(dst, src, ox, oy):
    for y, row in enumerate(src):
        for x, p in enumerate(row):
            if p[3] and 0 <= oy + y < len(dst) and 0 <= ox + x < len(dst[0]):
                dst[oy + y][ox + x] = p


def main():
    hat, gifts = from_ascii(HAT), from_ascii(GIFTS)
    tr, lights = tree()
    print("tree lights:", ",".join("[%d,%d]" % p for p in lights))
    pngio.write_png(os.path.join(SPR, "hat.png"), hat)
    pngio.write_png(os.path.join(SPR, "gifts.png"), gifts)
    sm, lamp = snowman(), from_ascii(LAMP)
    pngio.write_png(os.path.join(SPR, "snowman.png"), sm)
    pngio.write_png(os.path.join(SPR, "lamp.png"), lamp)
    mhat = from_ascii(MOUSE_HAT)
    pngio.write_png(os.path.join(SPR, "mousehat.png"), mhat)
    pngio.write_png(os.path.join(SPR, "tree.png"), tr)
    if len(sys.argv) < 2:
        return
    if len(sys.argv) > 2:                                        # second preview: snowman and lamp
        W2, H2, s2 = 90, 84, 5
        cv = [[(16, 26, 52, 255)] * W2 for _ in range(H2)]
        blit(cv, lamp, 4, 0)
        blit(cv, sm, 30, H2 - 66)
        pngio.write_png(sys.argv[2], [[p for p in row for _ in range(s2)] for row in cv for _ in range(s2)])
    anchors = {"sit0": (27, 4), "sit2": (27, 4), "walk0": (27, 12), "walk2": (26, 12), "sleep0": (25, 29)}
    W, H, s = 5 * 50 + 80 + 34, 112, 4
    canvas = [[(16, 26, 52, 255)] * W for _ in range(H)]
    for i, (name, (hx, hy)) in enumerate(anchors.items()):
        _, _, cat = pngio.read_png(os.path.join(SPR, name + ".png"))
        ox, oy = 4 + i * 50, 62
        blit(canvas, cat, ox, oy)
        blit(canvas, hat, ox + hx - 1 - HAT_BRIM_COL, oy + hy + 2 - HAT_BRIM_ROW)
    blit(canvas, tr, 5 * 50 + 4, 4)
    for x, y in lights:
        canvas[4 + y][5 * 50 + 4 + x] = (255, 240, 150, 255)
    blit(canvas, gifts, 5 * 50 + 60, 106 - 14)
    _, _, mouse = pngio.read_png(os.path.join(SPR, "mouse0.png"))
    blit(canvas, mouse, 4, 20)
    blit(canvas, mhat, 4 + 7, 20 - 2)
    big = [[p for p in row for _ in range(s)] for row in canvas for _ in range(s)]
    pngio.write_png(sys.argv[1], big)


main()
