#!/usr/bin/env python3
"""Give every cat frame the same coat, so the cat looks like one cat in every pose.

Reads the desktop cat's frames (~/.local/share/desktop-cat/sprites) and writes the
screensaver's copies (../sprites). The sitting frames came with forehead stripes,
white toes, a soft outline and a black nose; the walking and sleeping frames had
none of that. Here every frame gets: a dark outline, three tabby stripes on the
forehead, white socks, and a pink nose.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from pngio import read_png, write_png

# SRC holds the original frames. To make them afresh (needs MrMask's sheet, see
# CREDITS.txt):  SPRITE_OUT=/tmp/orig python3 ../../desktop-cat/gen_sprites.py
# then:          COAT_SRC=/tmp/orig python3 unify_coat.py            (screensaver)
#                COAT_SRC=/tmp/orig COAT_OUT=../../desktop-cat/sprites python3 unify_coat.py
SRC = os.environ.get("COAT_SRC") or os.path.expanduser("~/.local/share/desktop-cat/sprites.orig-20261216")
OUT = os.environ.get("COAT_OUT") or os.path.join(HERE, "..", "sprites")

O = (232, 146, 66, 255)   # coat
M = (219, 128, 55, 255)   # mid shade
D = (198, 98, 36, 255)    # dark: outline and stripes
K = (58, 44, 40, 255)     # eyes, mouth
W = (255, 245, 228, 255)  # socks
NOSE_OLD = [(139, 106, 93, 255)]
PINK = (178, 26, 46, 255)

def opaque(px, x, y):
    return 0 <= y < len(px) and 0 <= x < len(px[0]) and px[y][x][3] > 0

def outline_dark(px):
    """Every coat pixel on the silhouette's edge becomes the dark outline colour."""
    out = [r[:] for r in px]
    for y in range(len(px)):
        for x in range(len(px[0])):
            p = px[y][x]
            if p[3] and p in (O, M) and any(not opaque(px, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[y][x] = D
    return out

def dark(p):
    return p[3] > 0 and sum(p[:3]) < 400

def find_eyes(px):
    """Row and left x of each eye: the first row with two runs of 3 dark pixels."""
    for y, row in enumerate(px):
        xs = [x for x, p in enumerate(row) if dark(p)]
        runs, cur = [], []
        for x in xs:
            if cur and x != cur[-1] + 1:
                runs.append(cur); cur = []
            cur.append(x)
        if cur: runs.append(cur)
        runs = [r for r in runs if len(r) == 3]
        if len(runs) >= 2:
            return y, runs[0][0], runs[1][0]
    return None

def face(px):
    e = find_eyes(px)
    if not e: return None
    ey, lx, rx = e
    for x in list(range(lx, lx + 3)) + list(range(rx, rx + 3)):
        px[ey][x] = K                # one eye colour everywhere
    return ey, lx, rx, (lx + rx + 3) // 2   # centre of the face (the nose column)

def stripes(px):
    """Three short tabby stripes on the forehead, centred between the eyes."""
    f = face(px)
    if not f: return
    ey, lx, rx, cx = f
    # clear any old forehead mark first
    for y in range(ey - 5, ey - 1):
        for x in range(cx - 3, cx + 4):
            if opaque(px, x, y) and px[y][x] == D and all(opaque(px, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[y][x] = O
    for dy, xs in ((-4, (-2, 0, 2)), (-3, (-2, 0, 2)), (-2, (0,))):
        for dx in xs:
            x, y = cx + dx, ey + dy
            if opaque(px, x, y) and px[y][x] in (O, M):
                px[y][x] = D

def nose(px):
    f = face(px)
    if not f: return
    ey, lx, rx, cx = f
    # a little pink triangle: three pixels wide just under the eye line, one below
    for x in (cx - 1, cx, cx + 1):
        if opaque(px, x, ey + 2) and px[ey + 2][x] in (O, M):
            px[ey + 2][x] = PINK
    if opaque(px, cx, ey + 3):
        px[ey + 3][cx] = PINK

def socks(px, rows):
    """Paint the inside of the feet white on the bottom `rows` rows."""
    h = len(px)
    for y in range(h - 1 - rows, h - 1):
        for x in range(len(px[0])):
            if px[y][x] in (O, M):
                px[y][x] = W

def sit_socks(px):
    # sitting frames already have white toes on the bottom rows; make them match the
    # walking socks (two rows) where a paw is
    h = len(px)
    for x in range(len(px[0])):
        if px[h - 2][x] == W and opaque(px, x, h - 3) and px[h - 3][x] in (O, M):
            px[h - 3][x] = W

# The held (picked-up) frames are traced in another style at 55x55 (stored 4x).
# Their faces and paws are placed by hand: eye row and face centre, nose pixels,
# and boxes (x0, y0, x1, y1) around the tip of each paw.
HELD = {
    "held0": dict(eye=(15, 45), nose=[(45, 17), (46, 17)], paws=[(39, 33, 41, 35), (45, 33, 47, 35), (28, 48, 30, 50), (38, 46, 40, 48)]),
    "held1": dict(eye=(12, 45), nose=[(45, 16), (46, 16)], paws=[(49, 27, 53, 29), (40, 29, 44, 31), (44, 44, 48, 46), (31, 51, 35, 53)]),
    "held2": dict(eye=(15, 44), nose=[(45, 18), (44, 19), (45, 19)], paws=[(46, 26, 48, 28)]),
}

def fix_held(name):
    w, h, big = read_png(os.path.join(SRC, name + ".png"))
    n = w // 4
    px = [[tuple(big[y * 4 + 1][x * 4 + 1]) for x in range(n)] for y in range(n)]
    spec = HELD[name]
    ey, cx = spec["eye"]
    for dy, xs in ((-4, (-2, 0, 2)), (-3, (-2, 0, 2)), (-2, (0,))):
        for dx in xs:
            x, y = cx + dx, ey + dy
            if px[y][x] in (O, M):
                px[y][x] = D
    for x, y in spec["nose"]:
        px[y][x] = PINK
    for x0, y0, x1, y1 in spec["paws"]:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if px[y][x] in (O, M):
                    px[y][x] = W
    out = [[px[y // 4][x // 4] for x in range(w)] for y in range(h)]
    write_png(os.path.join(OUT, name + ".png"), out)

def snap(px):
    """Stray colours in the source art (sit3 has two) become the nearest coat colour."""
    pal = (O, M, D, K, W)
    for row in px:
        for x, p in enumerate(row):
            if p[3] and p not in pal and sum(p[:3]) >= 120:
                row[x] = min(pal, key=lambda c: sum((a - b) ** 2 for a, b in zip(c[:3], p[:3])))

def fix(name):
    w, h, px = read_png(os.path.join(SRC, name + ".png"))
    px = [[tuple(p) for p in row] for row in px]
    snap(px)
    if name.startswith("sit"):
        sit_socks(px)
    px = outline_dark(px)
    stripes(px)
    nose(px)
    if name.startswith("walk"):
        socks(px, 2)
    elif name.startswith("sleep"):
        # front paws tucked under the chest
        e = find_eyes(px)
        y = h - 2
        for x0 in (e[1] - 1, e[2] - 1):          # two paws, under each eye
            for x in range(x0, x0 + 4):
                if px[y][x] in (O, M):
                    px[y][x] = W
    write_png(os.path.join(OUT, name + ".png"), px)

for n in ["walk0", "walk1", "walk2", "walk3", "sit0", "sit1", "sit2", "sit3", "sleep0", "sleep1"]:
    fix(n)
if os.path.exists(os.path.join(SRC, "held0.png")) and os.environ.get("COAT_HELD", "1") == "1":
    for n in HELD:
        if os.path.exists(os.path.join(OUT, n + ".png")) or OUT.endswith("desktop-cat/sprites"):
            fix_held(n)
print("ok")
