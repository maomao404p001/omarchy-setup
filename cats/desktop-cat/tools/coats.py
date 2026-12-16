#!/usr/bin/env python3
"""Other coats for the cat: tuxedo, white and calico.

Every frame is recoloured from the ginger frames in ../sprites (which already
share one coat, see cat-screensaver/tools/unify_coat.py), so the new cats move
exactly like the ginger one. Writes ../sprites-<coat>/ and, for the frames the
screensaver uses, ../../cat-screensaver/sprites-<coat>/.

  python3 coats.py            all three
  python3 coats.py calico     just one
"""
import math, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "source"))
from pngio import read_png, write_png

PET = os.path.join(HERE, "..")
SAVER = os.path.join(HERE, "..", "..", "cat-screensaver")
FRAMES = ["walk0", "walk1", "walk2", "walk3", "sit0", "sit1", "sit2", "sit3", "sleep0", "sleep1"]
HELD = ["held0", "held1", "held2"]

# ginger palette the frames are drawn in
O = (232, 146, 66, 255); M = (219, 128, 55, 255); D = (198, 98, 36, 255)
K = (58, 44, 40, 255); W = (255, 245, 228, 255)

# each coat region: (coat, shade, outline, inner line)
REGION = {
    "white":  ((246, 243, 238, 255), (224, 218, 210, 255), (150, 140, 136, 255), (205, 198, 190, 255)),
    "orange": (O, M, D, D),
    "black":  ((64, 62, 72, 255), (50, 48, 57, 255), (14, 12, 18, 255), (36, 34, 42, 255)),
}
EYE_ON_BLACK = (222, 206, 120, 255)      # closed eyes drawn light where the fur is black
WHISKER_ON_BLACK = (226, 226, 222, 255)

# where the face is in the held frames (55 grid): eye row, face centre
HELD_FACE = {"held0": (15, 45, 38, 48), "held1": (12, 45, 39, 48), "held2": (15, 44, 38, 47)}

def family(name):
    return "held" if name.startswith("held") else name.rstrip("0123456789")

def opaque(px, x, y):
    return 0 <= y < len(px) and 0 <= x < len(px[0]) and px[y][x][3] > 0

def dark(p):
    return p[3] > 0 and sum(p[:3]) < 400 and p not in (D,)

def face(px, name):
    """(eye row, left eye x, right eye x, centre x)"""
    if name in HELD_FACE:
        ey, cx, lx, rx = HELD_FACE[name]
        return ey, lx, rx, cx
    for y, row in enumerate(px):
        xs = [x for x, p in enumerate(row) if p == K]
        runs, cur = [], []
        for x in xs:
            if cur and x != cur[-1] + 1:
                runs.append(cur); cur = []
            cur.append(x)
        if cur: runs.append(cur)
        runs = [r for r in runs if len(r) == 3]
        if len(runs) >= 2:
            lx, rx = runs[0][0], runs[1][0]
            return y, lx, rx, (lx + rx + 3) // 2
    raise SystemExit("no face in " + name)

def stripe_cells(ey, cx):
    return {(cx - 2, ey - 4), (cx, ey - 4), (cx + 2, ey - 4), (cx - 2, ey - 3), (cx, ey - 3), (cx + 2, ey - 3), (cx, ey - 2)}

def ell(x, y, cx, cy, rx, ry, wobble=0.0, seed=0):
    """Inside an ellipse; with wobble its edge waves, so a patch looks like fur, not a sticker."""
    dx, dy = (x - cx) / rx, (y - cy) / ry
    r = 1.0
    if wobble:
        a = math.atan2(dy, dx)
        r += wobble * (0.6 * math.sin(3 * a + seed) + 0.4 * math.sin(5 * a + 2.3 * seed))
    return dx * dx + dy * dy <= r * r

# ---- where each colour goes, per coat ----

def tail(fam, x, y):
    if fam == "walk": return y <= 22 and x < 22
    if fam == "sit": return x < 18 and y < 29
    if fam == "held": return x < 24 and y > 38
    return False

