#!/usr/bin/env python3
"""Shared build-time helpers for AIRA games: tile and sprite encoding, a shape
rasteriser, the original 5x7 font, logo lettering, an image-to-tiles
converter, and note tables for the YM2612 and SN76489.

Hardware facts used (checked by running the result in the emulator):
  tiles are 8x8, 4 bits a pixel, 32 bytes, high nibble is the left pixel
  colours are words 0000 BBB0 GGG0 RRR0
  a sprite takes its tiles column by column
  YM2612 F-number = f * 144 * 2^20 / 7670453 / 2^(block-1)
  SN76489 tone period = 3579545 / (32 f)
"""
import math

from PIL import Image, ImageDraw, ImageFilter
import numpy as np

# ----------------------------------------------------------------- helpers

def rgb(r, g, b):
    """0..7 each -> Mega Drive colour word"""
    return (b << 9) | (g << 5) | (r << 1)


def tile_bytes(px):
    """8x8 list of rows of colour indices -> 32 bytes"""
    out = bytearray()
    for row in px:
        for i in range(0, 8, 2):
            out.append((row[i] << 4) | row[i + 1])
    return bytes(out)


def cut_sprite(img):
    """h x w index array (multiples of 8) -> tiles in sprite order (column major)"""
    h, w = len(img), len(img[0])
    tiles = []
    for tx in range(0, w, 8):
        for ty in range(0, h, 8):
            tiles.append(tile_bytes([img[ty + y][tx:tx + 8] for y in range(8)]))
    return tiles


def rot(points, deg, c=8.0):
    t = math.radians(deg)
    return [(c + (x - c) * math.cos(t) - (y - c) * math.sin(t),
             c + (x - c) * math.sin(t) + (y - c) * math.cos(t)) for x, y in points]


def ngon(n, r, c=8.0, start=-90.0, r2=None):
    pts = []
    for i in range(n):
        rr = r if (r2 is None or i % 2 == 0) else r2
        a = math.radians(start + 360.0 * i / n)
        pts.append((c + rr * math.cos(a), c + rr * math.sin(a)))
    return pts


