#!/usr/bin/env python3
"""Build the desktop-cat sprites from MrMask's free cat template (see CREDITS.txt).

Run:  python3 gen_sprites.py                  -> writes sprites/*.png
      SPRITE_OUT=/dir python3 gen_sprites.py  -> write somewhere else
All frames face RIGHT (head on the right); shell.qml mirrors them when walking left.
"""
import os, sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "source"))
from pngio import read_png, write_png

SRC = os.path.join(HERE, "source", "mrmask_cat_template.png")
OUT = os.environ.get("SPRITE_OUT") or os.path.join(HERE, "sprites")
W, H = 44, 44                    # keep in sync with spriteW / spriteH in shell.qml
T = (0, 0, 0, 0)

# The published sheet is the 139x193 original scaled by ~4.28 with smoothing.
SCALE, OX, OY = 4.28, 2.5, 0.0
COLS = [(4, 42), (50, 88), (93, 136)]       # orange sit, tabby sit, calico walk
ROWS = [(3, 46), (51, 94), (99, 142), (147, 190)]

def native_grid():
    w, h, px = read_png(SRC)
    cnt = Counter(p for r in px for p in r if p[3] == 255)
    pal = [c for c, n in cnt.most_common(40) if n > 300]
    def snap(p):
        if p[3] < 128: return T
        return min(pal, key=lambda c: sum((a - b) ** 2 for a, b in zip(c[:3], p[:3])))
    sw, sh = int((w - OX) / SCALE), int((h - OY) / SCALE)
    grid = []
    for j in range(sh):
        row = []
        for i in range(sw):
            cx, cy = OX + (i + .5) * SCALE, OY + (j + .5) * SCALE
            votes = Counter(snap(px[min(h - 1, int(cy + dy))][min(w - 1, int(cx + dx))])
                            for dx in (-1, 0, 1) for dy in (-1, 0, 1))
            row.append(votes.most_common(1)[0][0])
        grid.append(row)
    return grid

def crop(g, ci, ri):
    (x0, x1), (y0, y1) = COLS[ci], ROWS[ri]
    return [[g[y][x] for x in range(x0, x1 + 1)] for y in range(y0, y1 + 1)]

def mirror(f): return [list(reversed(r)) for r in f]

