#!/usr/bin/env python3
"""Cut the production sprite sheets (art/lastthought/v3) down to game cells.

  lt_cut3.py            writes art/lastthought/cut3/{investigator,deepone,cultist}.png,
                        icons.png, muzzle.png, spark.png, splat.png, mark.png, bolt.png,
                        ring.png, ward.png and contact sheets

Each sheet is 8 columns by 5 rows on flat magenta: rows are facing down,
down-right, right, up-right, up; columns are six walk frames, then two action
frames. Output is the same 8 by 5 layout in 32 x 32 cells, the feet on row 30,
the body centred on x = 16. One scale for a whole sheet, so the figure keeps
its size from frame to frame.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, '..', 'art', 'lastthought', 'v3')
OUT = os.path.join(HERE, '..', 'art', 'lastthought', 'cut3')
CELL, COLS, ROWS, FOOT = 32, 8, 5, 30


def figure_mask(a):
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    bg = (r - g > 70) & (b - g > 70) & (np.minimum(r, b) > 120)
    return ~bg


def figure_mask2(a):
    """For sheets whose art holds pinks and violets: only magenta itself, and the
    darker fringe that touches it, counts as background."""
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    bright = (g < 80) & (r > 200) & (b > 200) & (np.abs(r - b) < 40)
    fringe = (g < 80) & (np.abs(r - b) < 50) & (r > 100) & (b > 100)
    return ~(bright | (fringe & ndimage.binary_dilation(bright, iterations=4)))


def boxes(mask):
    """One bounding box per grid cell: the figure pixels whose cell that is,
    grown to take in anything joined to them that strays over the line."""
    h, w = mask.shape
    ch, cw = 192, w // COLS
    out = {}
    for row in range(ROWS):
        for col in range(COLS):
            x0, y0 = col * cw, row * ch
            sub = mask[max(0, y0 - 24):min(h, y0 + ch + 24), max(0, x0 - 24):min(w, x0 + cw + 24)]
            ys, xs = np.nonzero(sub)
            if len(ys) == 0:
                continue
            # keep the blob nearest the cell centre: flood from the densest point
            seen = np.zeros(sub.shape, bool)
            cy, cx = int(np.median(ys)), int(np.median(xs))
            d = (ys - cy) ** 2 + (xs - cx) ** 2
            start = (int(ys[d.argmin()]), int(xs[d.argmin()]))
            stack = [start]
            while stack:
                y, x = stack.pop()
                if seen[y, x]:
                    continue
                seen[y, x] = True
                for dy in range(-3, 4):                 # jump gaps of up to 3 px (a gun tip, a claw)
                    for dx in range(-3, 4):
                        yy, xx = y + dy, x + dx
                        if 0 <= yy < sub.shape[0] and 0 <= xx < sub.shape[1] and sub[yy, xx] and not seen[yy, xx]:
                            stack.append((yy, xx))
            ys, xs = np.nonzero(seen)
            oy, ox = max(0, y0 - 24), max(0, x0 - 24)
            out[(row, col)] = (ox + xs.min(), oy + ys.min(), ox + xs.max() + 1, oy + ys.max() + 1, seen, (ox, oy))
    return out


def cut(name, target_h, mask_fn=figure_mask):
    im = Image.open(os.path.join(SRC, name)).convert('RGB')
    a = np.array(im)
    mask = mask_fn(a)
    bx = boxes(mask)
    assert len(bx) == COLS * ROWS, '%s: %d figures found' % (name, len(bx))
    heights = sorted(b[3] - b[1] for b in bx.values())
    widths = sorted(b[2] - b[0] for b in bx.values())
    s = target_h / float(heights[-1])
    s = min(s, (CELL - 1.0) / widths[-1], (FOOT + 1.0) / heights[-1])
    atlas = Image.new('RGBA', (COLS * CELL, ROWS * CELL), (0, 0, 0, 0))
    for (row, col), (x0, y0, x1, y1, seen, (ox, oy)) in sorted(bx.items()):
        m = np.zeros(mask.shape, bool)
        m[oy:oy + seen.shape[0], ox:ox + seen.shape[1]] = seen
        m = m[y0:y1, x0:x1]
        rgb = a[y0:y1, x0:x1].astype(np.float64) * m[..., None]
        w, h = max(1, int(round((x1 - x0) * s))), max(1, int(round((y1 - y0) * s)))
        # premultiplied resize so the magenta never bleeds into the edge
        col_img = Image.fromarray(rgb.astype(np.uint8)).resize((w, h), Image.LANCZOS)
        al_img = Image.fromarray((m * 255).astype(np.uint8)).resize((w, h), Image.LANCZOS)
        al = np.array(al_img).astype(np.float64) / 255.0
        c = np.array(col_img).astype(np.float64) / np.maximum(al, 0.05)[..., None]
        keep = al >= 0.5
        cell = np.zeros((h, w, 4), np.uint8)
        cell[..., :3] = np.clip(c, 0, 255)
        cell[..., 3] = np.where(keep, 255, 0)
        # body centre: the lower half's middle, which an outstretched arm does not move
        ys, xs = np.nonzero(keep[h // 2:])
        cx = xs.mean() if len(xs) else w / 2.0
        px = int(round(col * CELL + CELL / 2 - cx - 0.5))
        px = max(col * CELL, min(col * CELL + CELL - w, px))
        py = row * CELL + FOOT + 1 - h
        atlas.paste(Image.fromarray(cell), (px, py))
    return atlas, s


def shrink(a, m, box, s, angle=0):
    """The masked art inside box, scaled by s (and turned), as an RGBA array."""
    x0, y0, x1, y1 = box
    m = m[y0:y1, x0:x1]
    rgb = (a[y0:y1, x0:x1].astype(np.float64) * m[..., None]).astype(np.uint8)
    col_img, al_img = Image.fromarray(rgb), Image.fromarray((m * 255).astype(np.uint8))
    if angle:
        side = int(max(x1 - x0, y1 - y0) * 1.5)
        c2, a2 = Image.new('RGB', (side, side)), Image.new('L', (side, side))
        off = ((side - (x1 - x0)) // 2, (side - (y1 - y0)) // 2)
        c2.paste(col_img, off)
        a2.paste(al_img, off)
        col_img, al_img = c2.rotate(angle, Image.BICUBIC), a2.rotate(angle, Image.BICUBIC)
    w, h = max(1, int(round(col_img.size[0] * s))), max(1, int(round(col_img.size[1] * s)))
    al = np.array(al_img.resize((w, h), Image.LANCZOS)).astype(np.float64) / 255.0
    c = np.array(col_img.resize((w, h), Image.LANCZOS)).astype(np.float64) / np.maximum(al, 0.05)[..., None]
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(c, 0, 255)
    out[..., 3] = np.where(al >= 0.5, 255, 0)
    return out


def put(atlas, cell, cx, cy):
    """Paste with the cell's centre at cx, cy."""
    im = Image.fromarray(cell)
    atlas.paste(im, (int(round(cx - cell.shape[1] / 2.0)), int(round(cy - cell.shape[0] / 2.0))), im)


