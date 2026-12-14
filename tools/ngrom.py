#!/usr/bin/env python3
"""Pack Neo Geo ROM images into a zip that FinalBurn Neo will load.

FBNeo only loads ROM sets it has a driver for, and it finds files by CRC. A
new game therefore borrows the file names and sizes of a small set the core
knows (the "host" set) and goes in <system dir>/fbneo/patched/, the one place
where the core matches by file name and ignores the CRC
(src/burner/libretro/libretro.cpp, locate_archive and the ignoreCrc path).

  ngrom.py [--host b2b2] --p p.bin --s s.bin --c1 c1.bin --c2 c2.bin --m m.bin [--v v.bin] -o DIR

p.bin is the 68000 program as assembled (big endian); it is stored with each
pair of bytes swapped, which is how P ROM dumps are kept
(ngdevkit-examples build.mk does the same with dd conv=swab).
"""
import argparse
import os
import zipfile

# host sets: file name and size per ROM, from the RomDesc tables in d_neogeo.cpp.
# 'v' may be split over several files; the data is cut in order.
HOSTS = {
    'puzzledp': {                       # small: the toolchain test
        'p': [('202-p1.p1', 0x080000)], 's': [('202-s1.s1', 0x020000)],
        'c1': [('202-c1.c1', 0x100000)], 'c2': [('202-c2.c2', 0x100000)],
        'm': [('202-m1.m1', 0x020000)], 'v': [('202-v1.v1', 0x080000)],
    },
    'b2b2': {                           # 1 MB program, 16 MB sprites, 8 MB samples
        'p': [('b2b2-p1.p1', 0x100000)], 's': [('b2b2-s1.s1', 0x020000)],
        'c1': [('b2b2-c1.c1', 0x800000)], 'c2': [('b2b2-c2.c2', 0x800000)],
        'm': [('b2b2-m1.m1', 0x010000)],
        'v': [('b2b2-v1.v1', 0x400000), ('b2b2-v2.v2', 0x400000)],
    },
}


def load(path, size, fill):
    data = open(path, 'rb').read() if path else b''
    if len(data) > size:
        raise SystemExit('%s is %d bytes, the host slot holds %d' % (path, len(data), size))
    return data + bytes([fill]) * (size - len(data))


def main():
    ap = argparse.ArgumentParser()
    for k in ('p', 's', 'c1', 'c2', 'm', 'v'):
        ap.add_argument('--' + k, default='')
    ap.add_argument('--host', default='puzzledp', choices=sorted(HOSTS))
    ap.add_argument('-o', '--out', required=True, help='directory for <host>.zip')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    path = os.path.join(a.out, a.host + '.zip')
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        for k, parts in HOSTS[a.host].items():
            total = sum(size for _, size in parts)
            data = load(getattr(a, k), total, 0x00 if k in ('v', 'c1', 'c2') else 0xFF)
            if k == 'p':
                b = bytearray(data)
                b[0::2], b[1::2] = data[1::2], data[0::2]
                data = bytes(b)
            at = 0
            for name, size in parts:
                z.writestr(name, data[at:at + size])
                at += size
    print('wrote', path)


if __name__ == '__main__':
    main()
