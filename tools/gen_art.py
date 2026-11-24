"""Generates every bitmap asset used by Loose Pixels.

All art is authored here, pixel by pixel, from the shared palette, so it is
original and reproducible. Run from the project root:

    python3 tools/gen_art.py
"""
import math
import os
import random
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from palette import CLEAR, dither, rgb  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..")
ART = os.path.join(ROOT, "art")
T = 8

# World tile styles:
# outline, fill, dots, top, top2, highlight, accent
WORLD_STYLES = [
    dict(outline=1, fill=3, dots=2, top=10, top2=11, hi=4, accent=5),   # Shards
    dict(outline=0, fill=14, dots=2, top=5, top2=13, hi=13, accent=6),  # Lines
    dict(outline=0, fill=15, dots=1, top=9, top2=8, hi=8, accent=9),    # Blocks
    dict(outline=0, fill=2, dots=1, top=6, top2=5, hi=4, accent=7),     # Prism
    dict(outline=0, fill=2, dots=12, top=11, top2=12, hi=3, accent=5),  # Deep
    dict(outline=0, fill=1, dots=3, top=9, top2=4, hi=3, accent=6),     # Low Res
    dict(outline=0, fill=1, dots=14, top=13, top2=7, hi=14, accent=13), # Void
]

DOTS = [(1, 2), (5, 1), (3, 5), (6, 6), (2, 7), (7, 3)]


def px(img, x, y, c):
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), rgb(c) if isinstance(c, int) else c)


def draw_tile(img, ox, oy, mask, st, world):
    """mask bits: 1 = solid above, 2 = right, 4 = below, 8 = left."""
    up, right, down, left = mask & 1, mask & 2, mask & 4, mask & 8
    rnd = random.Random(mask * 31 + world * 7)
    for y in range(T):
        for x in range(T):
            px(img, ox + x, oy + y, st["fill"])
    for (x, y) in DOTS:
        px(img, ox + x, oy + y, st["dots"])
    if world == 3:  # lab panels: rivets and seams
        for y in range(T):
            px(img, ox + 7, oy + y, st["dots"])
        px(img, ox + 2, oy + 2, st["hi"])
        px(img, ox + 5, oy + 5, st["hi"])
    if world == 4:  # deep: barnacles and a wet sheen
        px(img, ox + rnd.randrange(1, 7), oy + rnd.randrange(3, 7), 11)
        px(img, ox + 2, oy + 4, 12)
    if world == 5:  # low res: coarse 2x2 checker
        for y in range(2, T - 1, 2):
            for x in range(2, T - 1, 2):
                if (x + y) % 4 == 0:
                    for yy in range(2):
                        for xx in range(2):
                            px(img, ox + x + xx - 1, oy + y + yy - 1, 3)
    if world == 6:  # void: glitch streaks
        y = rnd.randrange(2, 7)
        for x in range(rnd.randrange(0, 3), rnd.randrange(4, 8)):
            px(img, ox + x, oy + y, 13 if rnd.random() < 0.7 else 7)
    if not left:
        for y in range(T):
            px(img, ox, oy + y, st["outline"])
            px(img, ox + 1, oy + y, st["hi"])
    if not right:
        for y in range(T):
            px(img, ox + 7, oy + y, st["outline"])
    if not down:
        for x in range(T):
            px(img, ox + x, oy + 7, st["outline"])
            if rnd.random() < 0.3:
                px(img, ox + x, oy + 6, st["dots"])
    if not up:
        for x in range(T):
            px(img, ox + x, oy, st["top"])
            px(img, ox + x, oy + 1, st["top2"])
            if rnd.random() < 0.45:
                px(img, ox + x, oy + 2, st["top2"])
        for x in range(T):
            if rnd.random() < 0.25:
                px(img, ox + x, oy, st["accent"])
        if not left:
            px(img, ox, oy, CLEAR)
            px(img, ox, oy + 1, st["top"])
        if not right:
            px(img, ox + 7, oy, CLEAR)
            px(img, ox + 7, oy + 1, st["top"])
    if not down and not left:
        px(img, ox, oy + 7, CLEAR)
    if not down and not right:
        px(img, ox + 7, oy + 7, CLEAR)


