#!/usr/bin/env python3
"""Holiday sprites for the cat screensaver (Christmas has its own: gen_xmas.py).

Run from anywhere:  python3 -I tools/gen_holidays.py [preview.png]
Writes sprites/holiday/*.png. With a path, also writes an enlarged sheet of them all.

Hats are 22x13 like the Santa hat, with the brim on rows 10-12 from column 4,
so they sit on the head where it does. Toys standing in for the mouse are 18x12.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio  # noqa: E402

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(HERE, "sprites", "holiday")

C = {
    ".": (0, 0, 0, 0),
    # reds and golds (New Year, lanterns)
    "r": (214, 38, 49, 255), "R": (240, 84, 76, 255), "d": (150, 18, 36, 255),
    "y": (255, 206, 64, 255), "Y": (255, 240, 160, 255), "o": (214, 150, 36, 255),
    # greens (pomelo, zongzi, leaves)
    "g": (126, 178, 70, 255), "G": (176, 214, 96, 255), "e": (70, 120, 46, 255),
    "E": (40, 82, 36, 255),
    # browns (string, boat, mooncake)
    "b": (150, 96, 50, 255), "B": (104, 62, 30, 255), "c": (214, 156, 84, 255),
    "C": (240, 196, 120, 255),
    # Halloween
    "p": (92, 52, 140, 255), "P": (132, 84, 186, 255), "k": (28, 22, 36, 255),
    "K": (64, 52, 80, 255), "n": (240, 128, 30, 255), "N": (255, 178, 70, 255),
    "m": (186, 86, 20, 255), "f": (255, 236, 120, 255),
    # pinks (Valentine)
    "h": (236, 64, 110, 255), "H": (255, 130, 160, 255), "j": (170, 30, 70, 255),
    # whites and greys
    "w": (250, 248, 240, 255), "s": (210, 214, 224, 255), "u": (150, 160, 180, 255),
    # blues (dragon boat water, dragon)
    "a": (60, 150, 200, 255), "A": (120, 200, 236, 255), "z": (30, 96, 150, 255),
}


def from_ascii(rows):
    w = max(len(r) for r in rows)
    for r in rows:
        assert len(r) == w, (len(r), w, r)
    return [[C[ch] for ch in r] for r in rows]


# ---------------- hats (22x13) ----------------

CAP = [  # New Year: a red skullcap with a gold knot on top
    "......................",
    "......................",
    "............yy........",
    "...........yYYy.......",
    "............yy........",
    "........rrrrrRRRr.....",
    "......rrrrrrrrRRRr....",
    ".....rrrrrrrrrrrRRr...",
    "....drrrrrrrrrrrrrRr..",
    "....drrrrrrrrrrrrrrr..",
    "....yyyyyyyyyyyyyyyyy.",
    "....oyyyyyyyyyyyyyyyo.",
    "....oooooooooooooooooo",
]
POMELO = [  # Mid-Autumn: a pomelo-peel hat, as children wear in Taiwan
    "............e.........",
    "...........eEe........",
    "..........ggeG........",
    ".........eg..G........",
    ".......ggggGGGGG......",
    "......gggggGGGGGG.....",
    ".....egggggggGGGGG....",
    "....eggggggggggGGGG...",
    "....eggggggggggggGG...",
    "....eegggggggggggggg..",
    "....wwwwwwwwwwwwwwwwww",
    "....swwwwwwwwwwwwwwwws",
    "....ssssssssssssssssss",
]
WITCH = [  # Halloween: a witch's hat, tip bent back
    "kK....................",
    ".kKK..................",
    "..kkKK................",
    "...kkkKK..............",
    "....kkkkKK............",
    ".....kkkkkKK..........",
    "......kkkkkkKK........",
    "......kkkkkkkkK.......",
    "......pppppPPPPP......",
    "......kkkkkkkkkkK.....",
    "..kkkkkkkkkkkkkkkkkkK.",
    ".kkkkkkkkkkkkkkkkkkkkK",
    "..KKKKKKKKKKKKKKKKKKK.",
]
HEARTBAND = [  # Valentine: a headband with a heart on a spring
    "...........HH.HH......",
    "..........hHHhHHh.....",
    "..........hhhhhhh.....",
    "...........hhhhh......",
    "............jhj.......",
    ".............j........",
    ".............s........",
    "............s.........",
    ".............s........",
    "............s.........",
    "......................",
    "....jjjjjjjjjjjjjjjjjj",
    "....hhhhhhhhhhhhhhhhhh",
]

# ---------------- toys standing in for the mouse (18x12) ----------------

ENVELOPE = [  # New Year: a red envelope (hongbao)
    "..................",
    ".rrrrrrrrrrrrrrrd.",
    ".rRrrrrrrrrrrrrrd.",
    ".rrrrrrryyrrrrrrd.",
    ".rrrrrryYYyrrrrrd.",
    ".rrrrrryYYyrrrrrd.",
    ".rrrrrrryyrrrrrrd.",
    ".rrrrrrrrrrrrrrrd.",
    ".ryyyyyyyyyyyyyyd.",
    ".rrrrrrrrrrrrrrrd.",
    ".ddddddddddddddd..",
    "..................",
]
ZONGZI = [  # Dragon Boat: a rice dumpling in bamboo leaves, tied with string
    "........b.........",
    "........b.........",
    "........e.........",
    ".......egG........",
    "......eggGG.......",
    ".....egggggG......",
    "....ebbbbbbbb.....",
    "...eggggggggGG....",
    "..eggggggggggGG...",
    ".egggggggggggggG..",
    "eEEEEEEEEEEEEEEEe.",
    "..................",
]

# ---------------- scenery ----------------

LANTERN = [  # 14x20 red lantern with gold caps and tassel
    "......oo......",
    "......oo......",
    "....oyyyyo....",
    "..rrrrrrrrrr..",
    ".rrRrrrrrrrrd.",
    "rrRRrryyrrrrrd",
    "rrRrrryYyrrrrd",
    "rrRrryYYYyrrrd",
    "rrRrrryYyrrrrd",
    "rrRrrrryrrrrrd",
    "rrRrrrrrrrrrrd",
    ".rrrrrrrrrrrd.",
    "..rrrrrrrrrr..",
    "....oyyyyo....",
    "......yy......",
    ".....yyyy.....",
    ".....yoyy.....",
    ".....yyoy.....",
    "......yy......",
    "......y.......",
]
SKYLANTERN = [  # 8x10 paper sky lantern, glowing
    ".YYYYYY.",
    "YffffffY",
    "YffffffY",
    "yffYYffy",
    "yfYYYYfy",
    "yffYYffy",
    "yffffffy",
    ".yyyyyy.",
    "..oNNo..",
    "...NN...",
]
FIRECRACKERS = None  # drawn below

JACK = [  # 16x14 jack-o'-lantern; the face is lit
    ".......ee.......",
    "......eE........",
    "...nnnnnnnnnn...",
    "..nnNnnnnnnNnn..",
    ".nnNnnnnnnnnNnn.",
    "nnNnffnnnnffnNnn",
    "nnNffffnnffffnnm",
    "nnNnnnnnnnnnnnnm",
    "nnnnnnnffnnnnnnm",
    "nnnfnnffffnnfnnm",
    "nnnfffffffffffnm",
    ".nnnffnffnffnnm.",
    "..mnnnnnnnnnnm..",
    "...mmmmmmmmmm...",
]
BAT = [  # 12x6
    "k..........k",
    "kk..k..k..kk",
    "kkk.kkkk.kkk",
    "kkkkkkkkkkkk",
    ".kk.kkkk.kk.",
    "......kk....",
]
ROSE = [  # 16x26 bouquet of three roses
    "......hhH.......",
    "....hhjhHH......",
    "...hjhhjhH..hH..",
    "...hhjjhhh.hjHH.",
    "....hhhhh.hhjhH.",
    ".hH..eee..hhhhh.",
    "hhjH..e....hhh..",
    "hjhhH.e....eee..",
    "hhjhh.e....e....",
    ".hhh..e...e.....",
    "..eee.e..e......",
    "....eGe.e.......",
    ".....eeGe.......",
    "......ee........",
    ".....sweew......",
    "....swwwwww.....",
    "....sswhwws.....",
    "...sswhhhwws....",
    "...sswwhwwws....",
    "...ssswwwwws....",
    "....ssswwws.....",
    ".....ssswws.....",
    "......sssw......",
    "......jhhj......",
    ".....jhhhhj.....",
    "......j..j......",
]
HEART = [  # 7x6
    ".hh.hh.",
    "hHHhhhh",
    "hHhhhhh",
    ".hhhhh.",
    "..hhh..",
    "...h...",
]
COIN = [  # 5x5 gold coin with a square hole
    ".yyy.",
    "yYyyo",
    "yy.yo",
    "yyyoo",
    ".ooo.",
]
SMALLENV = [  # 5x7 falling red envelope
    "rrrrd",
    "rRrrd",
    "rryrd",
    "ryYyd",
    "rryrd",
    "rrrrd",
    "ddddd",
]
WEB = None  # drawn below
TANGYUAN = [  # 22x12 bowl of glutinous rice balls
    "......................",
    ".......ww...hw........",
    "....wwwwww.hhhh.ww....",
    "...wwwswwwwhhhhwwww...",
    "..aaaaaaaaaaaaaaaaaa..",
    ".aAAAAAAAAAAAAAAAAAAa.",
    ".awwwwwwwwwwwwwwwwwwa.",
    "..aAAAAAAAAAAAAAAAAa..",
    "...awwwwwwwwwwwwwwa...",
    "....aaaaaaaaaaaaaa....",
    "......zzzzzzzzzz......",
    "......................",
]
MOONCAKE = [  # 18x10 two mooncakes
    "...ccccc..........",
    ".cCCCCCCCc..ccccc.",
    "cCcCcCcCcCcCCCCCCc",
    "cCCyCCCyCCcCcCcCcC",
    "cCcCcCcCcCcCCyCCCc",
    "cCCCCCCCCCcCcCcCcc",
    "bcccccccccbCCCCCCb",
    ".bbbbbbbbb.bcccccb",
    "............bbbbb.",
    "..................",
]
POMELO_FRUIT = [  # 12x11 a pomelo, pear-shaped, yellow-green, with a leaf
    ".....b......",
    ".....bee....",
    "....GGeEe...",
    "...GGGgg....",
    "..GGGgggg...",
    ".GGgggggggg.",
    "GGggggggggge",
    "GGggggggggge",
    "Gggggggggge.",
    ".eggggggge..",
    "...eeeeee...",
]
PUMPKIN_SMALL = [  # 10x8
    "....e.....",
    "..nnennn..",
    ".nNnnnNnn.",
    "nNnnnnnNnm",
    "nNnnnnnnnm",
    "nnnnnnnnnm",
    ".nnnnnnnm.",
    "..mmmmmm..",
]


def firecrackers():
    """10x44: a string of red crackers on a cord, with a gold knot on top."""
    w, h = 10, 44
    px = [[C["."]] * w for _ in range(h)]
    for y in range(0, h):
        px[y][4] = C["b"] if y < 6 else px[y][4]
    for y in range(1, 5):
        for x in range(3, 7):
            px[y][x] = C["y"] if (x + y) % 2 else C["o"]
    y = 6
    side = 0
    while y + 4 <= h:
        x0 = 0 if side == 0 else 5
        for dy in range(4):
            for dx in range(5):
                c = "r" if dx < 4 else "d"
                if dx == 1: c = "R"
                if dy == 0 and dx in (1, 2): c = "y"
                px[y + dy][x0 + dx] = C[c]
        px[y + 1][4 if side == 0 else 5] = C["b"]
        side ^= 1
        y += 3
    return px


def web():
    """30x30 corner spider web (top-left corner), threads only."""
    n = 30
    px = [[C["."]] * n for _ in range(n)]
    s = C["s"]
    for a in (0, 22.5, 45, 67.5, 90):
        r = math.radians(a)
        for t in range(n * 2):
            x, y = int(t * math.cos(r) / 1.42), int(t * math.sin(r) / 1.42)
            if x < n and y < n: px[y][x] = s
    for R in (8, 15, 22, 28):
        for i in range(5 * R):
            a = math.pi / 2 * i / (5 * R)
            sag = 1 + 0.12 * math.sin(a * 8)   # threads sag between spokes
            x, y = int(R * sag * math.cos(a)), int(R * sag * math.sin(a))
            if 0 <= x < n and 0 <= y < n: px[y][x] = s
    return px


def moon(n=48, rabbit=True):
    """A full moon with soft craters and, faintly, the Jade Rabbit pounding medicine."""
    px = [[C["."]] * n for _ in range(n)]
    c = (n - 1) / 2
    base, shade, deep = (255, 236, 176, 255), (240, 214, 150, 255), (222, 192, 128, 255)
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c)
            if d <= c + 0.3:
                px[y][x] = base if d < c - 3 else shade
    for cx, cy, r in ((14, 15, 4), (31, 12, 3), (35, 30, 5), (18, 34, 3), (26, 22, 2)):
        for y in range(n):
            for x in range(n):
                if px[y][x][3] and math.hypot(x - cx, y - cy) <= r:
                    px[y][x] = shade
    if rabbit:
        RAB = [
            "..d.d.......",
            "..d.d.......",
            "..ddd....b..",
            ".dddd...b...",
            "ddddd..b....",
            ".ddddddb....",
            "..ddddd.....",
            "..dd.dd.BB..",
            ".........BB.",
        ]
        for y, row in enumerate(RAB):
            for x, ch in enumerate(row):
                if ch != ".":
                    px[20 + y][17 + x] = deep
    return px


def dragonboat():
    """72x20 dragon boat with rowers' paddles, facing right."""
    rows = [
        "....................................................................zz..",
        "..................................................................zzaz..",
        ".................................................................zaAaz..",
        "................................................................zaAAzk..",
        "...............................................................zaaaaay..",
        "..........................................................yyyzaaaaaaz...",
        ".........................................................yrrrzaazz.....",
        "...yy....................................................yrrrzaz.......",
        "..yrry..b......b......b......b......b......b......b......yrrzaz........",
        ".yrrrrry.b......b......b......b......b......b......b.....yrzaz.........",
        "yrrRrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrzz.........",
        "yrRrryrryrryrryrryrryrryrryrryrryrryrryrryrryrryrryrryrryrrrd..........",
        ".yrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrd...........",
        "..ddddddddddddddddddddddddddddddddddddddddddddddddddddddddd.............",
        "..........b......b......b......b......b......b......b...................",
        "...........b......b......b......b......b......b......b..................",
        "............bb.....bb.....bb.....bb.....bb.....bb.....bb................",
        "........................................................................",
        "........................................................................",
        "........................................................................",
    ]
    w = max(len(r) for r in rows)
    return from_ascii([r.ljust(w, ".") for r in rows])


