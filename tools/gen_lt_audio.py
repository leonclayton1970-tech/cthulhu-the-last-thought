#!/usr/bin/env python3
"""Cthulhu: The Last Thought, sample ROM.

  gen_lt_audio.py OUTDIR [--theme WAV] [--rate HZ] [--budget BYTES] [--preview]

Writes OUTDIR/v.bin (the V ROM, at most 8 MB) and OUTDIR/audio.inc (Z80
include for src/lastthought/sound.s: where every sample starts and ends, in
the 256 byte blocks the YM2610 address registers take).

Layout. The host set b2b2 has two V ROMs of type "sound data" and none of
type ADPCM-B, so FBNeo loads them as one 8 MB region and gives ADPCM-B the
same region (neo_run.cpp, LoadRoms: "YM2610ADPCMBROM = YM2610ADPCMAROM").
Both kinds of sample therefore share one address space: the twelve effects
(ADPCM-A) sit first, inside the first megabyte because an ADPCM-A sample must
not cross a megabyte boundary (the chip compares 20 address bits, fm.c
ADPCMA_calc_chan), and the theme (ADPCM-B) follows.

The theme is Leon's own recording, mixed to mono and encoded at the highest
of a few rates that keeps it inside the budget (3,000,000 bytes unless told
otherwise). The effects are synthesised here with numpy, nothing sampled,
but for the Great Dreamer's roar, which is Leon's recording.

Chapter music (7 Dec 2026). music/lastthought/chapters holds Leon's five
chapter loops and a harder take of each for low sanity, every one 51.2 s
(32 bars at 150 BPM). The chip has one ADPCM-B voice and its decoder starts
from nothing at every start or repeat (ymdeltat.c: "repeat start" clears the
accumulator and the step), so a take cannot be entered half way through as
it stands. Each take is therefore cut into its 32 bars and every bar is
encoded on its own, from the decoder's reset state, in a whole number of
256 byte blocks (69, which sets the rate at 22080 Hz). The sound driver
plays bar after bar with the chip's repeat: while one bar plays it writes
that bar's end address and the start address of the bar that follows, in
either take, and the chip makes the jump itself on the exact sample. So
that no bar starts or ends away from zero (the jump would click), a short
raised-cosine offset is taken off the first and last 256 samples of each.

--preview also writes what the chip will play as WAV files in
OUTDIR/preview.
"""
import argparse
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ngadpcm  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
THEME = os.path.join(HERE, '..', 'music', 'lastthought', 'Cthulhu_The_Last_Thought_Theme.wav')
SR = ngadpcm.RATE_A
V_SIZE = 0x800000
CHAPTERS = os.path.join(HERE, '..', 'music', 'lastthought', 'chapters')
CHAPTER_FILES = ('01_innsmouth', '02_miskatonic', '03_antarctica', '04_dreamlands', '05_rlyeh')
ROAR = os.path.join(CHAPTERS, '11_great_dreamer_roar.wav')
BARS = 32                               # in a take
SEG_BLOCKS = 69                         # 256 byte blocks in a bar: 35328 samples in 1.6 s
SEG_SAMPLES = SEG_BLOCKS * 512
SEG_EDGE = 256                          # samples over which a bar is eased to zero at each end
TICK = 58 * 288e-6                      # the driver's timer B period in seconds (sound.s, TIMER_B)
THEME_RATES = (44100, 32000, 27778, 24000, 22050, 18519, 16000)
THEME_PEAK = 10 ** (-1.0 / 20)          # never above -1 dBFS
THEME_RMS = 10 ** (-14.0 / 20)          # and no louder than -14 dBFS RMS

# ------------------------------------------------------------ synth helpers
rng = np.random.default_rng(1928)       # fixed seed: the ROM is the same every build


def tt(seconds):
    return np.arange(int(seconds * SR)) / SR


def noise(seconds):
    return rng.standard_normal(int(seconds * SR))


def shape(x, gain):
    """Filter by multiplying the spectrum with gain(frequency in Hz)."""
    sp = np.fft.rfft(x)
    return np.fft.irfft(sp * gain(np.fft.rfftfreq(len(x), 1 / SR)), len(x))