def orange_walk(f):
    h, w = len(f), len(f[0])
    def transparent(x, y): return not (0 <= x < w and 0 <= y < h) or f[y][x][3] == 0
    out = [row[:] for row in f]
    for y in range(h):
        for x in range(w):
            if f[y][x][3] == 0: continue
            p = f[y][x][:3]
            if p == (30, 30, 30):
                edge = any(transparent(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                out[y][x] = (189, 68, 29, 255) if edge else (215, 93, 20, 255)
            elif p == (255, 255, 255): out[y][x] = (225, 99, 23, 255)
            elif p in ((241, 110, 25), (52, 52, 52)): out[y][x] = (215, 93, 20, 255)
    seen = set()                 # pure black: big blobs = fur patch, small = eyes/whiskers
    for y in range(h):
        for x in range(w):
            if (x, y) in seen or f[y][x][3] == 0 or f[y][x][:3] != (0, 0, 0): continue
            comp, stack = [], [(x, y)]
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop(); comp.append((cx, cy))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = (cx + dx, cy + dy)
                    if n not in seen and 0 <= n[0] < w and 0 <= n[1] < h \
                            and f[n[1]][n[0]][3] and f[n[1]][n[0]][:3] == (0, 0, 0):
                        seen.add(n); stack.append(n)
            col = (215, 93, 20, 255) if len(comp) > 8 else (28, 28, 28, 255)
            for cx, cy in comp: out[cy][cx] = col
    return out

def place_group(group):
    """Crop a group of frames with ONE shared bounding box (so the body does not
    jitter between frames), then pad onto the WxH canvas: right-aligned, feet on
    the bottom row."""
    fh, fw = len(group[0]), len(group[0][0])
    assert all(len(f) == fh and len(f[0]) == fw for f in group)
    rows = [y for y in range(fh) if any(f[y][x][3] for f in group for x in range(fw))]
    cols = [x for x in range(fw) if any(f[y][x][3] for f in group for y in range(fh))]
    y0, y1, x0, x1 = rows[0], rows[-1], cols[0], cols[-1]
    gh, gw = y1 - y0 + 1, x1 - x0 + 1
    assert gh <= H and gw <= W, (gh, gw)
    out = []
    for f in group:
        canvas = [[T] * W for _ in range(H)]
        for y in range(gh):
            for x in range(gw):
                p = f[y0 + y][x0 + x]
                if p[3]: canvas[H - gh + y][W - gw + x] = p
        out.append(canvas)
    return out

def heart(big):
    R, L = ACCENT, CREAM
    rows = [".rr.rr.", "rRrrrrr", "rrrrrrr", ".rrrrr.", "..rrr..", "...r..."] if big else \
           [".r.r.", "rRrrr", ".rrr.", "..r.."]
    return [[R if c == "r" else L if c == "R" else T for c in r] for r in rows]

def zed():
    Z = LIGHT
    return [[Z if c == "z" else T for c in r] for r in ["zzzz", "..z.", ".z..", "zzzz"]]

A_ = (189, 68, 29, 255)   # outline / dark orange
B_ = (225, 99, 23, 255)   # main orange
C_ = (215, 93, 20, 255)   # shade

def sleep_frame(walk, breathe):
    out = [[T] * W for _ in range(H)]
    def put(x, y, p):
        if 0 <= x < W and 0 <= y < H and p[3]: out[y][x] = p
    # ---- body (no legs), dropped to the floor; back rises 1px when breathing in
    body = {}
    for y in range(22, 34):
        for x in range(W):
            p = walk[y][x]
            if not p[3]: continue
            if x >= 25 and y <= 23: continue          # head
            if y <= 24 and x <= 7: continue           # tail
            body[(x, y)] = p
    shift = 42 - 33
    for (x, y), p in body.items():
        put(x, y + shift - (breathe if y < 30 else 0), p)
    if breathe:                                     # fill the gap the lifted back leaves
        for x in range(W):
            if out[29 + shift - 1][x][3] and not out[29 + shift][x][3]:
                out[29 + shift][x] = out[30 + shift][x] if out[30 + shift][x][3] else B_
    for x in range(4, 40):                          # flat belly outline on the floor
        if out[42][x][3] or out[41][x][3]: out[43][x] = A_
    # ---- tail lying on the floor, curling round the front
    for x in range(6, 24):
        put(x, 42, C_); put(x, 41, B_ if x % 4 else C_); put(x, 40, A_)
    put(5, 41, A_); put(5, 42, A_); put(24, 41, A_); put(24, 42, A_)
    for x in range(5, 25): out[43][x] = A_
    # ---- head resting on the paws
    head = {(x, y): walk[y][x] for y in range(8, 24) for x in range(25, 44) if walk[y][x][3]}
    hs = 17
    for (x, y), p in head.items():
        put(x - 2, y + hs, p)
    # little front paws under the chin
    for px0 in (27, 33):
        for x in range(px0, px0 + 5):
            put(x, 42, B_); put(x, 43, A_)
        put(px0 - 1, 42, A_); put(px0 + 5, 42, A_)
    # round off the rear (left) end of the body, then re-draw its outline
    for y in range(28, 44):
        for x in range(0, 16):
            if out[y][x][3] and ((x + .5 - 16) / 12.5) ** 2 + ((y + .5 - 44) / 14.5) ** 2 > 1:
                out[y][x] = T
    for y in range(28, 44):
        for x in range(0, 16):
            if out[y][x][3] and any(not (0 <= x + dx < W and 0 <= y + dy < H) or not out[y + dy][x + dx][3]
                                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[y][x] = A_
    return out

# ---- held poses, traced from source/held_poses_ref.png (right-hand column) ----
# That picture's pixel grid is 5.05 px; the other sprites in it are 6.316 px per
# pixel, so the held poses are 1.25x finer. They go on a 55x55 canvas, which shows
# at exactly the same size as the 44x44 sprites (55 * 2.4 = 44 * 3 screen px).
HREF = os.path.join(HERE, "source", "held_poses_ref.png")
HW = 55                                  # canvas size in held pixels
HELD_UP = 4                              # held PNGs are stored this many times larger

def upscale(f, k): return [[p for p in r for _ in range(k)] for r in f for _ in range(k)]
HGRAB = (39, 1)                          # head top-centre: where the hand holds it
                                         # (keep in sync with heldGrabX/Y in shell.qml)
HBANDS = [(0, 285), (285, 575), (575, 864)]   # limp, struggling, curled up

def held_frames():
    import random
    w, h, px = read_png(HREF)
    P, OX, OY, X0 = 5.05, 0.57, 0.25, 860
    k0, nx, ny = int((X0 - OX) / P), int((w - OX) / P), int((h - OY) / P)
    def cell(i, j):                      # per-channel median of the cell's centre
        cx, cy = OX + (i + .5) * P, OY + (j + .5) * P
        ps = [px[min(h - 1, int(cy + dy))][min(w - 1, int(cx + dx))] for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
        return tuple(sorted(c[k] for c in ps)[4] for k in range(3))
    g = [[cell(i, j) for i in range(k0, nx)] for j in range(ny)]
    G = len(g[0])
    def bglike(c): return c[0] > 242 and c[1] > 234 and c[2] > 212
    clear, st = set(), [(i, j) for j in range(ny) for i in (0, G - 1)] + [(i, j) for i in range(G) for j in (0, ny - 1)]
    while st:                            # background = cream connected to the border
        i, j = st.pop()
        if (i, j) in clear or not (0 <= i < G and 0 <= j < ny) or not bglike(g[j][i]): continue
        clear.add((i, j)); st += [(i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)]
    cols = [g[j][i] for j in range(ny) for i in range(G) if (i, j) not in clear]
    random.seed(1)                       # 8-colour palette by k-means, deterministic
    cent = random.sample(cols, 8)
    for _ in range(30):
        b = [[] for _ in cent]
        for c in cols: b[min(range(8), key=lambda k: sum((x - y) ** 2 for x, y in zip(c, cent[k])))].append(c)
        cent = [tuple(round(sum(v[t] for v in bb) / len(bb)) for t in range(3)) if bb else cent[k] for k, bb in enumerate(b)]
    # each traced colour -> the nearest colour of the shared palette, so the cat
    # keeps exactly the same colours when it is picked up
    pal = [EYES, DARK, SHADE, MAIN, LIGHT, CREAM]
    near = {c: min(pal, key=lambda z: sum((x - y) ** 2 for x, y in zip(c, z[:3]))) for c in cent}
    def q(c): return near[min(cent, key=lambda z: sum((x - y) ** 2 for x, y in zip(c, z)))]
    frames = []
    for y0, y1 in HBANDS:
        cells = {(i, j): q(g[j][i]) for j in range(ny) for i in range(G)
                 if (i, j) not in clear and y0 <= OY + (j + .5) * P < y1}
        top = min(j for _, j in cells)
        head = [i for i, j in cells if j < top + 20]
        dx = HGRAB[0] - round((min(head) + max(head)) / 2)
        dy = HGRAB[1] - top
        out = [[T] * HW for _ in range(HW)]
        for (i, j), c in cells.items():
            x, y = i + dx, j + dy
            assert 0 <= x < HW and 0 <= y < HW, (x, y)
            out[y][x] = c
        # light specks on the outer edge are the reference's anti-aliasing: clear them
        changed = True
        while changed:
            changed = False
            for y in range(HW):
                for x in range(HW):
                    if out[y][x] in (CREAM, LIGHT) and any(
                            not (0 <= x + dx < HW and 0 <= y + dy < HW) or not out[y + dy][x + dx][3]
                            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                        out[y][x] = T; changed = True
        frames.append(out)
    return frames

# Warm ginger palette
MAIN   = (0xE8, 0x92, 0x42, 255)   # main colour
LIGHT  = (0xFA, 0xD4, 0xA6, 255)   # light support colour
DARK   = (0xC6, 0x62, 0x24, 255)   # dark lines and shadow
CREAM  = (0xFF, 0xF5, 0xE4, 255)   # white space
ACCENT = (0xF4, 0xA6, 0x98, 255)   # small accents
EYES   = (58, 44, 40, 255)         # eyes and whiskers: dark enough to read
SOFT = {
    (225, 99, 23, 255): MAIN,          # main fur
    (215, 93, 20, 255): MAIN,          # soft shade: kept flat so the coat reads clean
    (189, 68, 29, 255): DARK,          # outline
    (180, 81, 21, 255): DARK,          # stripes
    (185, 185, 185, 255): CREAM,       # toes
    (28, 28, 28, 255): EYES,           # eyes, whiskers
}
SHADE = tuple(round(m * .62 + d * .38) for m, d in zip(MAIN, DARK))   # between main and dark

def soften(f):
    f = [[SOFT.get(p, p) for p in r] for r in f]
    h, w = len(f), len(f[0])
    def edge(x, y):              # outside the cat, or on its outline
        return not (0 <= x < w and 0 <= y < h) or not f[y][x][3] or f[y][x] == DARK
    # light from the upper right: shade the underside (2px) and the back/left rim (1px)
    return [[SHADE if p == MAIN and (edge(x, y + 1) or edge(x, y + 2) or edge(x - 1, y)) else p
             for x, p in enumerate(r)] for y, r in enumerate(f)]

def bang():
    Y, K = LIGHT, DARK
    rows = [".kk.", "kYYk", "kYYk", "kYYk", ".kk.", "....", ".kk.", "kYYk", ".kk."]
    return [[Y if c == "Y" else K if c == "k" else T for c in r] for r in rows]

def anger():
    R = ACCENT
    rows = [".R.R.", "RR.RR", ".....", "RR.RR", ".R.R."]
    return [[R if c == "R" else T for c in r] for r in rows]

def main():
    g = native_grid()
    os.makedirs(OUT, exist_ok=True)
    frames = {}
    walks = place_group([orange_walk(crop(g, 2, i)) for i in range(4)])
    sits = place_group([mirror(crop(g, 0, i)) for i in range(4)])
    for i in range(4):
        frames[f"walk{i}"] = walks[i]
        frames[f"sit{i}"] = sits[i]
    frames["sleep0"] = sleep_frame(walks[0], 0)
    frames["sleep1"] = sleep_frame(walks[0], 1)
    for i, f in enumerate(held_frames()):
        # stored 4x (nearest) and drawn smoothed in shell.qml: crisp pixels that
        # stay clean while the cat swings and rotates
        write_png(os.path.join(OUT, f"held{i}.png"), upscale(f, HELD_UP))
    for name, f in frames.items():
        write_png(os.path.join(OUT, name + ".png"), soften(f))
    write_png(os.path.join(OUT, "heart.png"), heart(True))
    write_png(os.path.join(OUT, "heartsmall.png"), heart(False))
    write_png(os.path.join(OUT, "z.png"), zed())
    write_png(os.path.join(OUT, "bang.png"), bang())
    write_png(os.path.join(OUT, "anger.png"), anger())

if __name__ == "__main__":
    main()