def bands(mask, join=28):
    """Rows of drawings, each a list of (x0, y0, x1, y1) left to right. The
    sheets drift off the 192 px grid, so the rows and drawings are found from
    the empty magenta between them."""
    out, rows, y0 = [], mask.any(1), None
    for y in range(len(rows) + 1):
        on = y < len(rows) and rows[y]
        if on and y0 is None:
            y0 = y
        if not on and y0 is not None:
            if y - y0 >= 20:
                cols, segs, x0, gap = mask[y0:y].any(0), [], None, 0
                for x in range(len(cols) + 1):
                    c = x < len(cols) and cols[x]
                    if c:
                        x0, gap = (x if x0 is None else x0), 0
                    elif x0 is not None:
                        gap += 1
                        if gap > join or x == len(cols):
                            segs.append((x0, x - gap + 1))
                            x0 = None
                boxes_ = []
                for (a0, a1) in segs:
                    if a1 - a0 < 6:
                        continue
                    ys = np.nonzero(mask[y0:y, a0:a1].any(1))[0]
                    boxes_.append((a0, y0 + ys.min(), a1, y0 + ys.max() + 1))
                out.append(boxes_)
            y0 = None
    return out


def cells(mask):
    """For sheets of loose drawings (specks, splashes): the rows as before, and in
    each row every separate blob given to the nearest main body, one main body
    for each 192 px column that holds anything. -> rows of (box, mask)."""
    out = []
    for row in bands(mask, 4000):
        y0, y1 = min(b[1] for b in row), max(b[3] for b in row)
        lab, n = ndimage.label(mask[y0:y1], structure=np.ones((3, 3)))
        idx = list(range(1, n + 1))
        area = ndimage.sum(mask[y0:y1], lab, idx)
        cen = ndimage.center_of_mass(mask[y0:y1], lab, idx)
        anchor = {}
        for i in range(n):
            c = int(cen[i][1] // 192)
            if c not in anchor or area[i] > area[anchor[c]]:
                anchor[c] = i
        owner = {}
        for i in range(n):
            owner[i] = min(anchor, key=lambda c: (cen[i][1] - cen[anchor[c]][1]) ** 2 + (cen[i][0] - cen[anchor[c]][0]) ** 2)
        got = []
        for c in sorted(anchor):
            mk = np.zeros(mask.shape, bool)
            mk[y0:y1] = np.isin(lab, [i + 1 for i in range(n) if owner[i] == c])
            ys, xs = np.nonzero(mk)
            got.append(((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1), mk))
        out.append(got)
    return out


def cut_loose(name, scale=None, fit_w=CELL - 1, drop=None):
    """A character sheet whose poses may be in pieces (a hat on the ground) or
    wider than tall: rows and drawings found from the gaps, every piece kept.
    scale=None fits the widest pose to the cell; pass a sheet's own scale to
    keep a second sheet of the same figure the same size."""
    a = np.array(Image.open(os.path.join(SRC, name)).convert('RGB'))
    m = figure_mask2(a)
    if drop is not None:
        m &= ~drop(a)
    b = cells(m)
    assert [len(r) for r in b] == [COLS] * ROWS, '%s: %s' % (name, [len(r) for r in b])
    wmax = max(x[2] - x[0] for r in b for x, _ in r)
    hmax = max(x[3] - x[1] for r in b for x, _ in r)
    s = scale if scale else min(fit_w / float(wmax), (FOOT + 1.0) / hmax)
    atlas = Image.new('RGBA', (COLS * CELL, ROWS * CELL), (0, 0, 0, 0))
    for row in range(ROWS):
        for col in range(COLS):
            x, mk = b[row][col]
            cell = shrink(a, mk, x, s)[-(FOOT + 1):, :CELL]
            h, w = cell.shape[:2]
            ys, xs = np.nonzero(cell[h // 2:, :, 3])
            cx = xs.mean() if len(xs) and w < CELL - 4 else w / 2.0
            px = int(round(col * CELL + CELL / 2 - cx - 0.5))
            px = max(col * CELL, min(col * CELL + CELL - w, px))
            im = Image.fromarray(cell)
            atlas.paste(im, (px, row * CELL + FOOT + 1 - h), im)
    return atlas, s


def lay(a, rows, cell, s):
    """Drawings with no facings, in square cells of any size: each keeps its
    place across its 192 px column, so a body stays put while a limb reaches
    out or two halves part; lowest point on the cell's second-last row."""
    at = Image.new('RGBA', (8 * cell, len(rows) * cell), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for c, (x, mk) in enumerate(row):
            img = shrink(a, mk, x, s)[-(cell - 1):]
            h, w = img.shape[:2]
            left = cell / 2.0 + ((x[0] + x[2]) / 2.0 - (c * 192 + 96)) * s - w / 2.0
            left = int(round(max(0, min(cell - w, left)))) if w <= cell else 0
            im = Image.fromarray(img[:, :cell])
            at.paste(im, (c * cell + left, r * cell + cell - 1 - h), im)
    return at


def fit(rows, cell):
    s = (cell - 1.0) / max(x[2] - x[0] for r in rows for x, _ in r)
    return min(s, (cell - 1.0) / max(x[3] - x[1] for r in rows for x, _ in r))


def cut_shoggoth():
    """Rows 1 to 3 are the large Shoggoth (creep, lash, split) in 48 px cells,
    rows 4 and 5 the small blob (creep, death) in 32 px cells, all at one
    scale."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-shoggoth.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [8] * 5, [len(r) for r in b]
    s = fit(b[:3], 48)
    out = [lay(a, b[:3], 48, s), lay(a, b[3:], 32, s)]
    out[0].save(os.path.join(OUT, 'shoggoth.png'))
    out[1].save(os.path.join(OUT, 'blob.png'))
    print('shoggoth.png, blob.png: scale %.4f' % s)
    return out


def cut_starspawn():
    """Rows 1 to 4 are the Star-spawn (walk, slam, roar, death) in 64 px cells;
    row 5 is its tentacle coming out of the ground, in 48 px cells at its own
    scale."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-starspawn.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [8] * 5, [len(r) for r in b]
    s1, s2 = fit(b[:4], 64), fit(b[4:], 48)
    out = [lay(a, b[:4], 64, s1), lay(a, b[4:], 48, s2)]
    out[0].save(os.path.join(OUT, 'starspawn.png'))
    out[1].save(os.path.join(OUT, 'tentacle.png'))
    print('starspawn.png: scale %.4f, tentacle.png: scale %.4f' % (s1, s2))
    return out


def cut_icons():
    a = np.array(Image.open(os.path.join(SRC, 'sheet-icons.png')).convert('RGB'))
    m = figure_mask2(a)
    b = bands(m, 8)
    assert [len(r) for r in b] == [8, 6], [len(r) for r in b]
    atlas = Image.new('RGBA', (14 * 32, 32), (0, 0, 0, 0))
    for i, box in enumerate(b[0] + b[1]):
        s = 24.0 / max(box[2] - box[0], box[3] - box[1])
        put(atlas, shrink(a, m, box, s), i * 32 + 16, 16)
    atlas.save(os.path.join(OUT, 'icons.png'))
    return atlas


def cut_effects():
    a = np.array(Image.open(os.path.join(SRC, 'sheet-effects.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [4, 4, 6, 6, 3], [len(r) for r in b]
    out = {}

    def strip(row, cell, fit):
        """One animation: a common scale, each drawing centred left to right and
        kept at its own height in the row."""
        bx = [x[0] for x in b[row]]
        s = fit / float(max(max(x[2] - x[0], x[3] - x[1]) for x in bx))
        mid = (min(x[1] for x in bx) + max(x[3] for x in bx)) / 2.0
        at = Image.new('RGBA', (len(bx) * cell, cell), (0, 0, 0, 0))
        for i, (x, mk) in enumerate(b[row]):
            put(at, shrink(a, mk, x, s), i * cell + cell / 2.0, cell / 2.0 + ((x[1] + x[3]) / 2.0 - mid) * s)
        return at

    # muzzle flash: three pictures, turned to the five drawn facings (down, down-right, right, up-right, up)
    fl = b[0][1:4]
    s = 16.0 / max(x[2] - x[0] for x, _ in fl)
    at = Image.new('RGBA', (3 * 16, 5 * 16), (0, 0, 0, 0))
    for r, ang in enumerate((-90, -45, 0, 45, 90)):
        for i, (x, mk) in enumerate(fl):
            cell = shrink(a, mk, x, s, ang)
            ys, xs = np.nonzero(cell[..., 3])
            cell = cell[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
            put(at, cell[:16, :16], i * 16 + 8, r * 16 + 8)
    out['muzzle'] = at
    out['spark'] = strip(1, 32, 20)
    out['splat'] = strip(2, 32, 32)
    out['mark'] = strip(3, 32, 32)
    for name, (box, mk), size in zip(('bolt', 'ring', 'ward'), b[4], (16, 128, 32)):
        at = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        put(at, shrink(a, mk, box, float(size) / max(box[2] - box[0], box[3] - box[1])), size / 2.0, size / 2.0)
        out[name] = at
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    return out


def cut_shots():
    """The shots sheet: bullets, tracers and pellets in five directions (sheet
    order up .. down, stored down .. up to match the characters' rows), the
    shotgun blast, two cases (not used yet), the psychic bolt and the warning
    mark."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-shots.png')).convert('RGB'))
    m = figure_mask2(a)
    ai = a.astype(int)                              # magenta shut inside a ring or a puff of smoke is still background
    m &= ~((ai[..., 0] > 150) & (ai[..., 2] > 150) & (ai[..., 1] * 10 < np.minimum(ai[..., 0], ai[..., 2]) * 6))
    b = cells(m)
    assert [len(r) for r in b] == [5, 5, 5, 6, 4], [len(r) for r in b]
    out = {}
    for name, row in (('bullet', 0), ('tracer', 1)):
        s = 15.0 / max(max(x[2] - x[0], x[3] - x[1]) for x, _ in b[row])
        at = Image.new('RGBA', (5 * 16, 16), (0, 0, 0, 0))
        for i, (x, mk) in enumerate(reversed(b[row])):
            put(at, shrink(a, mk, x, s)[:16, :16], i * 16 + 8, 8)
        out[name] = at
    # one pellet: the biggest single piece of the right-flying cluster
    x, mk = b[2][2]
    sub = mk[x[1]:x[3], x[0]:x[2]]
    lab = np.zeros(sub.shape, int)
    n = 0
    for sy, sx in zip(*np.nonzero(sub)):
        if lab[sy, sx]:
            continue
        n += 1
        st = [(sy, sx)]
        lab[sy, sx] = n
        while st:
            y, xx = st.pop()
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                yy, x2 = y + dy, xx + dx
                if 0 <= yy < sub.shape[0] and 0 <= x2 < sub.shape[1] and sub[yy, x2] and not lab[yy, x2]:
                    lab[yy, x2] = n
                    st.append((yy, x2))
    rgb = a[x[1]:x[3], x[0]:x[2]].astype(int)
    best, score = 0, 0
    for k in range(1, n + 1):                       # round and dark: a ball, not a smoke tail
        ys, xs = np.nonzero(lab == k)
        hh, ww = ys.max() - ys.min() + 1, xs.max() - xs.min() + 1
        fill = len(ys) / float(hh * ww)
        if 0.7 < ww / float(hh) < 1.4 and fill > 0.6 and len(ys) > score:
            best, score = k, len(ys)
    ys, xs = np.nonzero(lab == best)
    box = (x[0] + xs.min(), x[1] + ys.min(), x[0] + xs.max() + 1, x[1] + ys.max() + 1)
    pm = np.zeros(m.shape, bool)
    pm[x[1]:x[3], x[0]:x[2]] = lab == best
    at = Image.new('RGBA', (16, 16), (0, 0, 0, 0))
    put(at, shrink(a, pm, box, 6.0 / max(box[2] - box[0], box[3] - box[1])), 8, 8)
    out['pellet'] = at
    # the blast, with the drawn barrel taken off, turned to the five facings
    fr = []
    for x, mk in b[3]:
        mk = mk.copy()
        reg = a[x[1]:x[3], x[0]:x[0] + 90].astype(int)
        dull = (reg.max(axis=2) < 215) & (reg.max(axis=2) - reg.min(axis=2) < 70)
        mk[x[1]:x[3], x[0]:x[0] + 90] &= ~dull
        ys, xs = np.nonzero(mk[x[1]:x[3], x[0]:x[2]])
        fr.append(((x[0] + xs.min(), x[1] + ys.min(), x[0] + xs.max() + 1, x[1] + ys.max() + 1), mk))
    s = 30.0 / max(x[2] - x[0] for x, _ in fr)
    at = Image.new('RGBA', (6 * 32, 5 * 32), (0, 0, 0, 0))
    for r, ang in enumerate((-90, -45, 0, 45, 90)):
        for i, (x, mk) in enumerate(fr):
            cell = shrink(a, mk, x, s, ang)
            ys, xs = np.nonzero(cell[..., 3])
            cell = cell[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
            put(at, cell[:32, :32], i * 32 + 16, r * 32 + 16)
    out['blast'] = at
    x, mk = b[4][2]                                 # psychic bolt: one strip, four tiles
    s = min(15.0 / (x[2] - x[0]), 63.0 / (x[3] - x[1]))
    at = Image.new('RGBA', (16, 64), (0, 0, 0, 0))
    cell = shrink(a, mk, x, s)
    im = Image.fromarray(cell)
    at.paste(im, ((16 - cell.shape[1]) // 2, 63 - cell.shape[0]), im)
    out['storm'] = at
    x, mk = b[4][3]                                 # warning mark: 32 px, and again in a 48 px cell
    cell = shrink(a, mk, x, 31.0 / max(x[2] - x[0], x[3] - x[1]))
    at = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    put(at, cell, 16, 16)
    out['warn'] = at
    at = Image.new('RGBA', (48, 48), (0, 0, 0, 0))
    put(at, cell, 24, 24)
    out['warn48'] = at
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    return out


def pink_fringe(a):
    """The third investigator sheet: the magenta that bled into the open hands.
    The fourth pose's pink prongs are drawn that colour and stay."""
    ai = a.astype(int)
    m = (ai[..., 0] > 130) & (ai[..., 2] > 130) & (ai[..., 1] * 10 < np.minimum(ai[..., 0], ai[..., 2]) * 6)
    m[:, 3 * 192:4 * 192] = False
    return m


def centred(a, row, cell, fit_px, keep_y=False):
    """One row of drawings at a common scale, each centred in its own cell;
    keep_y keeps each one's height in the row (a page falling)."""
    bx = [x for x, _ in row]
    s = fit_px / float(max(max(x[2] - x[0], x[3] - x[1]) for x in bx))
    if keep_y:
        s = min(s, (cell - 1.0) / (max(x[3] for x in bx) - min(x[1] for x in bx)))
    mid = (min(x[1] for x in bx) + max(x[3] for x in bx)) / 2.0
    at = Image.new('RGBA', (len(row) * cell, cell), (0, 0, 0, 0))
    for i, (x, mk) in enumerate(row):
        dy = ((x[1] + x[3]) / 2.0 - mid) * s if keep_y else 0
        img = shrink(a, mk, x, s)[:cell, :cell]
        put(at, img, i * cell + cell / 2.0, cell / 2.0 + dy)
    return at


def turned(a, frames, cell, s, reach, base_left=False):
    """Drawings that point right, turned to the five drawn facings (rows down,
    down-right, right, up-right, up). With base_left the drawing's left edge is
    its root (a flame at a muzzle): the root sits `reach` px behind the cell's
    centre along the facing, so the game puts the centre that far ahead."""
    at = Image.new('RGBA', (len(frames) * cell, 5 * cell), (0, 0, 0, 0))
    mid = (min(x[1] for x, _ in frames) + max(x[3] for x, _ in frames)) / 2.0
    for i, (x, mk) in enumerate(frames):
        side = int(max(x[2] - x[0], x[3] - x[1]) * 2.4) | 1
        c2, a2 = Image.new('RGB', (side, side)), Image.new('L', (side, side))
        m = mk[x[1]:x[3], x[0]:x[2]]
        rgb = Image.fromarray((a[x[1]:x[3], x[0]:x[2]].astype(np.float64) * m[..., None]).astype(np.uint8))
        if base_left:
            off = (side // 2, int(round(side / 2.0 + x[1] - mid)))
        else:
            off = ((side - (x[2] - x[0])) // 2, (side - (x[3] - x[1])) // 2)
        c2.paste(rgb, off)
        a2.paste(Image.fromarray((m * 255).astype(np.uint8)), off)
        for r, ang in enumerate((-90, -45, 0, 45, 90)):
            cr, ar = c2.rotate(ang, Image.BICUBIC), a2.rotate(ang, Image.BICUBIC)
            n = max(1, int(round(side * s)))
            al = np.array(ar.resize((n, n), Image.LANCZOS)).astype(np.float64) / 255.0
            col = np.array(cr.resize((n, n), Image.LANCZOS)).astype(np.float64) / np.maximum(al, 0.05)[..., None]
            img = np.zeros((n, n, 4), np.uint8)
            img[..., :3] = np.clip(col, 0, 255)
            img[..., 3] = np.where(al >= 0.5, 255, 0)
            rad = np.radians(-ang)
            ox = cell / 2.0 - (reach * np.cos(rad) if base_left else 0)
            oy = cell / 2.0 - (reach * np.sin(rad) if base_left else 0)
            px, py = int(round(i * cell + ox - n / 2.0)), int(round(r * cell + oy - n / 2.0))
            tile = Image.new('RGBA', (cell, cell), (0, 0, 0, 0))
            im = Image.fromarray(img)
            tile.paste(im, (px - i * cell, py - r * cell), im)
            at.paste(tile, (i * cell, r * cell))
    return at


def cut_eldritch():
    """Three weapon icons; the Elder Sign bolt in five directions (sheet order
    up .. down, stored down .. up); the sonic wave, whose right-flying drawing
    is turned to the five facings because two of the sheet's five are drawn the
    wrong way round; the black flame, six pictures reaching right, turned the
    same way about its root. The last row (a burning creature) is not cut: the
    game shows burning with a palette."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-eldritch.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [3, 5, 5, 6, 6], [len(r) for r in b]
    out = {}
    # 22 px long, so the sign itself reads; the cell keeps the leading 16 px and the tail is cut
    s = 22.0 / max(max(x[2] - x[0], x[3] - x[1]) for x, _ in b[1])
    at = Image.new('RGBA', (5 * 16, 16), (0, 0, 0, 0))
    lead = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1))          # sheet order: up, up-right, right, down-right, down
    for i, ((x, mk), (lx, ly)) in enumerate(reversed(list(zip(b[1], lead)))):
        img = shrink(a, mk, x, s)
        h, w = img.shape[:2]
        x0 = max(0, (w - 16) // 2 if lx == 0 else w - 16)
        y0 = max(0, (h - 16) // 2 if ly == 0 else (0 if ly < 0 else h - 16))
        put(at, img[y0:y0 + 16, x0:x0 + 16], i * 16 + 8, 8)
    out['sign'] = at
    x = b[2][2][0]
    out['wave'] = turned(a, [b[2][2]], 32, 31.0 / max(x[2] - x[0], x[3] - x[1]), 0)
    out['flame'] = turned(a, b[3], 48, 40.0 / max(x[2] - x[0] for x, _ in b[3]), 16, True)
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    return out, a, b


def cut_rites(eld):
    """The Hand (8 pictures, 64 px cells, standing on its crack), the Eye (8
    opening and 4 closing, 64 px, centred), the Necronomicon (8, 48 px) and the
    page strike (6, 32 px, falling within its cell). Also the six new relic
    icons: the three weapons from the other sheet, then hand, eye and book."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-rites.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [8, 8, 4, 8, 6], [len(r) for r in b]
    out = {}
    out['hand'] = lay(a, b[:1], 64, fit(b[:1], 64))
    eye = b[1] + b[2]
    out['eye'] = centred(a, eye, 64, 63.0)
    out['book'] = lay(a, b[3:4], 48, fit(b[3:4], 48))
    out['page'] = centred(a, b[4], 32, 31.0, True)
    ea, eb = eld
    at = Image.new('RGBA', (6 * 32, 32), (0, 0, 0, 0))
    for i, (src, (x, mk)) in enumerate([(ea, eb[0][0]), (ea, eb[0][1]), (ea, eb[0][2]), (a, b[0][3]), (a, b[1][7]), (a, b[3][0])]):
        put(at, shrink(src, mk, x, 24.0 / max(x[2] - x[0], x[3] - x[1])), i * 32 + 16, 16)
    out['icons3'] = at
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    return out


def cut_set9():
    """The ninth set. sheet-relics2.png: nine relic icons (24 px in 32 px cells),
    the Symbiote tumbling (8, 32 px cells) and striking (6). sheet-manifest.png
    on a strict 256 px grid: the tide's edge (6 pictures, 64 lines tall so they
    stack, flush to the left of 48 px cells), a splash (6, 32 px, standing on
    the cell's foot), the growth spreading and alive (12, 48 px, one scale)."""
    a = np.array(Image.open(os.path.join(SRC, 'sheet-relics2.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [8, 1, 8, 6], [len(r) for r in b]
    out = {}
    at = Image.new('RGBA', (9 * 32, 32), (0, 0, 0, 0))
    for i, (x, mk) in enumerate(b[0] + b[1]):
        put(at, shrink(a, mk, x, 24.0 / max(x[2] - x[0], x[3] - x[1])), i * 32 + 16, 16)
    out['icons4'] = at
    out['sym'] = centred(a, b[2], 32, 22.0)
    out['symhit'] = centred(a, b[3], 32, 31.0, True)
    a = np.array(Image.open(os.path.join(SRC, 'sheet-manifest.png')).convert('RGB'))
    m = figure_mask2(a) & ~pink_fringe(a)
    ys, xs = np.nonzero(m[:256].reshape(256, 6, 256).any(1))        # the water's box, the same in all six cells
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    s = 64.0 / (y1 - y0)
    at = Image.new('RGBA', (6 * 48, 64), (0, 0, 0, 0))
    for i in range(6):
        img = shrink(a, m, (i * 256 + x0, y0, i * 256 + x1, y1), s)[:64, :48]
        at.paste(Image.fromarray(img), (i * 48, 0), Image.fromarray(img))
    out['tide'] = at
    b = []
    for r in (1, 2, 3):                                             # the sheet keeps its 256 px grid
        row = []
        for c in range(6):
            mk = np.zeros(m.shape, bool)
            mk[r * 256:r * 256 + 256, c * 256:c * 256 + 256] = m[r * 256:r * 256 + 256, c * 256:c * 256 + 256]
            ys, xs = np.nonzero(mk)
            row.append(((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1), mk))
        b.append(row)
    sp = b[0]
    s = min(31.0 / max(x[2] - x[0] for x, _ in sp), 31.0 / max(x[3] - x[1] for x, _ in sp))
    at = Image.new('RGBA', (6 * 32, 32), (0, 0, 0, 0))
    foot = max(x[3] for x, _ in sp)
    for i, (x, mk) in enumerate(sp):                                # each keeps its height above the common foot
        img = shrink(a, mk, x, s)
        im = Image.fromarray(img)
        at.paste(im, (i * 32 + 16 - img.shape[1] // 2, 31 - int(round((foot - x[3]) * s)) - img.shape[0]), im)
    out['splash'] = at
    out['growth'] = centred(a, b[1] + b[2], 48, 47.0)
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 4
    con = Image.new('RGB', (12 * 48 * k, sum(v.size[1] * k + 8 for v in out.values()) + 64 * 3 * k), (70, 70, 78))
    y = 0
    for v in out.values():
        big = v.resize((v.size[0] * k, v.size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    for i in range(6):                                              # the tide stacked three high: any seam shows here
        t = out['tide'].crop((i * 48, 0, i * 48 + 48, 64)).resize((48 * k, 64 * k), Image.NEAREST)
        for j in range(3):
            con.paste(t, (i * 56 * k, y + j * 64 * k), t)
    con.save(os.path.join(OUT, 'contact_set9.png'))
    return out


def lay_foot(a, row, cell, s):
    """One row of drawings at scale s: each keeps its place across its 192 px
    column and its height above the row's lowest point, which goes on the
    cell's second-last row. Used where smoke or scraps hang above the ground."""
    foot = max(x[3] for x, _ in row)
    at = Image.new('RGBA', (len(row) * cell, cell), (0, 0, 0, 0))
    for c, (x, mk) in enumerate(row):
        img = shrink(a, mk, x, s)
        h, w = img.shape[:2]
        left = int(round(cell / 2.0 + ((x[0] + x[2]) / 2.0 - (c * 192 + 96)) * s - w / 2.0))
        top = cell - 1 - int(round((foot - x[3]) * s)) - h
        tile = Image.new('RGBA', (cell, cell), (0, 0, 0, 0))
        im = Image.fromarray(img)
        tile.paste(im, (left, top), im)
        at.paste(tile, (c * cell, 0))
    return at


def cut_set10(inv_scale):
    """The tenth set, Nyarlathotep in Miskatonic. sheet-copy.png: the false
    double, cut like the investigator at his scale. sheet-decept.png: four false
    relics drawn twice (24 px bodies in 32 px cells, their loose pieces kept),
    a false relic found out (6, 32 px), the copy forming and undone (6 each,
    32 px, at the copy's own height, feet on row 30), the mask (8, 64 px)."""
    out = {}
    copy, s = cut_loose('sheet-copy.png', inv_scale)
    out['copy'] = copy
    print('copy.png: scale %.4f' % s)
    a = np.array(Image.open(os.path.join(SRC, 'sheet-decept.png')).convert('RGB'))
    b = cells(figure_mask2(a))
    assert [len(r) for r in b] == [8, 6, 6, 6, 8], [len(r) for r in b]
    at = Image.new('RGBA', (8 * 32, 32), (0, 0, 0, 0))
    for i, (x, mk) in enumerate(b[0]):
        lab, n = ndimage.label(ndimage.binary_dilation(mk, iterations=4))
        big = 1 + int(np.argmax(ndimage.sum(mk, lab, range(1, n + 1))))
        ys, xs = np.nonzero(mk & (lab == big))
        s1 = 24.0 / max(xs.max() + 1 - xs.min(), ys.max() + 1 - ys.min())
        img = shrink(a, mk, x, s1)
        cx = ((xs.min() + xs.max() + 1) / 2.0 - x[0]) * s1
        cy = ((ys.min() + ys.max() + 1) / 2.0 - x[1]) * s1
        tile = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        im = Image.fromarray(img)
        tile.paste(im, (int(round(16 - cx)), int(round(16 - cy))), im)
        at.paste(tile, (i * 32, 0))
    out['false'] = at
    out['found'] = centred(a, b[1], 32, 31.0)
    man = b[2][5][0]
    cy0, cy1 = np.nonzero(np.array(copy)[:32, :32, 3])[0][[0, -1]]
    s2 = (cy1 + 1 - cy0) / float(man[3] - man[1])
    out['forming'] = lay_foot(a, b[2], 32, s2)
    at = lay_foot(a, b[3], 32, s2)
    out['undone'] = at
    s3 = 63.0 / max(x[3] for x, _ in b[4]) * 1.0
    s3 = 63.0 / (max(x[3] for x, _ in b[4]) - min(x[1] for x, _ in b[4]))
    s3 = min(s3, 63.0 / max(x[2] - x[0] for x, _ in b[4]))
    out['mask'] = lay_foot(a, b[4], 64, s3)
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 4
    con = Image.new('RGB', (8 * 64 * k, sum(v.size[1] * k + 8 for v in out.values())), (70, 70, 78))
    y = 0
    for v in out.values():
        big = v.resize((v.size[0] * k, v.size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_set10.png'))
    return out


def cut_big(name, cw=64, ch=96):
    """The top row of a character's first sheet (facing down: six walk frames,
    aim, fire) at three times the game's size, for the character select screen:
    cw x ch cells, feet on the second-last row."""
    a = np.array(Image.open(os.path.join(SRC, name)).convert('RGB'))
    mask = figure_mask(a)
    bx = boxes(mask)
    row = [bx[(0, c)] for c in range(COLS)]
    s = (ch - 2.0) / max(b[3] - b[1] for b in row)
    at = Image.new('RGBA', (COLS * cw, ch), (0, 0, 0, 0))
    for c, (x0, y0, x1, y1, seen, (ox, oy)) in enumerate(row):
        m = np.zeros(mask.shape, bool)
        m[oy:oy + seen.shape[0], ox:ox + seen.shape[1]] = seen
        img = shrink(a, m, (x0, y0, x1, y1), s)
        h, w = img.shape[:2]
        ys, xs = np.nonzero(img[h // 2:, :, 3])
        left = int(round(cw / 2.0 - xs.mean() - 0.5))
        left = max(0, min(cw - w, left))
        im = Image.fromarray(img)
        at.paste(im, (c * cw + left, ch - 1 - h), im)
    return at


def cut_set11():
    """The eleventh set: the archivist, a second investigator, on the detective's
    three sheets (v3/sheet-archivist*.png). Her third sheet is drawn an eighth
    larger than her first, so it is cut smaller by the ratio of the standing
    heights (145 to 164 px). Also both investigators large, for the select screen."""
    out = {}
    out['archivist'], s = cut('sheet-archivist.png', 30, figure_mask)
    print('archivist.png: scale %.4f' % s)
    out['archivist2'], _ = cut_loose('sheet-archivist2.png', s)
    out['archivist3'], _ = cut_loose('sheet-archivist3.png', s * 145.0 / 164.0, drop=pink_fringe)
    # her third sheet came back whiter and redder-haired than the other two: its colours are
    # brought to the first sheet's, channel by channel (mean and spread of the drawn pixels)
    ref = np.array(out['archivist']).astype(np.float64)
    arr = np.array(out['archivist3']).astype(np.float64)
    on, ron = arr[..., 3] > 0, ref[..., 3] > 0
    tone = []
    for ch in range(3):
        v = arr[..., ch][on]
        tone.append((v.mean(), max(v.std(), 1.0), ref[..., ch][ron].mean(), ref[..., ch][ron].std()))
        arr[..., ch][on] = np.clip((v - tone[-1][0]) / tone[-1][1] * tone[-1][3] + tone[-1][2], 0, 255)
    out['archivist3'] = Image.fromarray(arr.astype(np.uint8))
    out['big_detective'] = cut_big('sheet-investigator.png')
    out['big_archivist'] = cut_big('sheet-archivist.png')
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 4
    con = Image.new('RGB', (COLS * CELL * k, (ROWS * CELL * k + 8) * 3), (70, 70, 78))
    for i, n in enumerate(('archivist', 'archivist2', 'archivist3')):
        big = out[n].resize((out[n].size[0] * k, out[n].size[1] * k), Image.NEAREST)
        con.paste(big, (0, i * (ROWS * CELL * k + 8)), big)
    con.save(os.path.join(OUT, 'contact_archivist.png'))
    con = Image.new('RGB', (COLS * 64 * 2, 96 * 2 * 2 + 8), (70, 70, 78))
    for i, n in enumerate(('big_detective', 'big_archivist')):
        big = out[n].resize((out[n].size[0] * 2, out[n].size[1] * 2), Image.NEAREST)
        con.paste(big, (0, i * (96 * 2 + 8)), big)
    con.save(os.path.join(OUT, 'contact_select.png'))
    return out, s, tone


def cut_witness(name, px=44, cell=48, tone=None):
    """The last pose of a third sheet's bottom row (seen from behind, looking up)
    at px tall in a square cell, feet on its second-last row: the witness of the
    20:00 scene, cut from the full-size drawing and not blown up from the game's."""
    a = np.array(Image.open(os.path.join(SRC, name)).convert('RGB'))
    x, mk = cells(figure_mask2(a) & ~pink_fringe(a))[4][7]
    img = shrink(a, mk, x, px / float(x[3] - x[1])).astype(np.float64)
    if tone:
        on = img[..., 3] > 0
        for ch, (m0, s0, m1, s1) in enumerate(tone):
            img[..., ch][on] = np.clip((img[..., ch][on] - m0) / s0 * s1 + m1, 0, 255)
    img = img.astype(np.uint8)
    h, w = img.shape[:2]
    ys, xs = np.nonzero(img[h // 2:, :, 3])
    tile = Image.new('RGBA', (cell, cell), (0, 0, 0, 0))
    im = Image.fromarray(img)
    tile.paste(im, (int(round(cell / 2.0 - xs.mean() - 0.5)), cell - 1 - h), im)
    return tile


def cut_set12(arc_scale, tone):
    """The twelfth set. sheet-copy2.png: the archivist's false double, cut like
    the first copy at her scale. sheet-deaths.png: six pictures of dying for the
    Deep One, the cultist, the Mi-Go and the Hunting Horror, each row at the
    scale that makes its first picture as tall as the creature is in the game,
    feet on row 30. And the two investigators seen from behind for the 20:00
    scene, whose new foreground (plate-sea2.png) has nobody painted on it."""
    out = {}
    out['copy2'], _ = cut_loose('sheet-copy2.png', arc_scale)
    for n in ('copy', 'copy2'):
        al = np.array(Image.open(os.path.join(OUT, n + '.png')) if n == 'copy' else out[n])[:32, :32, 3]
        ys = np.nonzero(al.any(1))[0]
        print('%s.png: first picture %d px tall' % (n, ys[-1] + 1 - ys[0]))
    # The deaths came back in colours of their own (a brown cultist, a grey Horror) and with
    # a magenta-tinted rim. The rim goes; each row is then brought to its creature's colours
    # (channel means and spreads of the first three pictures against the creature walking)
    # and every pixel set to the nearest of the 15 colours the creature already has in the
    # game, so a creature dies in its own palette.
    import ngimg
    a = np.array(Image.open(os.path.join(SRC, 'sheet-deaths.png')).convert('RGB'))
    m = figure_mask2(a)
    ai = a.astype(int)
    rim = (ai[..., 0] - ai[..., 1] > 45) & (ai[..., 2] - ai[..., 1] > 45) & ndimage.binary_dilation(~m, iterations=2)
    b = cells(m & ~rim)
    assert [len(r) for r in b] == [6, 6, 6, 6], [len(r) for r in b]
    at = Image.new('RGBA', (6 * 32, 4 * 32), (0, 0, 0, 0))
    for i, ref in enumerate(('deepone.png', 'cultist.png', 'migo.png', 'horror.png')):
        al = np.array(Image.open(os.path.join(OUT, ref)))[:32, :32, 3]          # facing down, first picture
        ys, xs = np.nonzero(al)
        x = b[i][0][0]
        s = min((ys.max() + 1.0 - ys.min()) / (x[3] - x[1]), 31.0 / max(q[2] - q[0] for q, _ in b[i]))
        if i == 3:                                                              # the Horror is wings: match its span
            s = min((xs.max() + 1.0 - xs.min()) / (x[2] - x[0]), 31.0 / max(q[3] - q[1] for q, _ in b[i]))
        print('deaths row %d (%s): scale %.4f' % (i, ref, s))
        row = np.array(lay_foot(a, b[i], 32, s)).astype(np.float64)
        game = np.array(Image.open(os.path.join(OUT, ref)))
        _, pw = ngimg.fit_sprite(game)
        pal = np.array([ngimg.ng_rgb(w) for w in pw], np.float64)
        walk = game[:32, :6 * 32].astype(np.float64)
        on, won, first = row[..., 3] > 0, walk[..., 3] > 0, np.zeros(row.shape[:2], bool)
        first[:, :3 * 32] = True
        for ch in range(3):
            v = row[..., ch][on & first]
            row[..., ch][on] = np.clip((row[..., ch][on] - v.mean()) / max(v.std(), 1.0) * walk[..., ch][won].std() + walk[..., ch][won].mean(), 0, 255)
        px = row[..., :3][on]
        row[..., :3][on] = pal[((px[:, None, :] - pal[None, :, :]) ** 2).sum(-1).argmin(1)]
        at.paste(Image.fromarray(row.astype(np.uint8)), (0, i * 32))
    out['deaths'] = at
    out['wit_detective'] = cut_witness('sheet-inv3.png')
    out['wit_archivist'] = cut_witness('sheet-archivist3.png', tone=tone)
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 4
    con = Image.new('RGB', (COLS * CELL * k, (ROWS * CELL + 4 * 32 + 48) * k + 24), (70, 70, 78))
    y = 0
    for n in ('copy2', 'deaths'):
        big = out[n].resize((out[n].size[0] * k, out[n].size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    for i, n in enumerate(('wit_detective', 'wit_archivist')):
        big = out[n].resize((48 * k, 48 * k), Image.NEAREST)
        con.paste(big, (i * 52 * k, y), big)
    for i, ref in enumerate(('deepone.png', 'cultist.png', 'migo.png', 'horror.png')):   # the living creature beside its death
        big = Image.open(os.path.join(OUT, ref)).crop((0, 0, 32, 32)).resize((32 * k, 32 * k), Image.NEAREST)
        con.paste(big, (6 * 32 * k + 8, ROWS * CELL * k + 8 + i * 32 * k), big)
    con.save(os.path.join(OUT, 'contact_set12.png'))
    return out


def cut_set13():
    """The thirteenth set. sheet-decept2.png: the archivist's copy forming and
    undone (6 each, 32 px, at her copy's height, feet on row 30), like rows 3
    and 4 of the first sheet. sheet-bestiary.png: eight portraits in 384 x 512
    cells, all at one scale in 96 x 112 cells, standing on the bottom row.
    (plate-azathoth.png is a full picture and goes straight to the generator.)"""
    out = {}
    a = np.array(Image.open(os.path.join(SRC, 'sheet-decept2.png')).convert('RGB'))
    m = figure_mask2(a)
    ai = a.astype(int)                                              # the magenta-tinted rim goes, as on the deaths
    rim = (ai[..., 0] - ai[..., 1] > 40) & (ai[..., 2] - ai[..., 1] > 40) & ndimage.binary_dilation(~m, iterations=3)
    b = cells(m & ~rim)
    assert [len(r) for r in b] == [6, 6], [len(r) for r in b]
    copy = np.array(Image.open(os.path.join(OUT, 'copy2.png')))
    cy0, cy1 = np.nonzero(copy[:32, :32, 3].any(1))[0][[0, -1]]
    woman = b[0][5][0]
    s2 = (cy1 + 1 - cy0) / float(woman[3] - woman[1])
    out['forming2'] = lay_foot(a, b[0], 32, s2)
    out['undone2'] = lay_foot(a, b[1], 32, s2)
    # the sheet's greys came back violet and its torn pages pink: both rows are brought to
    # plain greys, with the pale parts (the blank face, the pages) warmed to the first copy's cream
    for n in ('forming2', 'undone2'):
        arr = np.array(out[n]).astype(np.float64)
        lum = arr[..., :3] @ np.array([0.30, 0.59, 0.11])
        for ch, warm in enumerate((1.0, 0.94, 0.84)):
            v = lum + (arr[..., ch] - lum) * 0.15
            arr[..., ch] = np.clip(np.where(lum > 140, v * warm, v), 0, 255)
        out[n] = Image.fromarray(arr.astype(np.uint8))
    print('forming2.png, undone2.png: scale %.4f' % s2)
    a = np.array(Image.open(os.path.join(SRC, 'sheet-bestiary.png')).convert('RGB'))
    m = figure_mask2(a)
    got = []
    for i in range(8):
        mk = np.zeros(m.shape, bool)
        y0, x0 = (i // 4) * 512, (i % 4) * 384
        mk[y0:y0 + 512, x0:x0 + 384] = m[y0:y0 + 512, x0:x0 + 384]
        lab, n = ndimage.label(mk)                                  # the portrait is the big piece: specks of noise go
        keep = 1 + np.nonzero(ndimage.sum(mk, lab, range(1, n + 1)) >= 200)[0]
        mk &= np.isin(lab, keep)
        ys, xs = np.nonzero(mk)
        got.append(((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1), mk))
    s3 = min(96.0 / max(x[2] - x[0] for x, _ in got), 112.0 / max(x[3] - x[1] for x, _ in got))
    print('bestiary.png: scale %.4f, largest %d x %d' % (s3, max(x[2] - x[0] for x, _ in got), max(x[3] - x[1] for x, _ in got)))
    at = Image.new('RGBA', (8 * 96, 112), (0, 0, 0, 0))
    for i, (x, mk) in enumerate(got):
        img = shrink(a, mk, x, s3)[:112, :96]
        h, w = img.shape[:2]
        im = Image.fromarray(img)
        at.paste(im, (i * 96 + (96 - w) // 2, 112 - h), im)
    out['bestiary'] = at
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 3
    con = Image.new('RGB', (8 * 96 * k, (112 + 64) * k + 24), (70, 70, 78))
    big = at.resize((at.size[0] * k, at.size[1] * k), Image.NEAREST)
    con.paste(big, (0, 0), big)
    for i, n in enumerate(('forming2', 'undone2')):
        big = out[n].resize((out[n].size[0] * k, out[n].size[1] * k), Image.NEAREST)
        con.paste(big, (i * (6 * 32 * k + 24), 112 * k + 8), big)
    con.save(os.path.join(OUT, 'contact_set13.png'))
    return out


def cut_set14():
    """The fourteenth set. sheet-bestiary2.png: four presences in the top row of
    384 x 512 cells, cut as the first eight were. sheet-tentacles.png: the
    Dreamer's two tentacles, six pictures each in 256 x 512 cells; every cell is
    brought to 48 x 96 as it stands, so the base stays where it was drawn."""
    out = {}
    a = np.array(Image.open(os.path.join(SRC, 'sheet-bestiary2.png')).convert('RGB'))
    m = figure_mask2(a)
    got = []
    for i in range(4):
        mk = np.zeros(m.shape, bool)
        x0 = i * 384
        mk[:512, x0:x0 + 384] = m[:512, x0:x0 + 384]
        lab, n = ndimage.label(mk)
        keep = 1 + np.nonzero(ndimage.sum(mk, lab, range(1, n + 1)) >= 200)[0]
        mk &= np.isin(lab, keep)
        ys, xs = np.nonzero(mk)
        got.append(((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1), mk))
    s3 = min(96.0 / max(x[2] - x[0] for x, _ in got), 112.0 / max(x[3] - x[1] for x, _ in got))
    print('bestiary2.png: scale %.4f, largest %d x %d' % (s3, max(x[2] - x[0] for x, _ in got), max(x[3] - x[1] for x, _ in got)))
    at = Image.new('RGBA', (4 * 96, 112), (0, 0, 0, 0))
    for i, (x, mk) in enumerate(got):
        img = shrink(a, mk, x, s3)[:112, :96]
        h, w = img.shape[:2]
        im = Image.fromarray(img)
        at.paste(im, (i * 96 + (96 - w) // 2, 112 - h), im)
    out['bestiary2'] = at
    a = np.array(Image.open(os.path.join(SRC, 'sheet-tentacles.png')).convert('RGB'))
    m = figure_mask2(a)
    lab, n = ndimage.label(m)
    m &= np.isin(lab, 1 + np.nonzero(ndimage.sum(m, lab, range(1, n + 1)) >= 400)[0])
    at = Image.new('RGBA', (12 * 48, 96), (0, 0, 0, 0))
    for i in range(12):
        x0, y0 = (i % 6) * 256, (i // 6) * 512
        img = shrink(a, m, (x0, y0, x0 + 256, y0 + 512), 0.1875)
        assert img.shape[:2] == (96, 48), img.shape
        at.paste(Image.fromarray(img), (i * 48, 0))
    out['tentacles'] = at
    for k, v in out.items():
        v.save(os.path.join(OUT, k + '.png'))
    k = 3
    con = Image.new('RGB', (12 * 48 * k, (112 + 96) * k + 8), (70, 70, 78))
    y = 0
    for n in ('bestiary2', 'tentacles'):
        big = out[n].resize((out[n].size[0] * k, out[n].size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_set14.png'))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    sheets = []
    for name, out, th, fn in (('sheet-investigator.png', 'investigator.png', 30, figure_mask),
                              ('sheet-deepone.png', 'deepone.png', 31, figure_mask),
                              ('sheet-cultist.png', 'cultist.png', 30, figure_mask2)):
        atlas, s = cut(name, th, fn)
        atlas.save(os.path.join(OUT, out))
        print('%s: scale %.4f' % (out, s))
        sheets.append(atlas)
        if out == 'investigator.png':
            inv_scale = s
    for name, out, sc in (('sheet-investigator2.png', 'investigator2.png', inv_scale), ('sheet-inv3.png', 'investigator3.png', inv_scale),
                          ('sheet-migo.png', 'migo.png', None),
                          ('sheet-horror.png', 'horror.png', None)):
        atlas, s = cut_loose(name, sc, drop=pink_fringe if out == 'investigator3.png' else None)
        atlas.save(os.path.join(OUT, out))
        print('%s: scale %.4f' % (out, s))
        sheets.append(atlas)
    k = 4
    con = Image.new('RGB', (COLS * CELL * k, (ROWS * CELL * k + 8) * len(sheets)), (70, 70, 78))
    for i, at in enumerate(sheets):
        big = at.resize((at.size[0] * k, at.size[1] * k), Image.NEAREST)
        con.paste(big, (0, i * (ROWS * CELL * k + 8)), big)
    con.save(os.path.join(OUT, 'contact.png'))
    icons, fx = cut_icons(), cut_effects()
    shog = cut_shoggoth()
    con = Image.new('RGB', (8 * 48 * k, (3 * 48 + 2 * 32) * k + 8), (70, 70, 78))
    y = 0
    for at in shog:
        big = at.resize((at.size[0] * k, at.size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_shoggoth.png'))
    spawn = cut_starspawn()
    con = Image.new('RGB', (8 * 64 * k, (4 * 64 + 48) * k + 8), (70, 70, 78))
    y = 0
    for at in spawn:
        big = at.resize((at.size[0] * k, at.size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_starspawn.png'))
    big = sheets[-1].resize((COLS * CELL * k, ROWS * CELL * k), Image.NEAREST)
    con = Image.new('RGB', big.size, (70, 70, 78))
    con.paste(big, (0, 0), big)
    con.save(os.path.join(OUT, 'contact_horror.png'))
    sh = cut_shots()
    con = Image.new('RGB', (6 * 32 * k, (16 * 3 + 160 + 64 + 32 + 48) * k + 60), (70, 70, 78))
    y = 0
    for n in ('bullet', 'tracer', 'pellet', 'blast', 'storm', 'warn', 'warn48'):
        big = sh[n].resize((sh[n].size[0] * k, sh[n].size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_shots.png'))
    eld, ea, eb = cut_eldritch()
    rites = cut_rites((ea, eb))
    eld.update(rites)
    order = ('icons3', 'sign', 'wave', 'flame', 'hand', 'eye', 'book', 'page')
    con = Image.new('RGB', (12 * 64 * 3, sum(eld[n].size[1] * 3 + 8 for n in order)), (70, 70, 78))
    y = 0
    for n in order:
        big = eld[n].resize((eld[n].size[0] * 3, eld[n].size[1] * 3), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_set7.png'))
    big = sheets[4].resize((COLS * CELL * k, ROWS * CELL * k), Image.NEAREST)
    con = Image.new('RGB', big.size, (70, 70, 78))
    con.paste(big, (0, 0), big)
    con.save(os.path.join(OUT, 'contact_inv3.png'))
    cut_set9()
    cut_set10(inv_scale)
    _, arc_scale, tone = cut_set11()
    cut_set12(arc_scale, tone)
    cut_set13()
    cut_set14()
    con = Image.new('RGB', (14 * 32 * k, (32 + 80 + 32 * 4 + 16 + 128) * k + 80), (70, 70, 78))
    y = 0
    for at in [icons] + [fx[n] for n in ('muzzle', 'spark', 'splat', 'mark', 'ward', 'bolt', 'ring')]:
        big = at.resize((at.size[0] * k, at.size[1] * k), Image.NEAREST)
        con.paste(big, (0, y), big)
        y += big.size[1] + 8
    con.save(os.path.join(OUT, 'contact_fx.png'))


if __name__ == '__main__':
    main()