def lowpass(x, fc, order=2):
    return shape(x, lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return shape(x, lambda f: 1 - 1 / np.sqrt(1 + (f / fc) ** (2 * order)))


def bandpass(x, f0, width):
    return shape(x, lambda f: np.exp(-0.5 * ((f - f0) / width) ** 2))


def glide(f0, f1, seconds, curve=1.0):
    """Phase of a tone going from f0 to f1 (exponential in pitch)."""
    t = tt(seconds)
    f = f0 * (f1 / float(f0)) ** ((t / seconds) ** curve)
    return 2 * np.pi * np.cumsum(f) / SR


def decay(seconds, tau):
    return np.exp(-tt(seconds) / tau)


def edges(x, attack=0.002, release=0.012):
    """Short ramps so a sample never starts or stops on a step."""
    x = x.copy()
    a, r = max(1, int(attack * SR)), max(1, int(release * SR))
    x[:a] *= np.linspace(0, 1, a)
    x[-r:] *= np.linspace(1, 0, r)
    return x


def place(total, *parts):
    """Mix (start time, signal) pairs into one buffer of the given length."""
    out = np.zeros(int(total * SR))
    for at, sig in parts:
        i = int(at * SR)
        n = min(len(sig), len(out) - i)
        out[i:i + n] += sig[:n]
    return out


def level(x, peak, drive=0.0):
    """Optional soft saturation, a roll-off above 6.5 kHz (4 bit ADPCM at
    18.5 kHz turns anything near half the rate into hiss), then a peak."""
    if drive:
        x = np.tanh(x / np.abs(x).max() * drive)
    x = lowpass(x, 6500, 4)
    return edges(x / np.abs(x).max() * peak)


def harmonics(phase, amps):
    return sum(a * np.sin(phase * (k + 1)) for k, a in enumerate(amps))


# ------------------------------------------------------------- the effects
def fx_revolver():
    d = 0.36
    crack = highpass(noise(d), 1800) * decay(d, 0.010)
    body = bandpass(noise(d), 1000, 700) * decay(d, 0.045) * 1.6
    thump = np.sin(glide(190, 55, d)) * decay(d, 0.045) * 1.4
    tail = lowpass(noise(d), 2200) * decay(d, 0.11) * 0.22
    return level(crack + body + thump + tail, 0.85, 2.2)


def fx_shotgun():
    d = 0.75
    boom = lowpass(noise(d), 1100) * decay(d, 0.10) * 1.5
    crack = noise(d) * decay(d, 0.018) * 0.9
    thump = np.sin(glide(115, 36, d)) * decay(d, 0.13) * 1.6
    tail = lowpass(noise(d), 520) * decay(d, 0.30) * 0.45
    one = boom + crack + thump + tail
    return level(place(d, (0, one), (0.028, one * 0.55)), 0.95, 2.6)


def fx_hit():
    d = 0.19
    squelch = np.sin(glide(540, 105, d, 0.6)) * decay(d, 0.040)
    slap = bandpass(noise(d), 1900, 600) * decay(d, 0.014) * 0.9
    return level(squelch + slap, 0.62, 1.4)


def fx_relic():
    d = 0.62
    parts = []
    for i, f in enumerate((659.3, 987.8, 1318.5, 1661.2)):      # E5 B5 E6 G#6
        t = tt(d - i * 0.065)
        bell = np.sin(2 * np.pi * f * t + 1.3 * np.exp(-t / 0.06) * np.sin(2 * np.pi * f * 2.005 * t))
        parts.append((i * 0.065, bell * np.exp(-t / 0.17) * (0.8 + 0.1 * i)))
    return level(place(d, *parts), 0.60)


def fx_dash():
    d = 0.30
    t = tt(d)
    out = np.zeros(len(t))
    for k in range(7):                                          # the band rises, then falls back
        fc = 500 * 2 ** (k * 0.5)
        centre = 0.03 + 0.022 * k
        out += bandpass(noise(d), fc, fc * 0.22) * np.exp(-0.5 * ((t - centre) / 0.035) ** 2)
    out += bandpass(noise(d), 900, 300) * np.exp(-0.5 * ((t - 0.21) / 0.04) ** 2) * 0.7
    return level(out, 0.55)


def fx_sanity():
    d = 0.78
    beat = np.sin(glide(95, 52, 0.22)) * decay(0.22, 0.07)
    t = tt(d)
    drone = (np.sin(2 * np.pi * 311.1 * t) + np.sin(2 * np.pi * 329.6 * t)) * 0.5   # a semitone apart
    drone *= np.minimum(1, t / 0.25) * np.minimum(1, (d - t) / 0.2) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t))
    return level(place(d, (0, beat * 1.3), (0.27, beat), (0, drone * 0.45)), 0.72, 1.2)