def raster(polys, holes=(), size=16, ss=8, rim=1.0, body=2.4):
    """Rasterise polygons into levels: 0 clear, 3 rim, 2 body, 1 core.
    size is a side length or (width, height)."""
    w, h = (size, size) if isinstance(size, int) else size
    img = Image.new('L', (w * ss, h * ss), 0)
    d = ImageDraw.Draw(img)
    for p in polys:
        d.polygon([(x * ss, y * ss) for x, y in p], fill=255)
    for p in holes:
        d.polygon([(x * ss, y * ss) for x, y in p], fill=0)

    def cover(im):
        a = (np.asarray(im, dtype=np.float32) / 255.0)
        return a.reshape(h, ss, w, ss).mean(axis=(1, 3))

    c0 = cover(img)
    c1 = cover(img.filter(ImageFilter.MinFilter(2 * int(rim * ss) + 1)))
    c2 = cover(img.filter(ImageFilter.MinFilter(2 * int(body * ss) + 1)))
    out = [[0] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if c0[y][x] >= 0.45:
                out[y][x] = 1 if c2[y][x] >= 0.5 else (2 if c1[y][x] >= 0.5 else 3)
    return out


def recolour(img, table):
    return [[table[v] for v in row] for row in img]


VAR_A = {0: 0, 1: 1, 2: 2, 3: 3}
VAR_B = {0: 0, 1: 4, 2: 5, 3: 6}
VAR_W = {0: 0, 1: 7, 2: 8, 3: 9}

# -------------------------------------------------------------------- font
# Original 5x7 letterforms; drawn bold with a one-pixel drop shadow.
FONT = {
    ' ': ['.....'] * 7,
    'A': ['.###.', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
    'B': ['####.', '#...#', '#...#', '####.', '#...#', '#...#', '####.'],
    'C': ['.###.', '#...#', '#....', '#....', '#....', '#...#', '.###.'],
    'D': ['####.', '#...#', '#...#', '#...#', '#...#', '#...#', '####.'],
    'E': ['#####', '#....', '#....', '####.', '#....', '#....', '#####'],
    'F': ['#####', '#....', '#....', '####.', '#....', '#....', '#....'],
    'G': ['.###.', '#...#', '#....', '#.###', '#...#', '#...#', '.###.'],
    'H': ['#...#', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
    'I': ['.###.', '..#..', '..#..', '..#..', '..#..', '..#..', '.###.'],
    'J': ['..###', '...#.', '...#.', '...#.', '...#.', '#..#.', '.##..'],
    'K': ['#...#', '#..#.', '#.#..', '##...', '#.#..', '#..#.', '#...#'],
    'L': ['#....', '#....', '#....', '#....', '#....', '#....', '#####'],
    'M': ['#...#', '##.##', '#.#.#', '#.#.#', '#...#', '#...#', '#...#'],
    'N': ['#...#', '##..#', '#.#.#', '#..##', '#...#', '#...#', '#...#'],
    'O': ['.###.', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
    'P': ['####.', '#...#', '#...#', '####.', '#....', '#....', '#....'],
    'Q': ['.###.', '#...#', '#...#', '#...#', '#.#.#', '#..#.', '.##.#'],
    'R': ['####.', '#...#', '#...#', '####.', '#.#..', '#..#.', '#...#'],
    'S': ['.####', '#....', '#....', '.###.', '....#', '....#', '####.'],
    'T': ['#####', '..#..', '..#..', '..#..', '..#..', '..#..', '..#..'],
    'U': ['#...#', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
    'V': ['#...#', '#...#', '#...#', '#...#', '#...#', '.#.#.', '..#..'],
    'W': ['#...#', '#...#', '#...#', '#.#.#', '#.#.#', '##.##', '#...#'],
    'X': ['#...#', '#...#', '.#.#.', '..#..', '.#.#.', '#...#', '#...#'],
    'Y': ['#...#', '#...#', '.#.#.', '..#..', '..#..', '..#..', '..#..'],
    'Z': ['#####', '....#', '...#.', '..#..', '.#...', '#....', '#####'],
    '0': ['.###.', '#...#', '#..##', '#.#.#', '##..#', '#...#', '.###.'],
    '1': ['..#..', '.##..', '..#..', '..#..', '..#..', '..#..', '.###.'],
    '2': ['.###.', '#...#', '....#', '...#.', '..#..', '.#...', '#####'],
    '3': ['####.', '....#', '....#', '.###.', '....#', '....#', '####.'],
    '4': ['...#.', '..##.', '.#.#.', '#..#.', '#####', '...#.', '...#.'],
    '5': ['#####', '#....', '####.', '....#', '....#', '#...#', '.###.'],
    '6': ['.###.', '#....', '#....', '####.', '#...#', '#...#', '.###.'],
    '7': ['#####', '....#', '...#.', '..#..', '.#...', '.#...', '.#...'],
    '8': ['.###.', '#...#', '#...#', '.###.', '#...#', '#...#', '.###.'],
    '9': ['.###.', '#...#', '#...#', '.####', '....#', '....#', '.###.'],
    '!': ['..#..', '..#..', '..#..', '..#..', '..#..', '.....', '..#..'],
    '-': ['.....', '.....', '.....', '.###.', '.....', '.....', '.....'],
    '.': ['.....', '.....', '.....', '.....', '.....', '.##..', '.##..'],
    ':': ['.....', '.##..', '.##..', '.....', '.##..', '.##..', '.....'],
    '/': ['....#', '....#', '...#.', '..#..', '.#...', '#....', '#....'],
    '+': ['.....', '..#..', '..#..', '#####', '..#..', '..#..', '.....'],
    '?': ['.###.', '#...#', '....#', '...#.', '..#..', '.....', '..#..'],
    '*': ['.....', '#.#.#', '.###.', '#####', '.###.', '#.#.#', '.....'],
    '<': ['...#.', '..#..', '.#...', '#....', '.#...', '..#..', '...#.'],
    '>': ['.#...', '..#..', '...#.', '....#', '...#.', '..#..', '.#...'],
    "'": ['..#..', '..#..', '.#...', '.....', '.....', '.....', '.....'],
    ',': ['.....', '.....', '.....', '.....', '.##..', '..#..', '.#...'],
}


def font_tile(ch):
    g = FONT.get(ch)
    px = [[0] * 8 for _ in range(8)]
    if g is None:
        return tile_bytes(px)
    main = set()
    for y, row in enumerate(g):
        for x, c in enumerate(row):
            if c == '#':
                main.add((x + 1, y))
                main.add((x + 2, y))
    for (x, y) in main:
        if (x + 1, y + 1) not in main and x + 1 < 8 and y + 1 < 8:
            px[y + 1][x + 1] = 2
    for (x, y) in main:
        px[y][x] = 1
    return tile_bytes(px)



def art(rows):
    return [[int(c, 16) if c != '.' else 0 for c in r] for r in rows]


def text_bitmap(s, scale):
    w = len(s) * 6 * scale
    h = 7 * scale
    img = [[0] * w for _ in range(h)]
    for i, ch in enumerate(s):
        g = FONT[ch]
        for y in range(7):
            for x in range(5):
                if g[y][x] == '#':
                    for yy in range(scale):
                        for xx in range(scale):
                            img[y * scale + yy][(i * 6 + x) * scale + xx] = 1
    return img


def logo(s, scale=5):
    """Striped block lettering, colours 9..12 by row band, shadow colour 2."""
    bm = text_bitmap(s, scale)
    h, w = len(bm), len(bm[0])
    H = (h + 2 + 7) // 8 * 8
    W = (w + 2 + 7) // 8 * 8
    img = [[0] * W for _ in range(H)]
    for y in range(h):
        for x in range(w):
            if bm[y][x]:
                img[y + 2][x + 2] = 2
    for y in range(h):
        band = 9 + min(3, y * 4 // h)
        for x in range(w):
            if bm[y][x]:
                img[y][x] = 1 if (y % scale) == 0 else band
    return img


def image_to_tiles(img, base):
    """indexed image -> (new tiles, map rows of tile numbers); dedupes tiles"""
    h, w = len(img), len(img[0])
    seen, new, rows = {bytes(32): 0}, [], []
    for ty in range(0, h, 8):
        row = []
        for tx in range(0, w, 8):
            t = tile_bytes([img[ty + y][tx:tx + 8] for y in range(8)])
            if t not in seen:
                seen[t] = base + len(new)
                new.append(t)
            row.append(seen[t])
        rows.append(row)
    return new, rows


CLOCK = 7670453.0
A, Bb, B_, C_, Cs, D_, Ds, E_, F_, Fs, G_, Gs = 9, 10, 11, 0, 1, 2, 3, 4, 5, 6, 7, 8


def hz(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


def fm_word_hz(f):
    base = f * 144.0 * (1 << 20) / CLOCK
    blk = 1
    while base / (1 << (blk - 1)) >= 2048 and blk < 7:
        blk += 1
    return (blk << 11) | int(round(base / (1 << (blk - 1))))


def fm_word(n):
    blk = n // 12 - 1
    fnum = int(round(hz(n % 12 + 60) * 144.0 * (1 << 20) / CLOCK / 8))
    assert 0 <= blk <= 7 and fnum < 2048, n
    return (blk << 11) | fnum


def psg_period(n):
    p = int(round(3579545.0 / (32.0 * hz(n))))
    assert 1 <= p <= 1023, n
    return p


def op4(mul, tl, ar, d1r, d2r, d1l_rr, alg, fb):
    """registers 30,40,50,60,70,80,90 for ops in chip order S1,S3,S2,S4, then B0, B4"""
    return bytes(list(mul) + list(tl) + list(ar) + list(d1r) + list(d2r) + list(d1l_rr) +
                 [0, 0, 0, 0, (fb << 3) | alg, 0xC0])


def words(vals, per=8):
    out = []
    for i in range(0, len(vals), per):
        out.append('    .word ' + ','.join('0x%04X' % (v & 0xFFFF) for v in vals[i:i + per]))
    return '\n'.join(out)


def bytes_(b, per=16):
    out = []
    for i in range(0, len(b), per):
        out.append('    .byte ' + ','.join('0x%02X' % v for v in b[i:i + per]))
    return '\n'.join(out)