def gen_tiles():
    img = Image.new("RGBA", (16 * T, len(WORLD_STYLES) * T), CLEAR)
    for w, st in enumerate(WORLD_STYLES):
        for mask in range(16):
            draw_tile(img, mask * T, w * T, mask, st, w)
    img.save(os.path.join(ART, "tiles.png"))


def gen_props():
    """Static props. Columns per row of 8x8 cells.

    row 0: spikes up/right/down/left, oneway L/M/R, cracked 0..2, emitter R/L/D/U
    """
    img = Image.new("RGBA", (16 * T, 4 * T), CLEAR)
    # spike up, base at bottom
    spike = [
        "........",
        "........",
        "..6..6..",
        "..5..5..",
        ".656.65.",
        ".545.54.",
        "45454545",
        "33333333",
    ]
    def put_pattern(pattern, cx, cy, rot):
        for y, row in enumerate(pattern):
            for x, ch in enumerate(row):
                if ch == ".":
                    continue
                c = int(ch, 16)
                X, Y = x, y
                for _ in range(rot):
                    X, Y = 7 - Y, X
                px(img, cx + X, cy + Y, c)
    for r in range(4):
        put_pattern(spike, r * T, 0, r)
    # one-way platforms
    for i in range(3):
        ox = (4 + i) * T
        for x in range(T):
            px(img, ox + x, 0, 5)
            px(img, ox + x, 1, 4)
            if (x + i) % 4 == 0:
                px(img, ox + x, 2, 3)
                px(img, ox + x, 3, 3)
        if i == 0:
            for y in range(4):
                px(img, ox, y, 3)
        if i == 2:
            for y in range(4):
                px(img, ox + 7, y, 3)
    # cracked blocks
    cracks = [
        [(1, 2), (2, 3), (3, 3), (4, 4), (5, 4), (5, 5), (6, 6)],
        [(6, 1), (5, 2), (4, 3), (4, 4), (3, 5), (2, 6), (1, 6)],
        [(2, 1), (3, 2), (3, 3), (4, 4), (5, 4), (6, 5), (3, 4), (2, 5)],
    ]
    for i, cr in enumerate(cracks):
        ox = (7 + i) * T
        for y in range(T):
            for x in range(T):
                c = 15 if (x + y) % 3 else 8
                if y == 0:
                    c = 9
                if x == 7 or y == 7:
                    c = 0
                px(img, ox + x, y, c)
        for (x, y) in cr:
            px(img, ox + x, y, 0)
    # laser emitters (facing right, rotated)
    emitter = [
        "00000000",
        "03333300",
        "034444700",
        "0344477",
        "0344477",
        "034444700",
        "03333300",
        "00000000",
    ]
    for r in range(4):
        ox = (10 + r) * T
        base = [row[:8].ljust(8, ".") for row in emitter]
        rot = [0, 2, 1, 3][r]
        put_pattern(base, ox, 0, rot)
    img.save(os.path.join(ART, "props.png"))


# ---------------------------------------------------------------- backgrounds
# Each world has three layers so rooms get a little parallax:
#   sky   320x180, static
#   mid   336x180, slides up to 8 px against the player
#   near  352x180, slides up to 16 px
# Far layers are lighter and near layers darker, so depth reads from value,
# and everything stays darker than the playable tiles.

SKY_W, MID_W, NEAR_W = 320, 336, 352


def gradient(img, stops, y0=0, y1=180):
    """Vertical ordered-dither gradient through (t, colour) stops."""
    for y in range(y0, y1):
        t = (y - y0) / max(1, (y1 - y0 - 1))
        for k in range(len(stops) - 1):
            ta, ca = stops[k]
            tb, cb = stops[k + 1]
            if ta <= t <= tb:
                f = (t - ta) / max(1e-6, tb - ta)
                for x in range(img.width):
                    px(img, x, y, cb if dither(x, y, f) else ca)
                break


def stars(img, rnd, n, cols, ymax=120):
    for _ in range(n):
        x, y = rnd.randrange(img.width), rnd.randrange(ymax)
        px(img, x, y, rnd.choice(cols))


