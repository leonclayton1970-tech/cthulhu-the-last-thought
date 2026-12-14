"""Neo Geo graphics encoding shared by the asset generators.

Formats (each checked against ngdevkit's tiletool.py by gen_ngtest.py --selftest):
  text tile    32 bytes, pixel pairs in column order 2,3,0,1, left pixel in
               the low nibble (wiki.neogeodev.org Fix_graphics_format)
  sprite tile  64 bytes in C1 (planes 0,1) and 64 in C2 (planes 2,3), four
               8x8 blocks in the order top right, bottom right, top left,
               bottom left, bit 0 the leftmost pixel
               (wiki.neogeodev.org Sprite_graphics_format)
  colour       dark bit, R0 G0 B0, then the top four bits of R, G and B
               (wiki.neogeodev.org Colors)
"""
import numpy as np
from PIL import Image


def ng_colour(r, g, b):
    r, g, b = int(r) >> 3, int(g) >> 3, int(b) >> 3
    return (((r & 1) << 14) | ((g & 1) << 13) | ((b & 1) << 12) |
            ((r >> 1) << 8) | ((g >> 1) << 4) | (b >> 1))


def ng_rgb(w):
    r = (((w >> 8) & 15) << 1) | ((w >> 14) & 1)
    g = (((w >> 4) & 15) << 1) | ((w >> 13) & 1)
    b = ((w & 15) << 1) | ((w >> 12) & 1)
    return (r * 255 // 31, g * 255 // 31, b * 255 // 31)


def fix_tile(px):
    """8 rows of 8 colour indices -> 32 bytes"""
    out = bytearray()
    for pair in (2, 3, 0, 1):
        for y in range(8):
            out.append(px[y][pair * 2] | (px[y][pair * 2 + 1] << 4))
    return bytes(out)


def sprite_tile(px):
    """16 rows of 16 colour indices -> (64 bytes for C1, 64 bytes for C2)"""
    c1, c2 = bytearray(), bytearray()
    for bx, by in ((8, 0), (8, 8), (0, 0), (0, 8)):
        for y in range(8):
            planes = [0, 0, 0, 0]
            for x in range(8):
                c = px[by + y][bx + x]
                for p in range(4):
                    planes[p] |= ((c >> p) & 1) << x
            c1 += bytes(planes[0:2])
            c2 += bytes(planes[2:4])
    return bytes(c1), bytes(c2)


def _median_cut(pixels, colours):
    """pixels (n,3) uint8 -> palette (colours,3) uint8, padded with black"""
    if len(pixels) == 0:
        return np.zeros((colours, 3), np.uint8)
    strip = Image.fromarray(pixels.reshape(1, -1, 3).astype(np.uint8), 'RGB')
    q = strip.quantize(colors=colours, method=Image.Quantize.MEDIANCUT, kmeans=3,
                       dither=Image.Dither.NONE)
    pal = np.array(q.getpalette()[:colours * 3], np.uint8).reshape(-1, 3)
    if len(pal) < colours:
        pal = np.vstack([pal, np.zeros((colours - len(pal), 3), np.uint8)])
    return (pal >> 3) << 3


def _nearest(pixels, pal):
    """pixels (n,3), pal (c,3) -> (index (n,), squared error (n,))"""
    d = ((pixels[:, None, :].astype(np.int32) - pal[None, :, :].astype(np.int32)) ** 2).sum(-1)
    i = d.argmin(1)
    return i, d[np.arange(len(pixels)), i]


def fit_sprite(rgba, colours=15):
    """RGBA array (h,w,4), alpha 0 = transparent -> (index array (h,w), 15 colour words).
    One palette for the whole image; index 0 is transparent."""
    h, w, _ = rgba.shape
    mask = rgba[:, :, 3] >= 128
    px = ((rgba[:, :, :3] >> 3) << 3)[mask]
    pal = _median_cut(px, colours)
    idx = np.zeros((h, w), np.uint8)
    if len(px):
        i, _ = _nearest(px, pal)
        idx[mask] = i + 1
    return idx, [ng_colour(*c) for c in pal]


def fit_picture(rgb, k, colours=15, rounds=10, seed=1):
    """RGB array (h,w,3), h and w multiples of 16 -> (tile_pal (ty,tx), idx (h,w) 1..15,
    palettes as (k,15,3) uint8). Tiles share k palettes of 15 colours."""
    h, w, _ = rgb.shape
    ty, tx = h // 16, w // 16
    snap = (rgb >> 3) << 3
    tiles = snap.reshape(ty, 16, tx, 16, 3).transpose(0, 2, 1, 3, 4).reshape(ty * tx, 256, 3)
    n = len(tiles)
    k = min(k, n)
    rng = np.random.default_rng(seed)
    if k == n:
        assign = np.arange(n)
    else:
        f = np.hstack([tiles.mean(1), tiles.std(1)]).astype(np.float64)
        centres = f[rng.choice(n, k, replace=False)]
        for _ in range(12):
            d = ((f[:, None, :] - centres[None, :, :]) ** 2).sum(-1)
            assign = d.argmin(1)
            for c in range(k):
                m = assign == c
                centres[c] = f[m].mean(0) if m.any() else f[rng.integers(n)]
    pals = np.zeros((k, colours, 3), np.uint8)
    for r in range(rounds):
        for c in range(k):
            m = assign == c
            if m.any():
                pals[c] = _median_cut(tiles[m].reshape(-1, 3), colours)
        if k == n:
            break
        err = np.zeros((n, k), np.int64)
        flat = tiles.reshape(-1, 3)
        for c in range(k):
            _, e = _nearest(flat, pals[c])
            err[:, c] = e.reshape(n, 256).sum(1)
        new = err.argmin(1)
        best = err[np.arange(n), new]
        for c in range(k):                         # refill empty palettes with the worst tiles
            if not (new == c).any():
                worst = int(best.argmax())
                new[worst] = c
                best[worst] = 0
        # give the worst served tiles a palette of their own, taken from the palette
        # whose tiles lose least by moving to their second choice
        if r < rounds - 2:
            for _ in range(max(1, k // 8)):
                worst = int(best.argmax())
                if best[worst] < 256 * 3 * 64:
                    break
                order = np.argsort(err, 1)
                second = np.where(order[:, 0] == new, order[:, 1], order[:, 0])
                loss = np.full(k, np.iinfo(np.int64).max)
                for c in range(k):
                    m = new == c
                    if m.any() and c != new[worst]:
                        loss[c] = (err[m, second[m]] - err[m, c]).sum()
                give = int(loss.argmin())
                if loss[give] >= best[worst]:
                    break
                m = new == give
                new[m] = second[m]
                new[worst] = give
                best = err[np.arange(n), new]
                best[worst] = 0
        if (new == assign).all() and r > 0:
            break
        assign = new
    for c in range(k):                             # palettes must match the final grouping
        m = assign == c
        if m.any():
            pals[c] = _median_cut(tiles[m].reshape(-1, 3), colours)
    idx = np.zeros((n, 256), np.uint8)
    for t in range(n):
        i, _ = _nearest(tiles[t], pals[assign[t]])
        idx[t] = i + 1
    idx = idx.reshape(ty, tx, 16, 16).transpose(0, 2, 1, 3).reshape(h, w)
    return assign.reshape(ty, tx), idx, pals


def preview(tile_pal, idx, pals):
    """Rebuild the RGB picture the hardware will show (colours rounded to 5 bits)."""
    h, w = idx.shape
    out = np.zeros((h, w, 3), np.uint8)
    for ty in range(h // 16):
        for tx in range(w // 16):
            p = pals[tile_pal[ty, tx]]
            blk = idx[ty * 16:ty * 16 + 16, tx * 16:tx * 16 + 16]
            out[ty * 16:ty * 16 + 16, tx * 16:tx * 16 + 16] = p[blk - 1]
    return out


class TileBank:
    """Collects 16x16 sprite tiles; tile 0 is always empty. Identical tiles are stored once."""

    def __init__(self):
        self.c1, self.c2 = [bytes(64)], [bytes(64)]
        self.seen = {(bytes(64), bytes(64)): 0}

    def add(self, px):
        a, b = sprite_tile(px)
        key = (a, b)
        if key not in self.seen:
            self.seen[key] = len(self.c1)
            self.c1.append(a)
            self.c2.append(b)
        return self.seen[key]

    def add_always(self, px):
        """Add without sharing, for frames addressed as base + n."""
        a, b = sprite_tile(px)
        self.c1.append(a)
        self.c2.append(b)
        return len(self.c1) - 1

    def __len__(self):
        return len(self.c1)

    def write(self, p1, p2):
        open(p1, 'wb').write(b''.join(self.c1))
        open(p2, 'wb').write(b''.join(self.c2))
