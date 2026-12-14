#!/usr/bin/env python3
"""YM2610 ADPCM-A and ADPCM-B encoders and decoders for the Neo Geo V ROM.

Plain Python with numpy. Nothing here comes from another project's code: the
decoders follow the arithmetic of the emulator the cabinet runs
(tools/emu/fbneo/src/src/burn/snd/fm.c, ADPCMA_calc_chan, and ymdeltat.c,
YM_DELTAT_synthesis_from_external_memory), and the encoders search for the
code that makes those decoders land closest to the wanted sample. The step
tables are the chip's own (docs/neogeo-wiki/ADPCM_codecs.wiki and the two
emulator files give the same numbers).

ADPCM-A  six channels, fixed 8 MHz / 432 = 18518.5 Hz, 4 bits a sample, a
         12 bit accumulator. Two samples in a byte, high nibble first.
ADPCM-B  one channel, rate set by Delta-N: 8 MHz / 144 * Delta-N / 65536
         (1.8 to 55.5 kHz), 4 bits a sample, a 16 bit accumulator.

Both kinds are addressed in 256 byte blocks, and the emulator stops (or
loops) when it reaches the last byte of the last block without playing it,
so a sample of n blocks plays 512 * n - 2 samples.

  ngadpcm.py selftest [--ref tools/ngdevkit/usr/bin/adpcmtool.py]
  ngadpcm.py encode-a in.wav out.bin        ngadpcm.py decode-a in.bin out.wav
  ngadpcm.py encode-b in.wav out.bin --rate 44100
  ngadpcm.py decode-b in.bin out.wav --rate 44100
"""
import argparse
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

YM_CLOCK = 8000000
RATE_A = YM_CLOCK / 432.0               # 18518.5 Hz
RATE_B_MAX = YM_CLOCK / 144.0           # 55555.6 Hz at Delta-N 65536
BLOCK = 256

# ---------------------------------------------------------------- ADPCM-A
A_STEPS = (16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73,
           80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279,
           307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
           1060, 1166, 1282, 1411, 1552)