def main():
    os.makedirs(OUT, exist_ok=True)
    sprites = {
        "cap": from_ascii(CAP), "pomelo": from_ascii(POMELO), "witch": from_ascii(WITCH),
        "heartband": from_ascii(HEARTBAND),
        "envelope": from_ascii(ENVELOPE), "zongzi": from_ascii(ZONGZI),
        "lantern": from_ascii(LANTERN), "skylantern": from_ascii(SKYLANTERN),
        "firecrackers": firecrackers(), "jack": from_ascii(JACK), "bat": from_ascii(BAT),
        "rose": from_ascii(ROSE), "heart": from_ascii(HEART), "coin": from_ascii(COIN),
        "smallenv": from_ascii(SMALLENV), "web": web(), "tangyuan": from_ascii(TANGYUAN),
        "mooncake": from_ascii(MOONCAKE), "pumpkin": from_ascii(PUMPKIN_SMALL), "pomelofruit": from_ascii(POMELO_FRUIT),
        "moon": moon(), "boat": dragonboat(),
    }
    for name, px in sprites.items():
        pngio.write_png(os.path.join(OUT, name + ".png"), px)
    # Particles are drawn square and at their image's size: these copies are
    # already enlarged (crisp, no smoothing) and padded square, centred.
    for name, scale in (("smallenv", 6), ("coin", 6), ("skylantern", 8), ("bat", 8), ("heart", 6)):
        src = sprites[name]
        big = [[p for p in row for _ in range(scale)] for row in src for _ in range(scale)]
        n = max(len(big), len(big[0]))
        sq = [[C["."]] * n for _ in range(n)]
        oy, ox = (n - len(big)) // 2, (n - len(big[0])) // 2
        for y, row in enumerate(big):
            for x, q in enumerate(row):
                sq[oy + y][ox + x] = q
        pngio.write_png(os.path.join(OUT, "p_" + name + ".png"), sq)
    if len(sys.argv) > 1:   # preview sheet: every sprite 4x on a dark ground, in a row
        s = 4
        tiles = [[[p for p in row for _ in range(s)] for row in px for _ in range(s)] for px in sprites.values()]
        H = max(len(t) for t in tiles) + 8
        W = sum(len(t[0]) + 8 for t in tiles)
        bg = (40, 40, 52, 255)
        sheet = [[bg] * W for _ in range(H)]
        x0 = 4
        for t in tiles:
            for y, row in enumerate(t):
                for x, p in enumerate(row):
                    if p[3]: sheet[4 + y][x0 + x] = p
            x0 += len(t[0]) + 8
        pngio.write_png(sys.argv[1], sheet)
    print("ok", len(sprites))


if __name__ == "__main__":
    main()
