"""Shared 16-colour palette for every asset in Loose Pixels."""

PALETTE_HEX = [
    "0b0a14",  # 0  ink
    "1a1730",  # 1  night
    "2b2850",  # 2  dusk
    "46437a",  # 3  slate
    "6f6fb0",  # 4  stone
    "a9b0e8",  # 5  mist
    "f4f4ff",  # 6  white
    "ff3b6b",  # 7  red
    "ff8a3d",  # 8  orange
    "ffd84a",  # 9  yellow
    "5cf28a",  # 10 green
    "2fd9c9",  # 11 teal
    "1f8fd9",  # 12 blue
    "9b4dff",  # 13 purple
    "4a2470",  # 14 plum
    "7a3a2a",  # 15 rust
]


def rgb(i):
    h = PALETTE_HEX[i]
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


CLEAR = (0, 0, 0, 0)

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def dither(x, y, t):
    """True when ordered-dither threshold t (0..1) passes at pixel x, y."""
    return (BAYER4[y % 4][x % 4] + 0.5) / 16.0 < t