A_ADJ = (-1, -1, -1, -1, 2, 5, 7, 9)
# change of the accumulator for each step index and code
A_DELTA = [[((2 * (n & 7) + 1) * s // 8) * (-1 if n & 8 else 1) for n in range(16)]
           for s in A_STEPS]
A_MAX = 2047
A_MIN = -2048


def decode_a(data):
    """ADPCM-A bytes to the 12 bit accumulator values, as FBNeo computes them.

    A positive overflow wraps to negative; a negative one is left to run on
    (fm.c only tests the bits above bit 10), so the encoder never overflows.
    """
    out = np.empty(len(data) * 2, dtype=np.int32)
    acc = 0
    step = 0
    i = 0
    for byte in data:
        for n in (byte >> 4, byte & 15):
            acc += A_DELTA[step][n]
            if acc & ~0x7FF:
                acc |= ~0xFFF
            else:
                acc &= 0xFFF
            step += A_ADJ[n & 7]
            if step < 0:
                step = 0
            elif step > 48:
                step = 48
            out[i] = acc
            i += 1
    return out


def encode_a(pcm12):
    """12 bit samples (-2048..2047) to ADPCM-A bytes. An odd count gets one
    more sample of silence. The accumulator is kept inside 12 bits."""
    x = [int(v) for v in np.clip(np.asarray(pcm12), A_MIN + 8, A_MAX - 8)]
    if len(x) & 1:
        x.append(0)
    out = bytearray(len(x) // 2)
    acc = 0
    step = 0
    hi = 0
    for i, want in enumerate(x):
        diff = want - acc
        s = A_STEPS[step]
        mag = abs(diff) * 4 // s            # nearest of (2m+1)/8 steps
        if mag > 7:
            mag = 7
        n = mag + 8 if diff < 0 else mag
        new = acc + A_DELTA[step][n]
        if new > A_MAX or new < A_MIN:      # would wrap: take the best code that fits
            best = None
            for c in range(16):
                v = acc + A_DELTA[step][c]
                if A_MIN <= v <= A_MAX:
                    e = abs(want - v)
                    if best is None or e < best:
                        best, n, new = e, c, v
        acc = new
        step += A_ADJ[n & 7]
        if step < 0:
            step = 0
        elif step > 48:
            step = 48
        if i & 1:
            out[i >> 1] = hi | n
        else:
            hi = n << 4
    return bytes(out)


# ---------------------------------------------------------------- ADPCM-B
B_SCALE = (57, 57, 57, 57, 77, 102, 128, 153)
B_STEP_MIN = 127
B_STEP_MAX = 24576


def delta_n(rate):
    """Delta-N register value for a playback rate in Hz, and the rate it gives."""
    n = int(round(rate * 65536.0 / RATE_B_MAX))
    n = max(1, min(65535, n))
    return n, RATE_B_MAX * n / 65536.0


def decode_b(data):
    """ADPCM-B bytes to 16 bit samples, as FBNeo computes them."""
    out = np.empty(len(data) * 2, dtype=np.int32)
    acc = 0
    step = B_STEP_MIN
    i = 0
    for byte in data:
        for n in (byte >> 4, byte & 15):
            mag = (2 * (n & 7) + 1) * step // 8
            if n & 8:
                acc -= mag
                if acc < -32768:
                    acc = -32768
            else:
                acc += mag
                if acc > 32767:
                    acc = 32767
            step = step * B_SCALE[n & 7] // 64
            if step < B_STEP_MIN:
                step = B_STEP_MIN
            elif step > B_STEP_MAX:
                step = B_STEP_MAX
            out[i] = acc
            i += 1
    return out


def encode_b(pcm16):
    """16 bit samples to ADPCM-B bytes. An odd count gets one more sample of
    silence. Returns (bytes, number of samples where the decoder would have
    had to clamp); the caller lowers the level if that is not zero."""
    x = np.asarray(pcm16).astype(np.int64).tolist()
    if len(x) & 1:
        x.append(0)
    out = bytearray(len(x) // 2)
    acc = 0
    step = B_STEP_MIN
    hi = 0
    clamped = 0
    scale = B_SCALE
    for i, want in enumerate(x):
        diff = want - acc
        if diff < 0:
            mag = -diff * 4 // step
            if mag > 7:
                mag = 7
            acc -= (2 * mag + 1) * step // 8
            if acc < -32768:
                acc = -32768
                clamped += 1
            n = mag | 8
        else:
            mag = diff * 4 // step
            if mag > 7:
                mag = 7
            acc += (2 * mag + 1) * step // 8
            if acc > 32767:
                acc = 32767
                clamped += 1
            n = mag
        step = step * scale[mag] // 64
        if step < B_STEP_MIN:
            step = B_STEP_MIN
        elif step > B_STEP_MAX:
            step = B_STEP_MAX
        if i & 1:
            out[i >> 1] = hi | n
        else:
            hi = n << 4
    return bytes(out), clamped


# ------------------------------------------------------------ block helpers
def pad_blocks(pcm):
    """Pad with silence so the encoded sample fills whole 256 byte blocks."""
    pcm = np.asarray(pcm)
    per = BLOCK * 2
    n = max(1, -(-len(pcm) // per)) * per
    return np.concatenate([pcm, np.zeros(n - len(pcm), dtype=pcm.dtype)])


def to_pcm12(x):
    """Float -1..1 to the 12 bit range ADPCM-A works in."""
    return np.round(np.clip(x, -1, 1) * 2039).astype(np.int32)


def to_pcm16(x):
    return np.round(np.clip(x, -1, 1) * 32767).astype(np.int32)


def encode_a_sample(x):
    """Float mono at 18518.5 Hz to whole blocks of ADPCM-A."""
    return encode_a(pad_blocks(to_pcm12(x)))


def encode_b_sample(x):
    """Float mono at the playback rate to whole blocks of ADPCM-B."""
    return encode_b(pad_blocks(to_pcm16(x)))


# ------------------------------------------------------------------ signal
def read_wav(path):
    """Returns (rate, float mono -1..1) from a 16 bit PCM WAV."""
    with wave.open(path) as w:
        if w.getsampwidth() != 2:
            raise SystemExit('%s: only 16 bit PCM is read' % path)
        a = np.frombuffer(w.readframes(w.getnframes()), dtype='<i2')
        a = a.reshape(-1, w.getnchannels()).astype(np.float64).mean(axis=1) / 32768.0
        return w.getframerate(), a


def write_wav(path, rate, pcm16):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(int(round(rate)))
        w.writeframes(np.clip(np.asarray(pcm16), -32768, 32767).astype('<i2').tobytes())


def resample(x, src, dst, zeros=16, phases=512):
    """Band-limited rate change with a Hann windowed sinc, any ratio."""
    if abs(src - dst) < 1e-9:
        return np.asarray(x, dtype=np.float64).copy()
    ratio = dst / float(src)
    fc = 0.5 * min(1.0, ratio) * 0.94           # cut-off in cycles per input sample
    half = int(np.ceil(zeros / (2 * fc)))       # kernel half width in input samples
    k = np.arange(-half + 1, half + 1)
    d = k[None, :] - (np.arange(phases + 1) / float(phases))[:, None]
    table = 2 * fc * np.sinc(2 * fc * d) * (0.5 + 0.5 * np.cos(np.pi * np.clip(d / half, -1, 1)))
    table /= table.sum(axis=1, keepdims=True)
    n_out = int(len(x) * ratio)
    t = np.arange(n_out) / ratio
    i0 = np.floor(t).astype(np.int64)
    ph = np.round((t - i0) * phases).astype(np.int64)
    xp = np.concatenate([np.zeros(half), np.asarray(x, dtype=np.float64), np.zeros(half + 1)])
    out = np.zeros(n_out)
    for j, kk in enumerate(k):
        out += xp[i0 + kk + half] * table[ph, j]
    return out


def snr_db(want, got):
    want = np.asarray(want, dtype=np.float64)
    err = want - np.asarray(got, dtype=np.float64)
    return 10 * np.log10((want ** 2).sum() / max((err ** 2).sum(), 1e-12))


# ---------------------------------------------------------------- self test
def test_signal(rate, seconds=1.5, seed=7):
    """A sweep, a chord with a sharp attack and a noise burst: the kinds of
    material the game uses."""
    rng = np.random.default_rng(seed)
    n = int(rate * seconds)
    t = np.arange(n) / rate
    f = 150 * (min(5000, rate * 0.3) / 150) ** (t / seconds)
    sweep = np.sin(2 * np.pi * np.cumsum(f) / rate) * 0.45
    chord = sum(np.sin(2 * np.pi * fr * t) for fr in (220, 277.2, 329.6)) / 3
    chord *= np.exp(-((t - 0.5) % 0.5) * 6) * 0.35
    noise = rng.standard_normal(n) * np.exp(-np.abs(t - 1.0) * 30) * 0.2
    return (sweep + chord + noise) * 0.8


def selftest(ref):
    ok = True

    def check(name, good, text):
        nonlocal ok
        ok &= bool(good)
        print('%-4s %s: %s' % ('ok' if good else 'FAIL', name, text))

    # ADPCM-A round trip
    xa = pad_blocks(to_pcm12(test_signal(RATE_A)))
    ea = encode_a(xa)
    da = decode_a(ea)
    check('ADPCM-A round trip', snr_db(xa, da) > 18 and len(ea) % BLOCK == 0,
          '%d samples, %d bytes, SNR %.1f dB, decoded range %d..%d'
          % (len(xa), len(ea), snr_db(xa, da), da.min(), da.max()))
    loud = to_pcm12(np.sign(np.sin(np.arange(4000) * 0.05)) * 1.0)    # full scale square
    dl = decode_a(encode_a(loud))
    check('ADPCM-A stays inside 12 bits', dl.min() >= A_MIN and dl.max() <= A_MAX,
          'full scale square decodes to %d..%d' % (dl.min(), dl.max()))

    # ADPCM-B round trip
    xb = pad_blocks(to_pcm16(test_signal(44100)))
    eb, clamped = encode_b(xb)
    db = decode_b(eb)
    check('ADPCM-B round trip', snr_db(xb, db) > 24 and clamped == 0,
          '%d samples, %d bytes, SNR %.1f dB, clamped %d' % (len(xb), len(eb), snr_db(xb, db), clamped))
    n, real = delta_n(44100)
    check('Delta-N', n == 52022 and abs(real - 44100) < 1, '44100 Hz -> %d -> %.2f Hz' % (n, real))

    # resampler: a 1 kHz tone keeps its level and pitch through 44100 -> 18518.5
    tone = np.sin(2 * np.pi * 1000 * np.arange(44100) / 44100.0)
    r = resample(tone, 44100, RATE_A)
    sp = np.abs(np.fft.rfft(r[2000:-2000] * np.hanning(len(r) - 4000)))
    peak = np.fft.rfftfreq(len(r) - 4000, 1 / RATE_A)[sp.argmax()]
    check('resampler', abs(peak - 1000) < 2 and abs(np.abs(r[2000:-2000]).max() - 1) < 0.01,
          '1000 Hz in, %.1f Hz out, peak %.3f' % (peak, np.abs(r[2000:-2000]).max()))

    if not ref:
        print('     no reference encoder given (--ref), comparison skipped')
        return ok
    # the reference tool, run as a separate program on the same input
    with tempfile.TemporaryDirectory() as tmp:
        def run(*args):
            subprocess.run([sys.executable, ref] + list(args), check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

        def wav16(path):
            with wave.open(path) as w:
                return np.frombuffer(w.readframes(w.getnframes()), dtype='<i2').astype(np.int32)

        # --- A: the tool takes an 18500 Hz 16 bit WAV
        wa = os.path.join(tmp, 'a.wav')
        write_wav(wa, 18500, xa * 16)
        run('-a', '-e', wa, '-o', os.path.join(tmp, 'a.bin'))
        ra = open(os.path.join(tmp, 'a.bin'), 'rb').read()
        same = sum(1 for p, q in zip(ea, ra) if p == q)
        m = min(len(ea), len(ra))
        ours, theirs = snr_db(xa[:m * 2], decode_a(ea)[:m * 2]), snr_db(xa[:m * 2], decode_a(ra)[:m * 2])
        check('ADPCM-A encoder against the reference', ours >= theirs - 0.5,
              '%d and %d bytes, %d equal; decoded by the FBNeo model: ours %.1f dB, reference %.1f dB'
              % (len(ea), len(ra), same, ours, theirs))
        run('-a', '-d', os.path.join(tmp, 'a.bin'), '-o', os.path.join(tmp, 'a_dec.wav'))
        rd = wav16(os.path.join(tmp, 'a_dec.wav'))
        mine = decode_a(ra)
        m = min(len(rd), len(mine))
        best = min((int(np.abs(rd[:m] - mine[:m] * k).max()), k) for k in (1, 4, 8, 16))
        check('ADPCM-A decoder against the reference', best[0] == 0,
              'reference bytes decoded by both: largest difference %d (reference output = ours * %d)' % best)
        # --- B
        wb = os.path.join(tmp, 'b.wav')
        write_wav(wb, 44100, xb)
        run('-b', '-e', wb, '-o', os.path.join(tmp, 'b.bin'))
        rb = open(os.path.join(tmp, 'b.bin'), 'rb').read()
        same = sum(1 for p, q in zip(eb, rb) if p == q)
        m = min(len(eb), len(rb))
        ours, theirs = snr_db(xb[:m * 2], decode_b(eb)[:m * 2]), snr_db(xb[:m * 2], decode_b(rb)[:m * 2])
        check('ADPCM-B encoder against the reference', ours >= theirs - 0.5,
              '%d and %d bytes, %d equal; decoded by the FBNeo model: ours %.1f dB, reference %.1f dB'
              % (len(eb), len(rb), same, ours, theirs))
        run('-b', '-d', os.path.join(tmp, 'b.bin'), '-o', os.path.join(tmp, 'b_dec.wav'), '-r', '44100')
        rd = wav16(os.path.join(tmp, 'b_dec.wav'))
        mine = decode_b(rb)
        m = min(len(rd), len(mine))
        diff = int(np.abs(rd[:m] - mine[:m]).max())
        check('ADPCM-B decoder against the reference', diff == 0,
              'reference bytes decoded by both: largest difference %d over %d samples' % (diff, m))
    return ok


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('action', choices=['selftest', 'encode-a', 'decode-a', 'encode-b', 'decode-b'])
    ap.add_argument('src', nargs='?')
    ap.add_argument('dst', nargs='?')
    ap.add_argument('--rate', type=float, default=44100.0, help='ADPCM-B rate in Hz')
    ap.add_argument('--ref', default='', help='selftest: path of ngdevkit adpcmtool.py to compare with')
    a = ap.parse_args()
    if a.action == 'selftest':
        sys.exit(0 if selftest(a.ref) else 1)
    if not a.src or not a.dst:
        ap.error('input and output file needed')
    if a.action == 'encode-a':
        rate, x = read_wav(a.src)
        data = encode_a_sample(resample(x, rate, RATE_A))
        open(a.dst, 'wb').write(data)
    elif a.action == 'encode-b':
        rate, x = read_wav(a.src)
        n, real = delta_n(a.rate)
        data, clamped = encode_b_sample(resample(x, rate, real))
        open(a.dst, 'wb').write(data)
        print('Delta-N %d (0x%04X), %.2f Hz, clamped samples %d' % (n, n, real, clamped))
    elif a.action == 'decode-a':
        write_wav(a.dst, RATE_A, decode_a(open(a.src, 'rb').read()) * 16)
    else:
        write_wav(a.dst, a.rate, decode_b(open(a.src, 'rb').read()))


if __name__ == '__main__':
    main()