def calico(fam, x, y, f):
    ey, lx, rx, cx = f
    in_head = y <= ey + 6 and x >= lx - 6
    if in_head:
        if y < ey and x <= cx - 1: return "orange"          # back of the head and that ear
        if y < ey - 3 and x >= cx + 2: return "black"       # the front ear
        return "white"
    if tail(fam, x, y): return "black"
    # patches: (colour, centre x, centre y, radius x, radius y, seed); the black one
    # sits over the orange one where they meet, as on a real calico
    blobs = {
        "walk":  [("black", 23, 25, 7, 4, 1), ("orange", 10, 28, 7, 6, 4), ("orange", 30, 27, 3, 3, 2)],
        "sit":   [("black", 26, 23, 6, 5, 1), ("orange", 19, 37, 7, 6, 4), ("orange", 33, 30, 3, 3, 2)],
        "sleep": [("black", 19, 33, 6, 3, 1), ("orange", 9, 37, 6, 5, 4)],
        "held":  [("black", 33, 28, 6, 5, 1), ("orange", 30, 41, 6, 6, 4)],
    }[fam]
    for colour, bx, by, rxx, ryy, seed in blobs:
        if ell(x, y, bx, by, rxx, ryy, 0.22, seed): return colour
    return "white"

def tuxedo(fam, x, y, f):
    ey, lx, rx, cx = f
    # white blaze up between the eyes, white muzzle and chin
    if cx - 1 <= x <= cx + 1 and ey - 3 <= y <= ey: return "white"
    if ey + 1 <= y <= ey + 6 and cx - 4 <= x <= cx + 4: return "white"
    # a rounded white bib on the chest, narrowing to a point at the bottom
    bib = {
        "walk":  lambda: y >= ey + 5 and ell(x, y, cx + 1, ey + 8, 6, 7, 0.1, 2),
        "sit":   lambda: y >= ey + 5 and ell(x, y, cx, ey + 12, 6, 10, 0.1, 2),
        "sleep": lambda: y >= ey + 5 and x >= cx - 9,
        "held":  lambda: y >= ey + 5 and ell(x, y, cx - 1, ey + 9, 5, 6, 0.1, 2),
    }[fam]()
    if bib: return "white"
    return "black"

def white(fam, x, y, f):
    return "white"

COATS = {"tuxedo": tuxedo, "white": white, "calico": calico}

# ---- recolour ----

def recolour(name, coat, src_dir):
    w, h, big = read_png(os.path.join(src_dir, name + ".png"))
    scale = 4 if name.startswith("held") else 1          # held frames are stored 4x
    n = w // scale
    px = [[tuple(big[y * scale + (scale // 2)][x * scale + (scale // 2)]) for x in range(n)] for y in range(n)]
    fam = family(name)
    f = face(px, name)
    ey, lx, rx, cx = f
    stripes = stripe_cells(ey, cx)
    eyes = {(x, ey) for x in list(range(lx, lx + 3)) + list(range(rx, rx + 3))}
    if name.startswith("held"):
        # the held poses have wider eyes, one row deep at the corners
        eyes = {(x, y) for y in (ey, ey + 1) for x in range(lx - 1, rx + 6) if px[y][x] == K}
    where = COATS[coat]
    out = [r[:] for r in px]
    for y in range(n):
        for x in range(n):
            p = px[y][x]
            if not p[3]: continue
            region = where(fam, x, y, f)
            coatc, shade, edge, inner = REGION[region]
            if p == O: out[y][x] = coatc
            elif p == M: out[y][x] = shade
            elif p == D:
                if (x, y) in stripes:
                    out[y][x] = inner if region == "orange" else coatc       # tabby stripes only on orange
                elif any(not opaque(px, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    out[y][x] = edge
                else:
                    out[y][x] = inner
            elif p == K and region == "black":
                out[y][x] = EYE_ON_BLACK if (x, y) in eyes else WHISKER_ON_BLACK
            # socks (W), the nose and anything else stay as they are
    if scale > 1:
        out = [[out[y // scale][x // scale] for x in range(w)] for y in range(h)]
    return out

def main():
    coats = sys.argv[1:] or list(COATS)
    for coat in coats:
        for d, names in ((PET, FRAMES + HELD), (SAVER, FRAMES)):
            dst = os.path.join(d, "sprites-" + coat)
            os.makedirs(dst, exist_ok=True)
            for name in names:
                write_png(os.path.join(dst, name + ".png"), recolour(name, coat, os.path.join(PET, "sprites")))
        print(coat, "ok")
    # the desktop cat's eating pose is cut from each coat's walk0
    subprocess.run([sys.executable, "-B", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gen_eat.py")], check=True)

if __name__ == "__main__":
    main()
