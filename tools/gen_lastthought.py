#!/usr/bin/env python3
"""Assets for Cthulhu: The Last Thought (src/lastthought).

  gen_lastthought.py OUTDIR

Writes s.bin, c1.bin, c2.bin, assets.s and preview PNGs.

Sources, all Leon's (art/lastthought):
  1.png                      title picture
  v3/plate-innsmouth.png     the arena, fitted here
  cut3/*.png                 investigator and Deep One, cut from his v3 sheets by tools/lt_cut3.py
  cut/cultist.png, pickups.png   still cut from the concept sheets by tools/lt_cut.py
Shots, rings and sparks are plain geometric marks made here, stand-ins.

Palette plan follows the design (LLD p.9): 0-15 fix, 16-47 arena, 48-63
investigator, 64-111 enemies, 112-143 relics and effects (this build runs on to 159). The title screen
loads its own set into 16-255, since it is never on screen with the game.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageEnhance, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import airalib  # noqa: E402
import ngimg  # noqa: E402

ART = os.path.join(HERE, '..', 'art', 'lastthought')
CUT = os.path.join(ART, 'cut')

W, H = 320, 224
TITLE_STRIPS = 19                 # x = 8..311, the part FBNeo and most monitors show
END_SEA_PALS, END_DREAM_PALS = 90, 70          # the 20:00 scene's 239 palettes: sea, Dreamer, the rest the parted sea
END_HORIZON = 172                 # the sea picture's horizon, of 240 lines
ARENA_PALS = 32
PAL_ARENA, PAL_INV, PAL_DEEP, PAL_CULT, PAL_PICK, PAL_FX, PAL_FLASH, PAL_WARN = 16, 48, 64, 65, 112, 120, 121, 122
PAL_MUZ, PAL_SPARK, PAL_SPLAT, PAL_MARK, PAL_BOLT, PAL_RING, PAL_WARDP = 123, 124, 125, 126, 127, 128, 129
PAL_INV2, PAL_MIGO, PAL_MRING = 49, 66, 130
PAL_SHOG, PAL_BLOB = 67, 68
PAL_HORROR, PAL_SPAWN, PAL_TENT = 69, 70, 71
PAL_BULLET, PAL_TRACER, PAL_PELLET, PAL_BLAST, PAL_STORM, PAL_WARNM = 131, 132, 133, 134, 135, 136
PAL_INV3, PAL_PICK2 = 50, 137                    # the six later relic icons take 137..142
PAL_SIGN, PAL_WAVE, PAL_FLAME, PAL_BURN, PAL_HAND, PAL_EYE, PAL_BOOK, PAL_PAGE = 144, 145, 146, 147, 148, 149, 150, 151
PAL_PICK3, PAL_SYM, PAL_TIDE, PAL_SPLASHW, PAL_GROW = 152, 161, 162, 163, 164   # the nine last relic icons take 152..160
PAL_COPY, PAL_PICK4, PAL_NYAR, PAL_MASK = 72, 165, 169, 170      # the four false relics take 165..168
PAL_ARC, PAL_ARC2, PAL_ARC3 = 51, 52, 53         # the archivist's three sheets, three above the detective's
PLATE_K = 227                                    # the plate's palettes, 16..242
BEST_PAL = 243                                   # the bestiary's portrait: 8 palettes, 243..250
PAL_NYAR2 = 74                                   # the archivist's copy forming and undone
PAL_COPY2 = 73                                   # the archivist's false double
PAL_DTENT = 252                                  # the 20:00 scene: his two tentacles, 252 and 253
PAL_WIT = 254                                    # the 20:00 scene: whoever was played, at the foot of the stair
PAL_SEL = 251                                    # character select: detective, archivist, and each dimmed
GAME_PALS = 124                                  # palettes 48..171 are the game's
PICK_ICONS = [0, 1, 2, 3, 8, 9, 10]              # sheet cells of the relics in play: sign, flask, shard, chalice, Webley, Thompson, shotgun

# The Innsmouth plate (art/lastthought/v3/plate-innsmouth.png) is 1536 x 1024. It is
# scaled to 336 x 224 and 8 px are cut from each side, so plate x maps to x * 0.21875 - 8.
# Solid cells are read off the fitted plate on an 8 px grid, 40 by 28: (first column,
# first row, columns, rows). A thing blocks from its top edge down, so nobody stands
# behind it where the drawing order would be wrong.
SOLID = [
    (0, 0, 40, 6),        # sea wall and the water beyond
    (0, 0, 2, 28),        # left quay
    (38, 0, 2, 28),       # right quay
    (11, 7, 2, 2),        # mooring bollard
    (9, 10, 2, 2),        # lamp, upper left
    (5, 12, 4, 4),        # crates, left
    (13, 19, 2, 2),       # barrel, lower left
    (24, 10, 2, 2),       # barrel, upper right
    (32, 14, 2, 2),       # barrel, right
    (27, 16, 2, 2),       # lamp, right
    (29, 17, 3, 4),       # crates, right
]


def words(vals, per=16):
    return airalib.words(list(vals), per=per)


# chapter 2, the Miskatonic reading room: plate x maps to x * 0.203 + 4, y as before
SOLID2 = [
    (0, 0, 40, 6),        # the dark band and the bookshelves along the top
    (0, 0, 2, 28),        # left shelves
    (38, 0, 2, 28),       # right shelves
    (6, 8, 8, 4),         # reading table, upper left
    (28, 7, 5, 5),        # card catalogue
    (8, 14, 3, 4),        # globe
    (29, 14, 3, 4),       # lectern
    (7, 21, 5, 3),        # toppled bookcase
    (26, 21, 8, 3),       # reading table, lower right
]


# chapter 3, the Antarctic hall: same squeeze as chapter 2
SOLID3 = [
    (0, 0, 40, 6),        # the dark band and the carved wall along the top
    (0, 0, 2, 28),        # left wall
    (38, 0, 2, 28),       # right wall
    (7, 8, 6, 3),         # fallen column, upper left
    (29, 7, 4, 5),        # block of ice
    (26, 10, 2, 2),       # storm lantern
    (7, 14, 2, 3),        # oil drum
    (30, 13, 5, 5),       # star altar
    (5, 20, 8, 4),        # sledge
    (28, 21, 6, 3),       # fallen column, lower right
]


# chapter 4, the Dreamlands court. Its four gates are flat floor: the game pairs
# them (play.s GateTab), so their centres are printed by the generator.
SOLID4 = [
    (0, 0, 40, 6),        # the dark band and the balustrade along the top
    (0, 0, 2, 28),        # left balustrade
    (38, 0, 2, 28),       # right balustrade
    (16, 7, 5, 4),        # dry fountain
    (25, 11, 3, 2),       # broken pillar, upper right
    (4, 14, 4, 4),        # dead tree: the trunk and roots, not the crown
    (12, 19, 3, 3),       # broken pillar, lower left
    (19, 20, 8, 3),       # fallen cat
]
# chapter 5, R'lyeh. Its three channels are flat floor: tentacles come up along
# them (play.s LaneY).
SOLID5 = [
    (0, 0, 40, 6),        # the dark band and the carved wall along the top
    (0, 0, 2, 28),        # left wall
    (38, 0, 2, 28),       # right wall
    (7, 7, 4, 4),         # monolith, upper left
    (28, 8, 6, 3),        # wreck
    (7, 19, 4, 3),        # anchor
    (28, 18, 5, 4),       # monolith, lower right
]
PLATES = {2: 'plate-miskatonic.png', 3: 'plate-antarctic.png', 4: 'plate-dreamlands.png', 5: 'plate-rlyeh.png',
          6: 'plate-inside.png', 7: 'plate-azathoth.png'}     # 7 is Azathoth's vision: a picture, not a room
# the reading room turned inside out (chapter 2 from 6:00): the same walls and nothing on the floor
SOLID6 = [
    (0, 0, 40, 6),        # the dark band and the shelf backs along the top
    (0, 0, 2, 28),        # left shelf backs
    (38, 0, 2, 28),       # right shelf backs
]
SOLIDS = {2: SOLID2, 3: SOLID3, 4: SOLID4, 5: SOLID5, 6: SOLID6, 7: SOLID6}


def build_arena(chapter=1):
    if chapter == 1:
        im = Image.open(os.path.join(ART, 'v3', 'plate-innsmouth.png')).convert('RGB')
        im = im.resize((336, 224), Image.LANCZOS).crop((8, 0, 328, 224))
        rects = SOLID
    else:
        # the screen shows 304 of the 320 columns, so this plate is squeezed a
        # little sideways to keep its thin side walls on screen
        name = PLATES[chapter]
        src = Image.open(os.path.join(ART, 'v3', name)).convert('RGB').resize((312, 224), Image.LANCZOS)
        im = Image.new('RGB', (320, 224))
        im.paste(src.crop((0, 0, 1, 224)).resize((4, 224)), (0, 0))
        im.paste(src.crop((311, 0, 312, 224)).resize((4, 224)), (316, 0))
        im.paste(src, (4, 0))
        rects = SOLIDS[chapter]
    solid = [[0] * 40 for _ in range(28)]
    for (cx, cy, w, h) in rects:
        for y in range(cy, cy + h):
            for x in range(cx, cx + w):
                solid[y][x] = 1
    for y in range(28):                            # the feet probes are 10 px apart, so nothing
        for x in range(40):                        # solid may be a single cell wide
            if solid[y][x]:
                assert (x > 0 and solid[y][x - 1]) or (x < 39 and solid[y][x + 1]), (x, y)
    return im, solid


def tint(pals, mode):
    """Arena palettes for falling sanity: 1 uneasy (cold, green), 2 mad (violet, harsh)."""
    p = pals.astype(np.float64)
    r, g, b = p[..., 0], p[..., 1], p[..., 2]
    if mode == 1:
        out = np.stack([r * 0.78, g * 1.05 + 6, b * 1.02 + 4], -1)
    else:
        lum = (r + g + b) / 3
        out = np.stack([r * 0.72 + b * 0.22 + lum * 0.10, g * 0.55, b * 1.08 + r * 0.18 + 8], -1)
        out = (out - 40) * 1.10 + 40
    return np.clip(out, 0, 255).astype(np.uint8)


def placeholder(rows, cols, cell, colour):
    im = Image.new('RGBA', (cols * cell, rows * cell), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for r in range(rows):
        for c in range(cols):
            x, y = c * cell, r * cell
            d.ellipse((x + cell // 4, y + cell // 6 + (c % 2), x + cell - cell // 4, y + cell - 3), fill=colour + (255,))
            d.rectangle((x + cell // 2 - 1, y + 2, x + cell // 2 + 1, y + cell // 6 + 2), fill=(255, 255, 255, 255))
    return im


def atlas(name, rows, cols, cell, colour):
    """An atlas from art/lastthought/cut, or a plain stand-in when it is not there yet."""
    path = os.path.join(CUT, name)
    if os.path.exists(path):
        im = Image.open(path).convert('RGBA')
        return im, im.size[1] // cell, im.size[0] // cell, True
    return placeholder(rows, cols, cell, colour), rows, cols, False


def add_frames(bank, idx, rows, cols, cell, cw=None):
    """Store frames row by row; each frame as strips left to right, tiles top to bottom.
    cell is the frame's height, and its width unless cw is given."""
    first = None
    cw = cw or cell
    for r in range(rows):
        for c in range(cols):
            for sx in range(cw // 16):
                for ty in range(cell // 16):
                    blk = idx[r * cell + ty * 16:r * cell + ty * 16 + 16, c * cw + sx * 16:c * cw + sx * 16 + 16]
                    t = bank.add_always(blk.tolist())
                    first = t if first is None else first
    return first


def disc(size, layers, cx=None, cy=None):
    """layers: list of (radius, colour index), drawn largest first"""
    cx = (size - 1) / 2.0 if cx is None else cx
    cy = (size - 1) / 2.0 if cy is None else cy
    px = [[0] * size for _ in range(size)]
    for rad, col in layers:
        for y in range(size):
            for x in range(size):
                if (x - cx) ** 2 + (y - cy) ** 2 <= rad * rad:
                    px[y][x] = col
    return px


def diamond(size, layers):
    c = (size - 1) / 2.0
    px = [[0] * size for _ in range(size)]
    for rad, col in layers:
        for y in range(size):
            for x in range(size):
                if abs(x - c) + abs(y - c) <= rad:
                    px[y][x] = col
    return px


def ring(size, r_out, r_in, col, col2=None, gaps=0):
    c = (size - 1) / 2.0
    px = [[0] * size for _ in range(size)]
    for y in range(size):
        for x in range(size):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if r_in <= d <= r_out:
                ang = np.arctan2(y - c, x - c)
                if gaps and int((ang + np.pi) / (2 * np.pi) * gaps * 2) % 2:
                    continue
                px[y][x] = col2 if (col2 and d > (r_in + r_out) / 2) else col
    return px


def cut16(px, size):
    """size x size index grid -> tiles in strip order (left to right, top to bottom)"""
    n = size // 16
    return [[row[sx * 16:sx * 16 + 16] for row in px[ty * 16:ty * 16 + 16]] for sx in range(n) for ty in range(n)]


def keyed(path, size):
    """A layer on flat magenta -> RGBA at size, the magenta and its fringe gone."""
    from scipy import ndimage
    a = np.array(Image.open(path).convert('RGB'))
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    bright = (g < 90) & (r > 170) & (b > 170) & (np.abs(r - b) < 60)
    pinkish = (r > 130) & (b > 130) & (g * 10 < np.minimum(r, b) * 6)
    m = ~(bright | (pinkish & ndimage.binary_dilation(bright, iterations=5)))
    col = Image.fromarray((a * m[..., None]).astype(np.uint8)).resize(size, Image.LANCZOS)
    al = np.array(Image.fromarray((m * 255).astype(np.uint8)).resize(size, Image.LANCZOS)).astype(np.float64) / 255.0
    c = np.array(col).astype(np.float64) / np.maximum(al, 0.05)[..., None]
    return np.dstack([np.clip(c, 0, 255).astype(np.uint8), np.where(al >= 0.5, 255, 0).astype(np.uint8)])


def fit_layer(rgba, k):
    """Like ngimg.fit_picture for a picture with holes -> (tile_pal with -1 for an empty
    tile, idx with 0 where it is clear, palettes). A clear pixel in a tile that has
    some picture is given that tile's commonest colour, so it costs the palette nothing."""
    h, w = rgba.shape[:2]
    ty, tx = h // 16, w // 16
    keep, packed = [], []
    for y in range(ty):
        for x in range(tx):
            t = rgba[y * 16:y * 16 + 16, x * 16:x * 16 + 16]
            on = t[..., 3] > 0
            if not on.any():
                continue
            rgb = t[..., :3].copy()
            cols, cnt = np.unique(((rgb[on] >> 3) << 3).reshape(-1, 3), axis=0, return_counts=True)
            rgb[~on] = cols[cnt.argmax()]
            keep.append((y, x))
            packed.append(rgb)
    lp, lidx, pals = ngimg.fit_picture(np.hstack(packed), k)
    tile_pal = np.full((ty, tx), -1, int)
    idx = np.zeros((h, w), np.uint8)
    for i, (y, x) in enumerate(keep):
        tile_pal[y, x] = lp[0, i]
        blk = lidx[:, i * 16:i * 16 + 16].copy()
        blk[rgba[y * 16:y * 16 + 16, x * 16:x * 16 + 16, 3] == 0] = 0
        idx[y * 16:y * 16 + 16, x * 16:x * 16 + 16] = blk
    return tile_pal, idx, pals


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    bank = ngimg.TileBank()
    eq = {}                                        # equates for assets.s
    data = []                                      # labelled word blocks

    # ---------------------------------------------------------------- title
    # Leon's title without the colon (v3/title.png, 3:2). The screen shows 304 x 224,
    # so it is squeezed a tenth sideways to keep the whole gold frame.
    tw = TITLE_STRIPS * 16
    t = np.array(Image.open(os.path.join(ART, 'v3', 'title.png')).convert('RGB').resize((tw, H), Image.LANCZOS))
    tp, tidx, tpals = ngimg.fit_picture(t, 239)
    Image.fromarray(ngimg.preview(tp, tidx, tpals)).save(os.path.join(out, 'preview_title.png'))
    tmap = []
    for sx in range(TITLE_STRIPS):
        for ty in range(H // 16):
            tile = bank.add(tidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16].tolist())
            tmap += [tile, (16 + int(tp[ty, sx])) << 8]
    title_pal = []
    for p in tpals:
        title_pal += [0x8000] + [ngimg.ng_colour(*c) for c in p]
    title_pal += [0x8000] + [0] * 15 if len(tpals) < 240 else []
    eq['TITLE_STRIPS'] = TITLE_STRIPS
    eq['TITLE_PALS'] = len(tpals)
    data.append(('TitlePal', title_pal[:len(tpals) * 16]))
    data.append(('TitleMap', tmap))
    print('title: %d palettes, %d tiles so far' % (len(tpals), len(bank)))
    # the plate behind the attract and results words (v3/plate-words.png), fitted the same way
    t = np.array(Image.open(os.path.join(ART, 'v3', 'plate-words.png')).convert('RGB').resize((tw, H), Image.LANCZOS))
    pp, pidx, ppals = ngimg.fit_picture(t, PLATE_K)
    Image.fromarray(ngimg.preview(pp, pidx, ppals)).save(os.path.join(out, 'preview_plate.png'))
    pmap, plate_pal = [], []
    for sx in range(TITLE_STRIPS):
        for ty in range(H // 16):
            pmap += [bank.add(pidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16].tolist()), (16 + int(pp[ty, sx])) << 8]
    for p in ppals:
        plate_pal += [0x8000] + [ngimg.ng_colour(*c) for c in p]
    eq['PLATE_PALS'] = len(ppals)
    data.append(('PlatePal', plate_pal))
    data.append(('PlateMap', pmap))
    # the picture for the defeat (v3/plate-defeat.png), the same way
    t = np.array(Image.open(os.path.join(ART, 'v3', 'plate-defeat.png')).convert('RGB').resize((tw, H), Image.LANCZOS))
    pp, pidx, ppals = ngimg.fit_picture(t, PLATE_K)
    Image.fromarray(ngimg.preview(pp, pidx, ppals)).save(os.path.join(out, 'preview_defeat.png'))
    pmap, plate_pal = [], []
    for sx in range(TITLE_STRIPS):
        for ty in range(H // 16):
            pmap += [bank.add(pidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16].tolist()), (16 + int(pp[ty, sx])) << 8]
    for p in ppals:
        plate_pal += [0x8000] + [ngimg.ng_colour(*c) for c in p]
    eq['DEFEAT_PALS'] = len(ppals)
    data.append(('DefeatPal', plate_pal))
    data.append(('DefeatMap', pmap))

    # ---------------------------------------------------------------- the 20:00 scene
    # Leon's three layers (v3/end-sea.png, end-dreamer.png, end-front.png), which the game
    # moves on their own (LLD p.11). The sea is fitted 240 lines tall so it can sink 16;
    # its part below the horizon is stored again as a layer that stands in front of the
    # Dreamer, so he comes up from behind it. All three share palettes 16..254.
    sea = np.array(Image.open(os.path.join(ART, 'v3', 'end-sea.png')).convert('RGB').resize((tw, 240), Image.LANCZOS))
    sp, sidx, spals = ngimg.fit_picture(sea, END_SEA_PALS)
    n_sea = len(spals)
    layers = [(sp, sidx, spals, 0)]
    # The foreground is plate-sea2.png, the parted sea with nobody painted on it (end-front.png
    # is the same picture with the detective). One palette of the 239 is kept back for the
    # witness, who is a sprite of whichever investigator was played.
    for name, k in (('end-dreamer.png', END_DREAM_PALS), ('plate-sea2.png', 236 - END_SEA_PALS - END_DREAM_PALS)):
        lp, lidx, lpals = fit_layer(keyed(os.path.join(ART, 'v3', name), (tw, H)), k)
        layers.append((lp, lidx, lpals, sum(len(x[2]) for x in layers)))
    end_pal = []
    for lp, lidx, lpals, base in layers:
        for pl in lpals:
            end_pal += [0x8000] + [ngimg.ng_colour(*c) for c in pl]
    eq['END_PALS'] = len(end_pal) // 16
    assert 16 + eq['END_PALS'] <= PAL_DTENT
    # his tentacles (cut3/tentacles.png): twelve pictures of 48 x 96, the slender one's six
    # and then the thick one's, a palette each. The map is tile numbers only, picture by
    # picture, strip by strip; the game adds the palette and mirrors the right-hand pair.
    tent = np.array(Image.open(os.path.join(ART, 'cut3', 'tentacles.png')).convert('RGBA'))
    tmap2, tpal2 = [], []
    for r in range(2):
        tidx2, pal = ngimg.fit_sprite(tent[:, r * 288:r * 288 + 288])
        tpal2 += [0x8000] + list(pal)
        for f in range(6):
            for sx in range(3):
                for ty in range(6):
                    blk = tidx2[ty * 16:ty * 16 + 16, f * 48 + sx * 16:f * 48 + sx * 16 + 16]
                    tmap2.append(bank.add(blk.tolist()) if blk.any() else 0)
    data.append(('DTentMap', tmap2))
    data.append(('DTentPal', tpal2))
    eq['PAL_DTENT'] = PAL_DTENT
    eq['END_SEA_PALS'] = n_sea
    data.append(('EndPal', end_pal))
    for tag, f, add in (('Dim1', 0.25, 0), ('Dim2', 0.5, 0), ('Dim3', 0.75, 0), ('Flash', 1.7, 26)):
        blk = []
        for pl in spals:
            blk += [0x8000] + [ngimg.ng_colour(*[min(255, int(v * f + add)) for v in c]) for c in pl]
        data.append(('EndSea' + tag, blk))

    def layer_map(lp, lidx, base, rows, cut=None):
        out = []
        for sx in range(TITLE_STRIPS):
            for ty in rows:
                blk = lidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16].copy()
                if cut is not None:
                    blk[:max(0, cut - ty * 16)] = 0
                if lp[ty, sx] < 0 or not blk.any():
                    out += [0, 0]
                else:
                    out += [bank.add(blk.tolist()), (16 + base + int(lp[ty, sx])) << 8]
        return out

    data.append(('EndSkyMap', layer_map(sp, sidx, 0, range(15))))
    data.append(('EndSeaMap', layer_map(sp, sidx, 0, range(END_HORIZON // 16, 15), END_HORIZON)))
    data.append(('EndDreamMap', layer_map(layers[1][0], layers[1][1], layers[1][3], range(14))))
    data.append(('EndFrontMap', layer_map(layers[2][0], layers[2][1], layers[2][3], range(14))))
    eq['END_SEA_TOP'] = END_HORIZON // 16 * 16
    eq['END_SEA_ROWS'] = 15 - END_HORIZON // 16
    # his eyes are flat yellow: the palette entries that hold it, so the game can light them
    eyes = []
    dpals = layers[1][2]
    near = set(int(v) for v in layers[1][0][2:5, 7:12].ravel() if v >= 0)      # the tiles his eyes are in
    for pi, pl in enumerate(dpals):
        for ci, c in enumerate(pl):
            if pi in near and c[0] > 200 and c[1] > 150 and c[2] < 90:
                eyes.append((16 + layers[1][3] + pi) * 32 + (ci + 1) * 2)
    data.append(('EyeTab', eyes + [0]))
    eq['EYE_DIM'] = ngimg.ng_colour(96, 72, 8)
    eq['EYE_LIT'] = ngimg.ng_colour(255, 216, 0)
    eq['EYE_HOT'] = ngimg.ng_colour(255, 248, 120)
    eq['EYE_WHITE'] = ngimg.ng_colour(255, 255, 232)
    # previews: the finished scene, and the same with the eye entries painted red
    for tag, eye in (('', None), ('_eyes', (255, 0, 0))):
        prev = Image.fromarray(ngimg.preview(sp, sidx, spals)).convert('RGB').crop((0, 0, tw, H))
        for (lp, lidx, lpals, base), dy in zip(layers[1:], (4, -4)):
            pp = lpals.copy()
            if eye and base == layers[1][3]:
                for off in eyes:
                    pp[off // 32 - 16 - base][off % 32 // 2 - 1] = eye
            rgb = np.zeros((H, tw, 3), np.uint8)
            for ty in range(H // 16):
                for sx in range(TITLE_STRIPS):
                    if lp[ty, sx] >= 0:
                        blk = lidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16]
                        rgb[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16] = pp[lp[ty, sx]][np.maximum(blk, 1) - 1]
            im = Image.fromarray(np.dstack([rgb, np.where(lidx > 0, 255, 0).astype(np.uint8)]))
            if dy == 4:
                low = prev.crop((0, END_HORIZON, tw, H))
                prev.paste(im, (0, dy), im)
                prev.paste(low, (0, END_HORIZON))
            else:
                prev.paste(im, (0, dy), im)
        prev.save(os.path.join(out, 'preview_end%s.png' % tag))
    print('ending: %d + %d + %d palettes, %d eye entries, %d tiles so far' % (n_sea, len(layers[1][2]), len(layers[2][2]), len(eyes), len(bank)))

    # ---------------------------------------------------------------- arena
    solids = []
    for chap, tag in ((1, ''), (2, '2'), (3, '3'), (4, '4'), (5, '5'), (6, '6'), (7, '7')):
        arena, solid = build_arena(chap)
        ap, aidx, apals = ngimg.fit_picture(np.array(arena), ARENA_PALS)
        prev = Image.fromarray(ngimg.preview(ap, aidx, apals)).convert('RGB')
        prev.save(os.path.join(out, 'preview_arena%s.png' % tag))
        big = prev.resize((960, 672), Image.NEAREST)           # the wall map over the picture, to check by eye
        px = big.load()
        for y in range(672):
            for x in range(960):
                if solid[y // 24][x // 24] and (x + y) % 6 < 2:
                    px[x, y] = (255, 60, 60)
        big.save(os.path.join(out, 'preview_solid%s.png' % tag))
        amap = []
        for sx in range(20):
            for ty in range(14):
                tile = bank.add(aidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16].tolist())
                amap += [tile, (PAL_ARENA + int(ap[ty, sx])) << 8]
        data.append(('ArenaMap' + tag, amap))
        for mode in range(3):
            pp = apals if mode == 0 or chap == 7 else tint(apals, mode)      # the vision keeps its own colours at any sanity
            blk = []
            for p in pp:
                blk += [0x8000] + [ngimg.ng_colour(*c) for c in p]
            blk += ([0x8000] + [0] * 15) * (ARENA_PALS - len(pp))
            data.append(('Arena%sPal%d' % (tag, mode), blk))
        # bit 0: solid. bit 1: a solid cell within one cell, or the bottom rows where the walk
        # stops at y 211. A walker whose feet are on a cell with neither needs no wall test.
        near = [[1 if y >= 26 or any(solid[yy][xx] for yy in range(max(0, y - 1), min(28, y + 2))
                                     for xx in range(max(0, x - 1), min(40, x + 2))) else 0
                 for x in range(40)] for y in range(28)]
        solids.append(('ArenaSolid' + tag, [solid[y][x] | (near[y][x] << 1) for y in range(28) for x in range(40)]))
        print('arena %d: %d palettes, %d tiles so far' % (chap, len(apals), len(bank)))

    # ---------------------------------------------------------------- actors
    game_pal = {}                                  # palette number -> 15 colour words
    report = []
    # production sheets, cut by tools/lt_cut3.py: 5 facings by 8 poses, 32 x 32 cells
    for key, name, pal in (('INV', 'investigator.png', PAL_INV), ('INV2', 'investigator2.png', PAL_INV2),
                           ('INV3', 'investigator3.png', PAL_INV3),
                           ('DEEP', 'deepone.png', PAL_DEEP), ('CULT', 'cultist.png', PAL_CULT),
                           ('MIGO', 'migo.png', PAL_MIGO), ('HORROR', 'horror.png', PAL_HORROR),
                           ('COPY', 'copy.png', PAL_COPY), ('COPY2', 'copy2.png', PAL_COPY2),
                           ('ARC', 'archivist.png', PAL_ARC), ('ARC2', 'archivist2.png', PAL_ARC2),
                           ('ARC3', 'archivist3.png', PAL_ARC3)):
        im = Image.open(os.path.join(ART, 'cut3', name)).convert('RGBA')
        idx, pw = ngimg.fit_sprite(np.array(im))
        eq['T_' + key] = add_frames(bank, idx, 5, 8, 32)
        game_pal[pal] = pw
        report.append('%s sheet' % key)
    # the game adds one tile offset and one palette offset for the second investigator
    assert eq['T_ARC2'] - eq['T_ARC'] == eq['T_INV2'] - eq['T_INV'] and eq['T_ARC3'] - eq['T_ARC'] == eq['T_INV3'] - eq['T_INV']
    assert (PAL_ARC2 - PAL_ARC, PAL_ARC3 - PAL_ARC) == (PAL_INV2 - PAL_INV, PAL_INV3 - PAL_INV)
    # how the four small creatures die: six pictures each, already in the creature's own 15
    # colours (lt_cut3.py cut_set12), so they use its palette. Rows: Deep One, cultist, Mi-Go, Horror.
    die = np.array(Image.open(os.path.join(ART, 'cut3', 'deaths.png')).convert('RGBA'))
    for r, pal in enumerate((PAL_DEEP, PAL_CULT, PAL_MIGO, PAL_HORROR)):
        row = die[r * 32:r * 32 + 32]
        prgb = np.array([ngimg.ng_rgb(w) for w in game_pal[pal]], int)
        on = row[..., 3] > 0
        idx = np.zeros(row.shape[:2], np.uint8)
        d = ((row[..., :3][on][:, None, :].astype(int) - prgb[None]) ** 2).sum(-1)
        assert d.min(1).max() == 0, 'deaths.png row %d is not in its creature\'s colours: run tools/lt_cut3.py' % r
        idx[on] = d.argmin(1) + 1
        t = add_frames(bank, idx, 1, 6, 32)
        eq.setdefault('T_DIE', t)
        assert t == eq['T_DIE'] + r * 24
    # the witness of the 20:00 scene: each investigator from behind, looking up, 48 x 48
    wit_pal = []
    for i, name in enumerate(('wit_detective.png', 'wit_archivist.png')):
        idx, pw = ngimg.fit_sprite(np.array(Image.open(os.path.join(ART, 'cut3', name)).convert('RGBA')))
        t = add_frames(bank, idx, 1, 1, 48)
        eq.setdefault('T_WIT', t)
        assert t == eq['T_WIT'] + i * 9
        wit_pal += [0x8000] + (pw + [0] * 15)[:15]
    data.append(('WitPal', wit_pal))
    eq['PAL_WIT'] = PAL_WIT
    # character select: both investigators at three times the size, eight pictures of 64 x 96
    sel_pal, dim_pal = [], []
    for key, name in (('BIGDET', 'big_detective.png'), ('BIGARC', 'big_archivist.png')):
        idx, pw = ngimg.fit_sprite(np.array(Image.open(os.path.join(ART, 'cut3', name)).convert('RGBA')))
        eq['T_' + key] = add_frames(bank, idx, 1, 8, 96, 64)
        pw = (pw + [0] * 15)[:15]
        sel_pal += [0x8000] + pw
        dim_pal += [0x8000] + [ngimg.ng_colour(*[int(v * 0.4) for v in ngimg.ng_rgb(w)]) for w in pw]
    data.append(('SelPal', sel_pal + dim_pal))
    eq['PAL_SEL'] = PAL_SEL
    # about to cast: the cultist's own colours, lit
    game_pal[PAL_WARN] = [ngimg.ng_colour(*[min(255, int(v * f + add)) for v, f, add in zip(ngimg.ng_rgb(w), (1.15, 1.1, 1.1), (100, 55, 45))])
                          for w in game_pal[PAL_CULT]]
    arr = np.array(Image.open(os.path.join(ART, 'cut3', 'icons.png')).convert('RGBA'))
    first = None
    for i, cell in enumerate(PICK_ICONS):          # 24 px icons in 32 px cells, a palette each
        idx, pw = ngimg.fit_sprite(arr[:, cell * 32:cell * 32 + 32])
        tnum = add_frames(bank, idx, 1, 1, 32)
        first = tnum if first is None else first
        game_pal[PAL_PICK + i] = pw
    eq['T_PICK'] = first
    arr = np.array(Image.open(os.path.join(ART, 'cut3', 'icons3.png')).convert('RGBA'))
    for i in range(6):                             # Projector, Resonator, Black Flame, Hand, Eye, Necronomicon: relics 8 to 13
        idx, pw = ngimg.fit_sprite(arr[:, i * 32:i * 32 + 32])
        add_frames(bank, idx, 1, 1, 32)
        game_pal[PAL_PICK2 + i] = pw
    arr = np.array(Image.open(os.path.join(ART, 'cut3', 'icons4.png')).convert('RGBA'))
    for i in range(9):                             # Symbiote, Amulet, Silver Key, Dreamstone, Yellow Manuscript, Black Candle,
        idx, pw = ngimg.fit_sprite(arr[:, i * 32:i * 32 + 32])     # Heart, forbidden knowledge, Last Rites: relics 14 to 22
        add_frames(bank, idx, 1, 1, 32)
        game_pal[PAL_PICK3 + i] = pw
    arr = np.array(Image.open(os.path.join(ART, 'cut3', 'false.png')).convert('RGBA'))
    for i in range(4):                             # false Elder Sign, flask, soul fragment, chalice: relics 24 to 27,
        both = np.hstack([arr[:, i * 32:i * 32 + 32], arr[:, (i + 4) * 32:(i + 4) * 32 + 32]])     # two pictures each
        idx, pw = ngimg.fit_sprite(both)
        tnum = add_frames(bank, idx, 1, 2, 32)
        if i == 0:
            eq['T_FALSE'] = tnum
        game_pal[PAL_PICK4 + i] = pw
    print('actors: ' + ', '.join(report))

    # ---------------------------------------------------------------- effects, cut from the effects sheet
    def sheet(name, pal):
        idx, pw = ngimg.fit_sprite(np.array(Image.open(os.path.join(ART, 'cut3', name)).convert('RGBA')))
        game_pal[pal] = pw
        return idx

    eq['T_MUZZLE'] = add_frames(bank, sheet('muzzle.png', PAL_MUZ), 5, 3, 16)      # row = drawn facing, three pictures
    eq['T_SPARK'] = add_frames(bank, sheet('spark.png', PAL_SPARK), 1, 4, 32)
    eq['T_SPLAT'] = add_frames(bank, sheet('splat.png', PAL_SPLAT), 1, 6, 32)
    eq['T_TELE'] = add_frames(bank, sheet('mark.png', PAL_MARK), 1, 6, 32)
    eq['T_ESHOT'] = add_frames(bank, sheet('bolt.png', PAL_BOLT), 1, 1, 16)
    eq['T_PULSE'] = add_frames(bank, sheet('ring.png', PAL_RING), 1, 1, 128)       # sized by hardware shrinking
    eq['T_WARD'] = add_frames(bank, sheet('ward.png', PAL_WARDP), 1, 1, 32)
    eq['T_SHOG'] = add_frames(bank, sheet('shoggoth.png', PAL_SHOG), 3, 8, 48)     # creep, lash, split: 9 tiles a picture
    eq['T_BLOB'] = add_frames(bank, sheet('blob.png', PAL_BLOB), 2, 8, 32)         # creep, death
    eq['T_SPAWN'] = add_frames(bank, sheet('starspawn.png', PAL_SPAWN), 4, 8, 64)  # walk, slam, roar, death: 16 tiles a picture
    eq['T_TENT'] = add_frames(bank, sheet('tentacle.png', PAL_TENT), 1, 8, 48)     # out of the ground and back
    eq['T_BULLET'] = add_frames(bank, sheet('bullet.png', PAL_BULLET), 1, 5, 16)   # by drawn facing, down .. up
    eq['T_TRACER'] = add_frames(bank, sheet('tracer.png', PAL_TRACER), 1, 5, 16)
    eq['T_PELLET'] = add_frames(bank, sheet('pellet.png', PAL_PELLET), 1, 1, 16)
    eq['T_BLAST'] = add_frames(bank, sheet('blast.png', PAL_BLAST), 5, 6, 32)      # row = drawn facing, six pictures
    eq['T_STORM'] = add_frames(bank, sheet('storm.png', PAL_STORM), 1, 1, 64, 16)  # the psychic bolt: one strip of four tiles
    eq['T_WARNM'] = add_frames(bank, sheet('warn.png', PAL_WARNM), 1, 1, 32)       # where a bolt will fall
    eq['T_WARN48'] = add_frames(bank, sheet('warn48.png', PAL_WARNM), 1, 1, 48)    # where a tentacle will come up
    eq['T_SIGN'] = add_frames(bank, sheet('sign.png', PAL_SIGN), 1, 5, 16)         # the Projector's bolt, by drawn facing
    eq['T_WAVE'] = add_frames(bank, sheet('wave.png', PAL_WAVE), 5, 1, 32)         # the Resonator's wave, a row a facing
    eq['T_FLAME'] = add_frames(bank, sheet('flame.png', PAL_FLAME), 5, 6, 48)      # the Black Flame: row = facing, six pictures
    eq['T_HAND'] = add_frames(bank, sheet('hand.png', PAL_HAND), 1, 8, 64)
    eq['T_EYE'] = add_frames(bank, sheet('eye.png', PAL_EYE), 1, 12, 64)           # eight opening, four shutting
    eq['T_BOOK'] = add_frames(bank, sheet('book.png', PAL_BOOK), 1, 8, 48)
    eq['T_PAGE'] = add_frames(bank, sheet('page.png', PAL_PAGE), 1, 6, 32)
    both = np.hstack([np.array(Image.open(os.path.join(ART, 'cut3', n)).convert('RGBA')) for n in ('sym.png', 'symhit.png')])
    idx, game_pal[PAL_SYM] = ngimg.fit_sprite(both)
    eq['T_SYM'] = add_frames(bank, idx, 1, 14, 32)                                 # the Symbiote: eight tumbling, six striking
    eq['T_TIDE'] = add_frames(bank, sheet('tide.png', PAL_TIDE), 1, 6, 64, 48)     # the tide's edge: three strips of four tiles, stacked by the game
    eq['T_SPLASHW'] = add_frames(bank, sheet('splash.png', PAL_SPLASHW), 1, 6, 32)
    eq['T_GROW'] = add_frames(bank, sheet('growth.png', PAL_GROW), 1, 12, 48)      # six spreading, six alive
    both = np.hstack([np.array(Image.open(os.path.join(ART, 'cut3', n)).convert('RGBA')) for n in ('found.png', 'forming.png', 'undone.png')])
    idx, game_pal[PAL_NYAR] = ngimg.fit_sprite(both)
    eq['T_NYAR'] = add_frames(bank, idx, 1, 18, 32)                                # a false relic found out, the copy forming, the copy undone
    eq['T_MASK'] = add_frames(bank, sheet('mask.png', PAL_MASK), 1, 8, 64)         # the mask: four rising, four hanging
    both = np.hstack([np.array(Image.open(os.path.join(ART, 'cut3', n)).convert('RGBA')) for n in ('forming2.png', 'undone2.png')])
    idx, game_pal[PAL_NYAR2] = ngimg.fit_sprite(both)
    eq['T_NYAR2'] = add_frames(bank, idx, 1, 12, 32)                               # the archivist's copy forming, and undone
    # the bestiary: twelve portraits of 96 x 112 (the eight that walk, then the four
    # presences of the fourteenth set), eight palettes each, shown one at a time
    best = np.hstack([np.array(Image.open(os.path.join(ART, 'cut3', n)).convert('RGBA')) for n in ('bestiary.png', 'bestiary2.png')])
    bmap, bpal = [], []
    for i in range(12):
        lp, lidx, lpals = fit_layer(best[:, i * 96:i * 96 + 96], 8)
        for sx in range(6):
            for ty in range(7):
                blk = lidx[ty * 16:ty * 16 + 16, sx * 16:sx * 16 + 16]
                if lp[ty, sx] < 0 or not blk.any():
                    bmap += [0, 0]
                else:
                    bmap += [bank.add(blk.tolist()), (BEST_PAL + int(lp[ty, sx])) << 8]
        blk = []
        for pl in lpals:
            blk += [0x8000] + [ngimg.ng_colour(*c) for c in pl]
        bpal += (blk + ([0x8000] + [0] * 15) * 8)[:8 * 16]
    data.append(('BestMap', bmap))
    data.append(('BestPal', bpal))
    eq['BEST_PAL'] = BEST_PAL
    eq['BEST_DARK'] = ngimg.ng_colour(14, 10, 22)
    game_pal[PAL_BURN] = [ngimg.ng_colour(150, 60, 235)] * 15                      # alight: a violet silhouette, flickering
    # the Mi-Go's mind pulse: the same rune ring in violet
    game_pal[PAL_MRING] = [ngimg.ng_colour(max(r, int(g * 0.85)), min(r, b), g) for r, g, b in map(ngimg.ng_rgb, game_pal[PAL_RING])]
    # the investigator's bullet is still a plain mark
    fx = [(255, 255, 255), (255, 226, 120), (250, 170, 40), (190, 96, 20), (255, 110, 110), (220, 30, 40),
          (120, 10, 20), (220, 150, 255), (150, 70, 230), (150, 255, 170), (40, 200, 110), (90, 230, 240),
          (150, 150, 160), (70, 70, 80), (16, 16, 24)]
    game_pal[PAL_FX] = [ngimg.ng_colour(*c) for c in fx]
    game_pal[PAL_FLASH] = [ngimg.ng_colour(255, 255, 255)] * 15      # hit flash: a white silhouette
    for k in ('PAL_ARENA', 'PAL_INV', 'PAL_DEEP', 'PAL_CULT', 'PAL_PICK', 'PAL_FX', 'PAL_FLASH', 'PAL_WARN',
              'PAL_MUZ', 'PAL_SPARK', 'PAL_SPLAT', 'PAL_MARK', 'PAL_BOLT', 'PAL_RING', 'PAL_WARDP',
              'PAL_INV2', 'PAL_MIGO', 'PAL_MRING', 'PAL_SHOG', 'PAL_BLOB', 'PAL_HORROR', 'PAL_SPAWN', 'PAL_TENT',
              'PAL_BULLET', 'PAL_TRACER', 'PAL_PELLET', 'PAL_BLAST', 'PAL_STORM', 'PAL_WARNM',
              'PAL_INV3', 'PAL_PICK2', 'PAL_SIGN', 'PAL_WAVE', 'PAL_FLAME', 'PAL_BURN', 'PAL_HAND', 'PAL_EYE',
              'PAL_BOOK', 'PAL_PAGE', 'PAL_PICK3', 'PAL_SYM', 'PAL_TIDE', 'PAL_SPLASHW', 'PAL_GROW',
              'PAL_COPY', 'PAL_PICK4', 'PAL_NYAR', 'PAL_MASK', 'PAL_ARC', 'PAL_COPY2', 'PAL_NYAR2', 'GAME_PALS'):
        eq[k] = globals()[k]
    eq['T_SHOT'] = bank.add_always(disc(16, [(3.2, 3), (2.2, 2), (1.2, 1)]))

    blk = []
    for n in range(48, 48 + GAME_PALS):
        blk += [0x8000] + game_pal.get(n, [0] * 15)
    data.append(('GamePal', blk))
    bank.write(os.path.join(out, 'c1.bin'), os.path.join(out, 'c2.bin'))
    print('%d sprite tiles, %.1f KB in each C ROM' % (len(bank), len(bank) * 64 / 1024.0))

    # ---------------------------------------------------------------- fix layer
    s = bytearray(b'\x00' * (256 * 32))
    for ch in airalib.FONT:
        md = airalib.font_tile(ch)
        px = [[(md[y * 4 + x // 2] >> (4 if x % 2 == 0 else 0)) & 15 for x in range(8)] for y in range(8)]
        s[ord(ch) * 32:ord(ch) * 32 + 32] = ngimg.fix_tile(px)
    for fill in range(9):                          # meter cells 0x80..0x88: 0 to 8 pixels lit
        px = [[0] * 8 for _ in range(8)]
        for y in range(1, 7):
            for x in range(8):
                px[y][x] = 1 if x < fill else 3
        s[(0x80 + fill) * 32:(0x80 + fill) * 32 + 32] = ngimg.fix_tile(px)
    s[0x89 * 32:0x89 * 32 + 32] = ngimg.fix_tile([[3] * 8 for _ in range(8)])   # solid dark cell
    open(os.path.join(out, 's.bin'), 'wb').write(s)

    c = ngimg.ng_colour
    fixpal = [
        [0x8000, 0x7FFF, c(20, 20, 30), c(30, 30, 44)],            # 0 white
        [0x8000, c(255, 214, 96), c(40, 24, 8), c(44, 30, 20)],    # 1 amber
        [0x8000, c(90, 235, 235), c(8, 30, 40), c(14, 44, 52)],    # 2 cyan: sanity
        [0x8000, c(240, 60, 70), c(40, 8, 12), c(56, 14, 20)],     # 3 crimson: vitality
        [0x8000, c(190, 110, 255), c(26, 10, 44), c(40, 20, 62)],  # 4 violet: soul
        [0x8000, c(120, 255, 150), c(8, 36, 16), c(16, 50, 26)],   # 5 green: ward
        [0x8000, c(150, 150, 160), c(20, 20, 26), c(30, 30, 40)],  # 6 grey
    ]
    blk = []
    for i in range(16):
        p = fixpal[i] if i < len(fixpal) else [0x8000, 0, 0, 0]
        blk += p + [0] * (16 - len(p))
    data.append(('FixPal', blk))

    data_b = solids

    with open(os.path.join(out, 'assets.inc'), 'w') as f:
        f.write('| made by tools/gen_lastthought.py, do not edit\n')
        for k, v in eq.items():
            f.write('    .equ %s, %d\n' % (k, v))
    with open(os.path.join(out, 'assets.s'), 'w') as f:
        f.write('| made by tools/gen_lastthought.py, do not edit\n')
        for name, vals in data:
            f.write('%s:\n%s\n' % (name, words(vals)))
        for name, vals in data_b:
            f.write('%s:\n' % name)
            for i in range(0, len(vals), 40):
                f.write('    .byte ' + ','.join(str(v) for v in vals[i:i + 40]) + '\n')
        f.write('    .even\n')


if __name__ == '__main__':
    main()
