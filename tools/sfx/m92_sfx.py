#!/usr/bin/env python3
"""m92_sfx.py <wav dir> <game.elist> <play log> <out.bin> [rate] [preload KB] [cap s] [loops]
R-Type Leo 32X MD+FX docs/08-09: the game's sound effects, as the 32X plays them, from MAME's recording of each one
alone (tools/sfx/rec.sh + eff1.lua: a MAME run an effect - the main CPU suspended at frame 400, the command at frame 403
- into <wav dir>/<cmd>.wav).
Each effect: cut to its sound (1 % of the loudest effect), mono, at <rate> Hz (11,025: MAME's 22,050 averaged by two),
8 bits, one gain for all (the loudest peak at 127: the game's own balance).
<play log>: tools/m0/play.lua's (C lines): how often the game sends each. The most frequent are flagged to be copied
into the 32X's SDRAM before the core starts (up to <preload KB>, 160). <cap s>: the longest an effect the play log never
saw may be (0: no cap); one it saw keeps its whole length (25 s at most).
SFX_FROM=<frame> (390): where each recording is sliced (rec22.sh cuts its recordings at 380 as it goes: 10). Rate 22050
(docs/11, R-Type Leo): MAME's samples as they are, no averaging.
<loops>: commands (hex, comma) whose sound never ends in MAME (docs/09: Gun Force II's ambient hums, stopped by 0x20):
kept to one period after the first 0.5 s, found by the sound's autocorrelation (0.25-2.5 s), and played round and round.
The file (big-endian): 'M9FX', u16 count, u16 rate, then 12 bytes an effect (u8 command, u8 flags - bit 0 preload, bit 1
loop -, u16 the loop's start in samples, u32 offset from the file's start, u32 length), then the samples (int8); no
effect crosses 0x280000 (the 32X sees banks 9-13 in windows 1-5, bank 14 in 7). Game data: the work folder only."""
import os, sys, struct, wave
import numpy as np
wavp, elp, playp, outp = sys.argv[1:5]
rate = int(sys.argv[5]) if len(sys.argv) > 5 else 11025
pre_kb = int(sys.argv[6]) if len(sys.argv) > 6 else 160
cap = float(sys.argv[7]) if len(sys.argv) > 7 else 0
loops = set(int(x, 16) for x in sys.argv[8].split(',')) if len(sys.argv) > 8 and sys.argv[8] else set()
FPS = 59.941
lst = [(int(c, 16), int(f)) for c, f in (x.split(':') for x in open(elp).read().strip().split(','))]
segs = []
for c, hold in lst:
    w = wave.open('%s/%02x.wav' % (wavp, c)); assert w.getsampwidth() == 2 and w.getnchannels() == 2
    SR = w.getframerate(); raw = np.frombuffer(w.readframes(w.getnframes()), dtype='<i2').astype(np.float64)
    mono = (raw[0::2] + raw[1::2]) / 2
    a = int(int(os.environ.get('SFX_FROM', '390')) * SR / FPS)   # (before the command: the suspended board is silent; MAME's wav runs a few frames ahead of the frame count; SFX_FROM=10 for rec22.sh's recordings, already cut at frame 380)
    segs.append((c, mono[a:]))
peak = max(np.abs(m).max() for c, m in segs if len(m))
thr = peak * 0.01
cnt = {}
for line in open(playp):
    p = line.split()
    if len(p) == 3 and p[1] == 'C': cnt[int(p[2], 16)] = cnt.get(int(p[2], 16), 0) + 1
step = SR // rate
fx = []
for c, s in segs:
    loud = np.nonzero(np.abs(s) > thr)[0]
    if not len(loud): continue
    s = s[max(0, loud[0] - 64):loud[-1] + 1]
    n = len(s) // step * step
    d = s[:n].reshape(-1, step).mean(axis=1)
    lstart = 0
    if c in loops:                                 # one period after 0.5 s, by the autocorrelation
        a = int(0.5 * rate); win = d[a:a + int(5 * rate)]; win = win - win.mean()
        lo, hi = int(0.25 * rate), int(2.5 * rate)
        best, bl = -2, lo
        N = len(win) - hi
        for L in range(lo, hi, 2):
            x, y = win[:N], win[L:L + N]
            r = float(np.dot(x, y) / (np.sqrt(np.dot(x, x) * np.dot(y, y)) + 1e-9))
            if r > best: best, bl = r, L
        d = d[:a + bl].copy(); lstart = a
        K = 256                                    # (the seam: the period's last 256 samples faded into those before its start)
        t = np.arange(K) / K
        d[a + bl - K:] = d[a + bl - K:] * (1 - t) + d[a - K:a] * t
        print('loop %02x: period %.3f s (correlation %.3f)' % (c, bl / rate, best))
    else:
        lim = 25.0 if cnt.get(c, 0) else (cap or 25.0)
        d = d[:int(lim * rate)]
    q = np.clip(np.round(d * 127 / peak), -127, 127).astype(np.int8).tobytes()
    fx.append([c, 2 if c in loops else 0, lstart, q])
order = sorted(fx, key=lambda e: -cnt.get(e[0], 0)); used = 0
for e in order:
    if cnt.get(e[0], 0) and used + len(e[3]) <= pre_kb * 1024: e[1] |= 1; used += len(e[3])
hdr = 8 + 12 * len(fx); off = hdr; tab = b''; data = b''
for c, fl, ls, q in fx:
    if off < 0x280000 < off + len(q):
        data += b'\0' * (0x280000 - off); off = 0x280000
    tab += struct.pack('>BBHII', c, fl, ls, off, len(q)); off += len(q); data += q
    while off & 3: data += b'\0'; off += 1
assert off <= 0x300000, 'past bank 14 (3 MB): %d bytes' % off
out = b'M9FX' + struct.pack('>HH', len(fx), rate) + tab + data
open(outp, 'wb').write(out)
print('%s: %d effects (%d loops), %d bytes (%.1f s at %d Hz), %d bytes preloaded (%d effects, %.0f %% of the play log\'s sends)' % (
    outp, len(fx), len(loops), len(out), len(data) / rate, rate, used, sum(1 for e in fx if e[1] & 1),
    100.0 * sum(cnt.get(e[0], 0) for e in fx if e[1] & 1) / max(1, sum(cnt.get(e[0], 0) for e in fx))))