def fx_ward():
    d = 0.85
    t = tt(d)
    out = np.zeros(len(t))
    for i, f in enumerate((523.3, 784.0, 1046.5, 1568.0)):      # C5 G5 C6 G6
        rise = np.clip((t - 0.07 * i) / 0.12, 0, 1)
        out += (np.sin(2 * np.pi * f * t) + np.sin(2 * np.pi * (f + 3.0) * t)) * rise / (1 + 0.4 * i)
    sparkle = highpass(noise(d), 5000) * np.clip(t / 0.4, 0, 1) * 0.5
    env = np.minimum(1, t / 0.05) * np.exp(-np.maximum(0, t - 0.45) / 0.14)
    return level((out + sparkle) * env, 0.60)


def fx_gate():
    d = 1.05
    t = tt(d)
    grind = lowpass(noise(d), 380) * (0.55 + 0.45 * np.sin(2 * np.pi * 17 * t)) * np.clip(1.2 - t / 0.55, 0, 1)
    clang = sum(np.sin(2 * np.pi * 141 * r * t + i) * np.exp(-t / (0.5 / (1 + i)))
                for i, r in enumerate((1.0, 2.76, 5.40, 8.93, 13.34))) * 0.35
    td = d - 0.58
    slam = (np.sin(glide(105, 34, td)) * decay(td, 0.11) * 2.2 +
            lowpass(noise(td), 900) * decay(td, 0.05) * 1.2)
    return level(place(d, (0, grind * 1.2 + clang), (0.58, slam)), 0.88, 1.8)


def fx_pulse():
    d = 0.62
    t = tt(d)
    ph = glide(1500, 170, d, 0.7)
    tone = np.sin(ph) * (0.5 + 0.5 * np.sin(2 * np.pi * 47 * t)) + 0.35 * np.sin(ph * 0.5)
    env = np.minimum(1, t / 0.004) * np.exp(-t / 0.22)
    return level(tone * env, 0.66)