def disc(img, cx, cy, r, fn):
    for y in range(int(cy - r - 1), int(cy + r + 2)):
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            d = math.hypot(x - cx, y - cy)
            if d <= r:
                c = fn(x, y, d)
                if c is not None:
                    px(img, x, y, c)


def crystal(img, cx, base, w, h, fill, edge, glint=None, lean=0.0, rnd=None):
    for y in range(h):
        t = y / h
        half = max(0, int(round(w * (1 - t) / 2)))
        mid = cx + int(lean * y)
        for x in range(mid - half, mid + half + 1):
            c = fill
            if x == mid - half or x == mid:
                c = edge
            px(img, x, base - y, c)
        if glint is not None and rnd is not None and rnd.random() < 0.06:
            px(img, mid - half + 1, base - y, glint)


def line(img, x0, y0, x1, y1, c, keep=1.0):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        x = int(round(x0 + (x1 - x0) * i / n))
        y = int(round(y0 + (y1 - y0) * i / n))
        if keep >= 1.0 or dither(x, y, keep):
            px(img, x, y, c)


def bg_shards(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    gradient(sky, [(0, 0), (0.5, 1), (1, 2)])
    stars(sky, rnd, 110, [3, 3, 4, 4, 5, 11])
    # a big pixel moon with a soft dithered halo, top right, clear of the title logo
    mx, my = 288, 28
    disc(sky, mx, my, 26, lambda x, y, d: 2 if d > 17 and dither(x, y, (26 - d) / 9 * 0.6) else None)
    def moon(x, y, d):
        if d > 16:
            return None
        c = 4
        if math.hypot(x - mx + 5, y - my + 5) > 15:
            c = 3
        if (x - mx - 4) ** 2 + (y - my - 4) ** 2 < 10 or (x - mx + 7) ** 2 + (y - my - 6) ** 2 < 5 or (x - mx + 2) ** 2 + (y - my + 9) ** 2 < 4:
            c = 3
        if d < 15 and math.hypot(x - mx + 9, y - my + 9) < 6 and c == 4:
            c = 5
        return c
    disc(sky, mx, my, 16, moon)
    # far crystal range
    for _ in range(15):
        crystal(sky, rnd.randrange(-10, 330), 180, rnd.randrange(12, 26), rnd.randrange(35, 80),
                2, 3 if rnd.random() < 0.5 else 2, lean=rnd.uniform(-0.12, 0.12))
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    for _ in range(10):
        crystal(mid, rnd.randrange(-10, MID_W + 10), 182, rnd.randrange(8, 20), rnd.randrange(25, 65),
                1, 3, glint=11, lean=rnd.uniform(-0.15, 0.15), rnd=rnd)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    for _ in range(9):
        cx = rnd.randrange(0, NEAR_W)
        for k in range(rnd.randrange(2, 5)):
            crystal(near, cx + rnd.randrange(-8, 9), 182, rnd.randrange(5, 11), rnd.randrange(14, 40),
                    0, 2, glint=10, lean=rnd.uniform(-0.3, 0.3), rnd=rnd)
    # floating shard fragments
    for _ in range(14):
        x, y = rnd.randrange(MID_W), rnd.randrange(20, 120)
        s = rnd.randrange(1, 3)
        for k in range(s + 1):
            px(mid, x + k, y - k, 3)
            px(mid, x + k, y - k + 1, 2)
    return sky, mid, near


def bg_lines(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    hz = 132
    gradient(sky, [(0, 0), (0.6, 1), (1, 14)], 0, hz)
    stars(sky, rnd, 80, [14, 13, 5], ymax=80)
    # striped sun: the stripes grow thicker toward the horizon
    def sun(x, y, d):
        if d > 30:
            return None
        t = (y - 92) / 60
        c = 13 if t < 0.45 else 14
        if t >= 0.2:
            band = int((y - 92) / 5)
            gap = int(t * 4)
            if (y - 92) % 5 < gap:
                return None
        if dither(x, y, (t * 3) % 1.0) and t > 0.15:
            c = 14 if c == 13 else 1
        # thin gaps over the whole disc and a checker of sky colour, so it never
        # reads as a solid platform when a ledge sits in front of it
        if (y - 74) % 4 == 3:
            return None
        if dither(x, y, 0.5):
            c = 1
        return c
    disc(sky, 160, 104, 30, sun)
    for y in range(hz, 180):
        for x in range(SKY_W):
            px(sky, x, y, 0)
    # perspective floor grid
    k = 1.0
    y = hz
    while y < 180:
        for x in range(SKY_W):
            px(sky, x, int(y), 14)
        k *= 1.35
        y += k
    for i in range(-14, 15):
        line(sky, 160 + i * 6, hz, 160 + i * 52, 180, 14)
    for x in range(SKY_W):
        px(sky, x, hz, 13)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    tops = []
    for i, cx in enumerate(range(28, MID_W, 94)):
        h = 66 + (i % 2) * 10
        base = hz + 4
        for y in range(h):
            half = int(2 + (h - y) * 0.12)
            for x in (cx - half, cx + half):
                px(mid, x, base - y, 1)
            if y % 7 == 0:
                line(mid, cx - half, base - y, cx + half, base - y - 7, 1)
                line(mid, cx + half, base - y, cx - half, base - y - 7, 1)
        for arm in (h - 6, h - 18):
            line(mid, cx - 12, base - arm, cx + 12, base - arm, 1)
        tops.append((cx, base - h + 6))
    for (ax, ay), (bx, by) in zip(tops, tops[1:]):
        for side in (-12, 12):
            for x in range(ax + side, bx + side + 1):
                t = (x - ax - side) / max(1, bx - ax)
                sag = 10 * math.sin(math.pi * t)
                px(mid, x, int(ay + (by - ay) * t + sag), 2)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    for x in range(NEAR_W):
        h = 2 + int(2 * math.sin(x * 0.07) + 2 * math.sin(x * 0.023 + 1))
        for y in range(180 - h, 180):
            px(near, x, y, 0)
        if rnd.random() < 0.18:
            for y in range(180 - h - rnd.randrange(2, 6), 180 - h):
                px(near, x, y, 0)
    return sky, mid, near


def bg_blocks(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    gradient(sky, [(0, 0), (0.25, 1), (0.7, 15), (1, 8)])
    stars(sky, rnd, 60, [15, 9, 5], ymax=70)
    # distant factory: chimneys and smoke
    for _ in range(5):
        cx = rnd.randrange(10, 310)
        h = rnd.randrange(50, 85)
        for y in range(180 - h, 180):
            for x in range(cx - 3, cx + 4):
                px(sky, x, y, 1 if dither(x, y, 0.75) else 15)
        for x in range(cx - 4, cx + 5):
            px(sky, x, 180 - h, 1)
        sx, sy = cx, 180 - h - 4
        for k in range(7):
            r = 3 + k * 1.3
            disc(sky, sx, sy, r, lambda x, y, d: 2 if dither(x, y, 0.5 - k * 0.06) else None)
            sx += rnd.randrange(3, 7)
            sy -= rnd.randrange(3, 6)
    for x in range(SKY_W):
        h = 40 + int(8 * math.sin(x * 0.05))
        for y in range(180 - h, 180):
            if dither(x, y, 0.6):
                px(sky, x, y, 1)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    x = -4
    while x < MID_W:
        w = rnd.randrange(4, 9) * 4
        h = rnd.randrange(8, 24) * 4
        top = 180 - h
        for yy in range(top, 180):
            for xx in range(x, x + w):
                c = 0
                row = (yy - top) // 3
                if (yy - top) % 3 == 0 or (xx - x + (row % 2) * 3) % 6 == 0:
                    c = 1
                px(mid, xx, yy, c)
        for xx in range(x, x + w):
            px(mid, xx, top, 15)
        for wy in range(top + 5, 175, 7):
            for wx in range(x + 3, x + w - 3, 6):
                if rnd.random() < 0.3:
                    lit = 9 if rnd.random() < 0.75 else 8
                    for dx in range(2):
                        for dy in range(3):
                            px(mid, wx + dx, wy + dy, lit)
        x += w + rnd.randrange(1, 8)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    x = 0
    while x < NEAR_W:
        n = rnd.randrange(1, 4)
        for k in range(n):
            cw = rnd.choice([10, 12, 14])
            cy = 180 - (k + 1) * 9
            for yy in range(cy, cy + 9):
                for xx in range(x + k * 2, x + k * 2 + cw):
                    edge = yy == cy or xx in (x + k * 2, x + k * 2 + cw - 1)
                    px(near, xx, yy, 1 if edge else 0)
            line(near, x + k * 2, cy, x + k * 2 + cw - 1, cy + 8, 1)
        x += rnd.randrange(24, 60)
    return sky, mid, near


def bg_lab(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    gradient(sky, [(0, 0), (1, 1)])
    for y in range(0, 180, 20):
        for x in range(SKY_W):
            px(sky, x, y, 1)
    for x in range(0, SKY_W, 32):
        for y in range(180):
            px(sky, x, y, 1)
            if y % 20 == 3:
                px(sky, x + 2, y, 2)
                px(sky, x - 2, y, 2)
    # a giant prism splitting a white beam into the palette
    ax, ay, bx, by, cx, cy = 118, 40, 92, 96, 144, 96
    for y in range(ay, by + 1):
        t = (y - ay) / (by - ay)
        x0 = int(ax + (bx - ax) * t)
        x1 = int(ax + (cx - ax) * t)
        for x in range(x0, x1 + 1):
            c = 2 if x in (x0, x1) or y == by else (1 if dither(x, y, 0.5) else 2)
            px(sky, x, y, c)
    line(sky, 0, 78, 106, 70, 5, keep=0.6)
    # faint and fanned upward, so it never reads as a real laser on the floor
    fan = [8, 9, 10, 11, 12, 13]
    for i, c in enumerate(fan):
        line(sky, 132, 72 + i, 320, 36 + i * 7, c, keep=0.22)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    for py in (28, 132):
        for x in range(MID_W):
            px(mid, x, py, 1)
            px(mid, x, py + 1, 2)
            px(mid, x, py + 2, 1)
        for jx in range(rnd.randrange(0, 20), MID_W, rnd.randrange(50, 80)):
            for yy in range(py - 1, py + 4):
                px(mid, jx, yy, 2)
                px(mid, jx + 1, yy, 2)
    for _ in range(5):
        mx, my = rnd.randrange(10, MID_W - 30), rnd.randrange(40, 115)
        mw, mh = rnd.randrange(18, 28), rnd.randrange(12, 18)
        for yy in range(my, my + mh):
            for xx in range(mx, mx + mw):
                edge = yy in (my, my + mh - 1) or xx in (mx, mx + mw - 1)
                c = 2 if edge else 0
                if not edge and yy % 3 == 0 and xx < mx + 3 + ((yy * 7 + mx) % (mw - 4)):
                    c = 12
                px(mid, xx, yy, c)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    x = 0
    while x < NEAR_W:
        w = rnd.randrange(20, 44)
        h = rnd.randrange(14, 30)
        for yy in range(180 - h, 180):
            for xx in range(x, x + w):
                px(near, xx, yy, 1 if yy == 180 - h else 0)
        for k in range(rnd.randrange(1, 4)):
            px(near, x + 3 + k * 3, 180 - h + 3, rnd.choice([7, 10, 11]))
        x += w + rnd.randrange(6, 30)
    return sky, mid, near


def bg_void(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    # the Smoother's vortex: dithered spiral arms
    for y in range(180):
        for x in range(SKY_W):
            dx, dy = x - 160, (y - 80) * 1.4
            d = math.hypot(dx, dy)
            a = math.atan2(dy, dx)
            arm = (math.sin(a * 3 + d * 0.06) + 1) / 2
            f = arm * max(0.0, 1 - d / 190) * 0.75
            if dither(x, y, f):
                px(sky, x, y, 14 if f > 0.3 else 1)
    stars(sky, rnd, 50, [2, 14, 5], ymax=180)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    for _ in range(12):
        x, y = rnd.randrange(MID_W), rnd.randrange(10, 150)
        s = rnd.randrange(3, 8)
        for yy in range(y, y + s):
            for xx in range(x, x + s):
                edge = yy == y or xx == x
                px(mid, xx, yy, 14 if edge else 1)
    for _ in range(26):
        x, y = rnd.randrange(MID_W), rnd.randrange(180)
        w = rnd.randrange(4, 26)
        for xx in range(x, x + w):
            px(mid, xx, y, rnd.choice([2, 14, 14, 13]))
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    for _ in range(30):
        px(near, rnd.randrange(NEAR_W), rnd.randrange(180), rnd.choice([13, 7, 5]))
    return sky, mid, near


def bg_deep(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(1))
    gradient(sky, [(0, 12), (0.18, 2), (0.6, 1), (1, 0)])
    # light shafts from the surface
    for k in range(5):
        x0 = rnd.randrange(0, SKY_W)
        w = rnd.randrange(10, 24)
        for y in range(0, 150):
            f = 0.35 * (1 - y / 150)
            sx = x0 + int(y * 0.35)
            for x in range(sx, sx + w):
                if dither(x, y, f):
                    px(sky, x, y, 12 if y < 60 else 3)
    stars(sky, rnd, 40, [11, 5, 12], ymax=180)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    # kelp ribbons
    for _ in range(11):
        x = rnd.randrange(MID_W)
        h = rnd.randrange(40, 110)
        ph = rnd.random() * 6
        for y in range(h):
            xx = x + int(math.sin(y * 0.09 + ph) * 3)
            px(mid, xx, 179 - y, 14 if y % 7 else 2)
            if y % 9 == 4:
                px(mid, xx + 1, 179 - y, 3)
    for _ in range(20):
        x, y = rnd.randrange(MID_W), rnd.randrange(170)
        disc(mid, x, y, rnd.choice([1, 1, 2]), lambda a, b, d: 3 if d > 0.8 else None)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    # rocky floor silhouette with coral
    hgt = 18
    for x in range(NEAR_W):
        hgt = max(8, min(34, hgt + rnd.choice([-1, 0, 0, 1])))
        for y in range(180 - hgt, 180):
            px(near, x, y, 0 if y > 180 - hgt + 1 else 1)
        if rnd.random() < 0.05:
            for k in range(rnd.randrange(3, 8)):
                px(near, x, 180 - hgt - k, 7 if k % 3 else 15)
    return sky, mid, near


def bg_lowres(rnd):
    sky = Image.new("RGBA", (SKY_W, 180), rgb(0))
    # everything here is drawn on a coarse 4x4 grid
    for y in range(0, 180, 4):
        for x in range(0, SKY_W, 4):
            f = 0.55 * (y / 180) + 0.1 * math.sin(x * 0.03 + y * 0.02)
            c = 2 if dither(x // 4, y // 4, f) else 1
            for yy in range(4):
                for xx in range(4):
                    px(sky, x + xx, y + yy, c)
    mid = Image.new("RGBA", (MID_W, 180), CLEAR)
    # chunky stepped hills, blocks of 8
    for k in range(3):
        base = 120 + k * 18
        h = rnd.randrange(10, 30)
        for x in range(0, MID_W, 8):
            h = max(4, min(56, h + rnd.choice([-8, 0, 8])))
            for y in range(base - h, 180, 1):
                for xx in range(8):
                    c = [3, 14, 2][k]
                    if y == base - h:
                        c = [4, 3, 3][k]
                    px(mid, x + xx, y, c)
    near = Image.new("RGBA", (NEAR_W, 180), CLEAR)
    for _ in range(26):
        x, y = rnd.randrange(0, NEAR_W, 4), rnd.randrange(0, 180, 4)
        c = rnd.choice([9, 4, 3, 6])
        for yy in range(2):
            for xx in range(2):
                px(near, x + xx, y + yy, c)
    return sky, mid, near


BACKGROUNDS = [bg_shards, bg_lines, bg_blocks, bg_lab, bg_deep, bg_lowres, bg_void]


def gen_backgrounds():
    for w, fn in enumerate(BACKGROUNDS):
        rnd = random.Random(1000 + w)
        sky, mid, near = fn(rnd)
        sky.save(os.path.join(ART, "bg_%d_sky.png" % w))
        mid.save(os.path.join(ART, "bg_%d_mid.png" % w))
        near.save(os.path.join(ART, "bg_%d_near.png" % w))
        flat = sky.copy()
        flat.alpha_composite(mid.crop((8, 0, 8 + SKY_W, 180)))
        flat.alpha_composite(near.crop((16, 0, 16 + SKY_W, 180)))
        flat.save(os.path.join(ART, "bg_%d.png" % w))


# ---------------------------------------------------------------- decor
# Small 8x8 dressing sprites, one row per world. Columns 0-4 stand on a floor
# (bottom row touches the surface), columns 5-7 hang from a ceiling.

DECOR = [
    [  # Shard Fields
        ["........", "........", "........", "....5...", "...45...", "..34.4..", "..34345.", ".3343434"],
        ["........", "........", "........", "........", "........", "..a..a..", ".a.a.a.a", "..a.aa.."],
        ["........", "........", "........", "........", "........", "........", "...33...", "..3443.."],
        ["........", "........", "........", "..5.....", "..4..5..", ".34..4..", ".34.343.", "3434343."],
        ["........", "........", "........", "........", "....d...", "...dd...", "..d4d...", "..4d4d.."],
        ["3434343.", ".34.43..", ".34..3..", "..3..3..", "..3.....", "........", "........", "........"],
        [".2.2..2.", ".2.2..2.", "..2...2.", "..2....2", "..3.....", "........", "........", "........"],
        ["343434..", ".3443...", "..43....", "..3.....", "........", "........", "........", "........"],
    ],
    [  # The Long Lines
        ["........", "...5....", "...d....", "...2....", "...2....", "...2....", "...2....", "..222..."],
        ["........", "........", "........", "........", "........", "..eeee..", ".e2222e.", ".e2222e."],
        ["........", "........", "d.....d.", "2.....2.", "2eeeee2.", "2.....2.", "2.....2.", "2.....2."],
        ["........", "........", "........", "........", "........", "........", "........", "dddddd.."],
        ["........", "........", "........", "....5...", "...d2...", "...2....", "...2....", "..222..."],
        ["e......e", ".e....e.", "..e..e..", "...ee...", "........", "........", "........", "........"],
        ["...2....", "...2....", "...2....", "..ddd...", "..d5d...", "...d....", "........", "........"],
        ["ee...ee.", "..e.e...", "...e....", "........", "........", "........", "........", "........"],
    ],
    [  # Brickworks
        ["........", "........", "........", "........", "........", "....88..", ".f88f88.", ".f88f88."],
        ["........", "........", "........", "....f...", "....f...", "...f6f..", "...fff..", "..fffff."],
        ["........", "........", "........", ".ffffff.", ".f1ff1f.", ".ff11ff.", ".f1ff1f.", ".ffffff."],
        ["........", "........", "........", "........", "...3....", "...3....", "..333...", ".34443.."],
        ["........", "........", "........", "........", "........", "........", "..f.....", ".fff.88."],
        ["...3....", "...4....", "...3....", "...4....", "...3....", "..44....", ".4..4...", "..44...."],
        ["...3....", "...3....", "...3....", "...3....", "...3....", "...3.3..", "....3...", "........"],
        ["..33....", ".3443...", "........", "........", "........", "........", "........", "........"],
    ],
    [  # Prism Lab
        ["........", "........", "........", ".222222.", ".2cccc2.", ".2c22c2.", ".222222.", ".2....2."],
        ["........", "........", "........", "...55...", "...5....", "..5c5...", "..5cc5..", "..5555.."],
        ["........", "........", "........", "........", "........", "..2222..", "..2..2..", ".222222."],
        ["........", "........", ".7......", ".2......", ".2...a..", ".2...2..", ".2...2..", "222.222."],
        ["........", "........", "........", "........", "........", "........", "..1212..", ".222222."],
        ["...2....", "...2....", "...2....", "..444...", ".49994..", "........", "........", "........"],
        ["2....2..", "2....2..", ".2..2...", ".2..7...", "..2.....", "........", "........", "........"],
        ["22222...", ".2.2....", ".2.2....", "........", "........", "........", "........", "........"],
    ],
    [  # The Deep
        ["........", "........", "........", "...7....", "..7.7...", "...7..7.", "..7f.7..", ".7f7ff.."],
        ["........", "........", "........", "........", "........", "...b....", "..b.b...", ".55b55.."],
        ["........", "........", "...e....", "...e....", "....e...", "...e....", "...e.e..", "..e.e..."],
        ["........", "........", "........", "........", "........", "........", "..3343..", ".333433."],
        ["........", "........", "........", "........", "......5.", "........", "....5...", "...6...."],
        ["...e....", "...e....", "....e...", "...e....", "...e....", "....e...", "........", "........"],
        ["..bbb...", ".b...b..", ".b...b..", "..5.5...", "..5.5...", "........", "........", "........"],
        ["33333...", ".333....", "..3.....", "........", "........", "........", "........", "........"],
    ],
    [  # Low Res
        ["........", "........", "........", "........", "..9999..", "..9999..", "..44....", "..44...."],
        ["........", "........", "........", "........", "........", "........", "33..33..", "33..33.."],
        ["........", "........", "....66..", "....66..", "..33....", "..33....", "..3333..", "..3333.."],
        ["........", "........", "........", "........", "........", "........", "44444444", "........"],
        ["........", "........", "........", "........", "..bb....", "..bb....", "..33....", "..33...."],
        ["3333....", "3333....", "..33....", "..33....", "........", "........", "........", "........"],
        ["..44....", "..44....", "..44....", "..99....", "..99....", "........", "........", "........"],
        ["33..33..", "33..33..", "........", "........", "........", "........", "........", "........"],
    ],
    [  # The Smooth
        ["........", "........", "........", "....d...", "........", "...ed...", "..e.....", ".eede..."],
        ["........", "........", "........", "........", "........", "..d.....", ".ede.7..", ".eeeee.."],
        ["........", "........", "........", "........", "...e....", "........", "..eee...", ".edede.."],
        ["........", "........", "........", "........", "........", "........", "......d.", "dddddd.."],
        ["........", "........", "....7...", "........", "........", "...e....", "...e....", "..eee..."],
        ["eeeee...", ".eee....", "..e.....", "..e.....", "........", "..e.....", "........", "........"],
        [".e..e...", ".e..e...", ".e......", "....e...", ".e......", "........", "........", "........"],
        ["edede...", ".ede....", "..d.....", "........", "........", "........", "........", "........"],
    ],
]


def gen_decor():
    img = Image.new("RGBA", (8 * T, len(DECOR) * T), CLEAR)
    for w, row in enumerate(DECOR):
        for k, spr in enumerate(row):
            for y, line_ in enumerate(spr):
                for x, ch in enumerate(line_):
                    if ch != ".":
                        px(img, k * T + x, w * T + y, int(ch, 16))
    img.save(os.path.join(ART, "decor.png"))


def gen_icon():
    s = 16
    img = Image.new("RGBA", (s, s), CLEAR)
    body = [
        "................",
        "................",
        "....66655bb.....",
        "...6555bbbbb....",
        "..65bbbbbbbbc...",
        "..5bbbbbbbbbc...",
        "..bbb00bb00bc...",
        "..bbb06bb06bc...",
        "..bbbbbbbbbbc...",
        "..bbbbbbbbbbc...",
        "..bbbbbbbbbcc...",
        "...bbbbbbbcc..b.",
        "...ccccccccc.b..",
        ".............bb.",
        "...b.........b..",
        "..b.....b.......",
    ]
    for y, row in enumerate(body):
        for x, ch in enumerate(row):
            if ch != ".":
                px(img, x, y, int(ch, 16))
    img.resize((256, 256), Image.NEAREST).save(os.path.join(ART, "icon.png"))


if __name__ == "__main__":
    os.makedirs(ART, exist_ok=True)
    gen_tiles()
    gen_props()
    gen_backgrounds()
    gen_decor()
    gen_icon()
    print("art generated")