def fx_roar():
    d = 1.25
    t = tt(d)
    wobble = np.cumsum(lowpass(noise(d), 12)) / SR * 220
    f = 96 * (52 / 96.0) ** (t / d) + 9 * np.sin(2 * np.pi * 5.5 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR + wobble
    saw = harmonics(ph, [1.0 / (k + 1) for k in range(40)])
    saw *= 1 + 0.65 * np.sin(2 * np.pi * 27 * t + 3 * np.sin(2 * np.pi * 3 * t))      # roughness
    throat = shape(saw, lambda fr: 0.25 + np.exp(-0.5 * ((fr - 430) / 170) ** 2) * 2.0 +
                   np.exp(-0.5 * ((fr - 1150) / 260) ** 2) * 1.2 + np.exp(-0.5 * ((fr - 2500) / 400) ** 2) * 0.6)
    breath = bandpass(noise(d), 1700, 1100) * 0.5
    env = np.minimum(1, t / 0.09) * np.minimum(1, (d - t) / 0.45)
    return level((throat + breath) * env, 0.90, 2.4)


def fx_death():
    d = 1.35
    t = tt(d)
    ph = glide(392, 46, d, 0.8)
    vib = 0.9 * t * np.sin(2 * np.pi * 6.5 * t)
    voice = sum(harmonics(ph * det + vib, [1.0, 0.5, 0.33, 0.2, 0.12]) for det in (1.0, 1.189, 1.498)) / 3
    wash = lowpass(noise(d), 1400) * np.exp(-0.5 * ((t - 0.55) / 0.3) ** 2) * 0.35
    td = d - 1.0
    thud = np.sin(glide(80, 30, td)) * decay(td, 0.09) * 1.3
    env = np.minimum(1, t / 0.01) * np.minimum(1, (d - t) / 0.25)
    return level(place(d, (0, (voice + wash) * env), (1.0, thud)), 0.86, 1.5)


def fx_victory():
    d = 1.55

    def brass(f, seconds, tau):
        t = tt(seconds)
        ph = 2 * np.pi * f * t + 0.015 * f / 100 * np.sin(2 * np.pi * 5.5 * t)
        bright = np.minimum(1, t / 0.03)
        tone = harmonics(ph, [1 / (k + 1) ** 1.3 for k in range(6)]) * bright + np.sin(ph) * (1 - bright)
        return tone * np.minimum(1, t / 0.012) * np.exp(-t / tau)

    parts = [(0.00, brass(392.0, 0.14, 0.30)), (0.12, brass(523.3, 0.14, 0.30)),
             (0.24, brass(659.3, 0.14, 0.30)), (0.36, brass(784.0, 0.22, 0.35))]
    for f, g in ((523.3, 1.0), (659.3, 0.8), (784.0, 0.8), (1046.5, 0.9)):       # C major, held
        parts.append((0.56, brass(f, d - 0.56, 0.42) * g * 0.55))
    return level(place(d, *parts), 0.80)


def fx_dreamer():
    """Leon's roar for 20:00, at the ADPCM-A rate."""
    src, x = ngadpcm.read_wav(ROAR)
    x = ngadpcm.resample(x, src, SR)
    n = int(0.02 * SR)
    x[-n:] *= np.linspace(1, 0, n)
    return x * (0.93 / np.abs(x).max())


EFFECTS = (
    ('revolver', fx_revolver), ('shotgun', fx_shotgun), ('hit', fx_hit), ('relic', fx_relic),
    ('dash', fx_dash), ('sanity', fx_sanity), ('ward', fx_ward), ('gate', fx_gate),
    ('pulse', fx_pulse), ('roar', fx_roar), ('death', fx_death), ('victory', fx_victory),
    ('dreamer', fx_dreamer),
)


# ---------------------------------------------------------------- the theme
def theme(path, rate, budget):
    """Returns (ADPCM-B bytes, decoded samples, Delta-N, real rate, a line for the report)."""
    src, x = ngadpcm.read_wav(path)
    choices = [rate] if rate else [r for r in THEME_RATES if r <= src]
    for want in choices:
        dn, real = ngadpcm.delta_n(want)
        blocks = -(-int(len(x) * real / src) // 512)
        if blocks * 256 <= budget or want == choices[-1]:
            break
    if abs(real - src) / src > 1e-4:
        x = ngadpcm.resample(x, src, real)
    peak, rms = np.abs(x).max(), np.sqrt((x ** 2).mean())
    gain = min(THEME_PEAK / peak, THEME_RMS / rms)
    while True:
        y = ngadpcm.pad_blocks(ngadpcm.to_pcm16(x * gain))
        data, clamped = ngadpcm.encode_b(y)
        dec = ngadpcm.decode_b(data)
        if clamped == 0 and np.abs(dec).max() < 32767:
            break
        gain *= 10 ** (-0.5 / 20)           # the decoder would clip: half a dB down, again
    note = ('theme: %.2f s, source %d Hz, encoded at %.2f Hz (Delta-N %d), gain %+.2f dB, '
            'decoded peak %.1f dBFS, RMS %.1f dBFS, SNR %.1f dB, %d bytes'
            % (len(x) / real, src, real, dn, 20 * np.log10(gain),
               20 * np.log10(np.abs(dec).max() / 32768.0),
               20 * np.log10(np.sqrt((dec.astype(np.float64) ** 2).mean()) / 32768.0),
               ngadpcm.snr_db(y, dec), len(data)))
    return data, dec, dn, real, note


def loop_resample(x, src, n_out):
    """A loop of len(x) samples at src to exactly n_out samples, wrapped at the ends."""
    pad = 4096
    y = ngadpcm.resample(np.concatenate([x[-pad:], x, x[:pad]]), src, src * n_out / float(len(x)))
    off = int(round(pad * n_out / float(len(x))))
    return y[off:off + n_out]


def chapter_take(job):
    """One take: (float samples at the playing rate, gain) to (bytes, decoded, SNR)."""
    x, gain = job
    w = 0.5 + 0.5 * np.cos(np.pi * np.arange(SEG_EDGE) / SEG_EDGE)
    while True:
        want, data, dec, ok = [], bytearray(), [], True
        for k in range(BARS):
            seg = x[k * SEG_SAMPLES:(k + 1) * SEG_SAMPLES] * gain
            seg[:SEG_EDGE] -= seg[0] * w
            seg[-SEG_EDGE:] -= seg[-1] * w[::-1]
            y = ngadpcm.to_pcm16(seg)
            d, clamped = ngadpcm.encode_b(y)
            q = ngadpcm.decode_b(d)
            if clamped or np.abs(q).max() >= 32767:
                ok = False
                break
            want.append(y)
            data += d
            dec.append(q)
        if ok:
            break
        gain *= 10 ** (-0.5 / 20)
    want, dec = np.concatenate(want), np.concatenate(dec)
    return bytes(data), dec, ngadpcm.snr_db(want, dec), gain


def chapters(real):
    """Every take of every chapter. Returns [(name, normal, low)], each (bytes, decoded, SNR, gain)."""
    import multiprocessing
    jobs, names = [], []
    for name in CHAPTER_FILES:
        pair = []
        for take in ('normal', 'low_sanity'):
            src, x = ngadpcm.read_wav(os.path.join(CHAPTERS, '%s_%s.wav' % (name, take)))
            pair.append(loop_resample(x, src, BARS * SEG_SAMPLES))
        # one gain for both takes, so the harder one stays as much louder as it was mixed
        gain = min(THEME_RMS / np.sqrt((pair[0] ** 2).mean()), THEME_PEAK / max(np.abs(pair[0]).max(), np.abs(pair[1]).max()))
        jobs += [(pair[0], gain), (pair[1], gain)]
        names.append(name)
    with multiprocessing.Pool(min(10, os.cpu_count() or 2)) as pool:
        res = pool.map(chapter_take, jobs)
    return [(n, res[2 * i], res[2 * i + 1]) for i, n in enumerate(names)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('outdir')
    ap.add_argument('--theme', default=THEME)
    ap.add_argument('--rate', type=float, default=0, help='theme rate in Hz, default: best that fits the budget')
    ap.add_argument('--budget', type=int, default=3000000, help='most bytes the theme may take')
    ap.add_argument('--preview', action='store_true', help='also write the decoded samples as WAV')
    a = ap.parse_args()
    os.makedirs(a.outdir, exist_ok=True)
    if a.preview:
        os.makedirs(os.path.join(a.outdir, 'preview'), exist_ok=True)

    rom = bytearray()
    inc = ['; made by tools/gen_lt_audio.py, do not edit',
           '; sample addresses in 256 byte blocks: START is the first block, END the last one.',
           '; ADPCM-A and ADPCM-B share one 8 MB region in this set (see gen_lt_audio.py).',
           '    .equ SFX_COUNT, %d' % len(EFFECTS)]
    print('%-3s %-9s %7s %7s %7s %6s %6s' % ('no', 'effect', 'seconds', 'bytes', 'blocks', 'peak', 'SNR'))
    for i, (name, make) in enumerate(EFFECTS, 1):
        pcm = ngadpcm.pad_blocks(ngadpcm.to_pcm12(make()))
        data = ngadpcm.encode_a(pcm)
        dec = ngadpcm.decode_a(data)
        assert ngadpcm.A_MIN <= dec.min() and dec.max() <= ngadpcm.A_MAX
        start = len(rom) // 256
        rom += data
        end = len(rom) // 256 - 1
        assert (start >> 12) == (end >> 12), 'ADPCM-A sample crosses a megabyte'
        inc.append('    .equ SFX%02d_START, 0x%04X      ; %s, %.2f s' % (i, start, name, len(pcm) / SR))
        inc.append('    .equ SFX%02d_END, 0x%04X' % (i, end))
        print('%-3d %-9s %7.2f %7d %7d %6.2f %6.1f' % (i, name, len(pcm) / SR, len(data), len(data) // 256,
                                                     np.abs(dec).max() / 2047.0, ngadpcm.snr_db(pcm, dec)))
        if a.preview:
            ngadpcm.write_wav(os.path.join(a.outdir, 'preview', 'sfx%02d_%s.wav' % (i, name)), SR, dec * 16)
    sfx_bytes = len(rom)

    data, dec, dn, real, note = theme(a.theme, a.rate, a.budget)
    start = len(rom) // 256
    rom += data
    end = len(rom) // 256 - 1
    cdn, creal = ngadpcm.delta_n(SEG_SAMPLES / 1.6)
    seg_ticks = SEG_SAMPLES / creal / TICK
    inc += ['    .equ SEG_BLOCKS, %d           ; a bar of chapter music, %.4f s at %.2f Hz' % (SEG_BLOCKS, SEG_SAMPLES / creal, creal),
            '    .equ SEG_COUNT, %d' % BARS,
            '    .equ TAKE_BLOCKS, %d        ; the low sanity take follows the normal one' % (BARS * SEG_BLOCKS),
            '    .equ SEG_TICKS, %d          ; a bar in timer ticks, times 256 (%.3f ticks)' % (round(seg_ticks * 256), seg_ticks),
            '    .equ CHAP_DELTAN, 0x%04X' % cdn]
    chap_bytes = 0
    for i, (name, normal, low) in enumerate(chapters(creal), 1):
        base = len(rom) // 256
        for which, (cdata, cdec, snr, gain) in (('normal', normal), ('low', low)):
            assert len(cdata) == BARS * SEG_BLOCKS * 256
            rom += cdata
            chap_bytes += len(cdata)
            print('%-14s %-6s gain %+.2f dB, decoded peak %.1f dBFS, RMS %.1f dBFS, SNR %.1f dB'
                  % (name, which, 20 * np.log10(gain), 20 * np.log10(np.abs(cdec).max() / 32768.0),
                     20 * np.log10(np.sqrt((cdec.astype(np.float64) ** 2).mean()) / 32768.0), snr))
            if a.preview:
                ngadpcm.write_wav(os.path.join(a.outdir, 'preview', '%s_%s.wav' % (name, which)), creal, cdec)
        inc.append('    .equ CH%d_START, 0x%04X        ; %s' % (i, base, name))
        # The driver writes a bar's end address as two bytes while that bar plays, from three
        # quarters through it. For the moment between the two writes the chip holds the new low
        # byte with the old high byte: that must not be a block still to come in this bar.
        for t in (0, 1):
            for t0 in (0, 1):
                for k in range(BARS):
                    new = base + t * BARS * SEG_BLOCKS + k * SEG_BLOCKS + SEG_BLOCKS - 1
                    old = base + t0 * BARS * SEG_BLOCKS + ((k - 1) % BARS) * SEG_BLOCKS + SEG_BLOCKS - 1
                    mixed = (old & 0xFF00) | (new & 0xFF)
                    assert not (new - SEG_BLOCKS // 2 <= mixed < new), 'a half-written end address falls in its own bar'
    if len(rom) > V_SIZE:
        raise SystemExit('samples take %d bytes, the V ROM holds %d' % (len(rom), V_SIZE))
    inc += ['    .equ THEME_START, 0x%04X      ; ADPCM-B, %.2f Hz, %.2f s' % (start, real, len(dec) / real),
            '    .equ THEME_END, 0x%04X' % end,
            '    .equ THEME_DELTAN, 0x%04X     ; 8 MHz / 144 * Delta-N / 65536' % dn]
    if a.preview:
        ngadpcm.write_wav(os.path.join(a.outdir, 'preview', 'theme.wav'), real, dec)
    open(os.path.join(a.outdir, 'v.bin'), 'wb').write(rom)
    open(os.path.join(a.outdir, 'audio.inc'), 'w').write('\n'.join(inc) + '\n')
    print(note)
    print('effects %d bytes, theme %d bytes, chapters %d bytes, V ROM %d of %d bytes used (%.1f%%)'
          % (sfx_bytes, len(data), chap_bytes, len(rom), V_SIZE, 100.0 * len(rom) / V_SIZE))


if __name__ == '__main__':
    main()
