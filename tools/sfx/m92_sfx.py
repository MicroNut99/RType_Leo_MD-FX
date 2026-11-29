#!/usr/bin/env python3
"""m92_sfx.py <wav dir> <game.elist> <play log> <out.bin> [rate] [preload KB] [cap s]
R-Type Leo MD-FX docs/08: the game's sound effects, as the 32X plays them, from MAME's recording of each one alone
(tools/sfx/rec.sh + eff1.lua: a MAME run an effect - the main CPU suspended at frame 400, the command at frame 403 -
into <wav dir>/<cmd>.wav).
Each effect: from its command's place in the recording, cut to the sound (1 % of the loudest effect), mono, at <rate>
Hz (11,025: two samples of MAME's 22,050 averaged), 8 bits, one gain for all (the loudest peak at 127: the game's own
balance). <play log>: tools/m0/play.lua's (C lines): how often the game sends each - the most frequent are marked to be
copied into the 32X's SDRAM before the core starts (up to <preload KB>, 160), the rest read from the cart.
The file (big-endian): 'M9FX', u16 count, u16 rate, then 12 bytes an effect (u8 command, u8 flags - bit 0 preload -,
u16 0, u32 offset from the file's start, u32 length), then the samples (int8). Game data: the work folder only."""
import sys, struct, wave, array
wavp, elp, playp, outp = sys.argv[1:5]
rate = int(sys.argv[5]) if len(sys.argv) > 5 else 11025
pre_kb = int(sys.argv[6]) if len(sys.argv) > 6 else 160
cap = float(sys.argv[7]) if len(sys.argv) > 7 else 0      # (seconds an effect at most: 0 none - Gun Force II's long loops)
FPS = 59.941
lst = [(int(c, 16), int(f)) for c, f in (x.split(':') for x in open(elp).read().strip().split(','))]
segs = []
for c, hold in lst:
    w = wave.open('%s/%02x.wav' % (wavp, c)); assert w.getsampwidth() == 2 and w.getnchannels() == 2
    SR = w.getframerate(); raw = array.array('h', w.readframes(w.getnframes()))
    mono = [(raw[i] + raw[i + 1]) / 2 for i in range(0, len(raw), 2)]
    a = int(390 * SR / FPS)                        # (before the command: the suspended board is silent; MAME's wav runs a few frames ahead of the frame count)
    segs.append((c, mono[a:]))
peak = max(max(abs(v) for v in m) for c, m in segs if m)
thr = peak * 0.01
cnt = {}
for line in open(playp):
    p = line.split()
    if len(p) == 3 and p[1] == 'C': cnt[int(p[2], 16)] = cnt.get(int(p[2], 16), 0) + 1
step = SR // rate if SR % rate == 0 else 1
fx = []
for c, s in segs:
    loud = [i for i, v in enumerate(s) if abs(v) > thr]
    if not loud: continue
    s = s[max(0, loud[0] - 64):loud[-1] + 1]
    if cap: s = s[:int(cap * SR)]
    d = [sum(s[i:i + step]) / step for i in range(0, len(s) - step + 1, step)]
    q = bytes((max(-127, min(127, int(round(v * 127 / peak)))) & 0xff) for v in d)
    fx.append([c, 0, q])
order = sorted(fx, key=lambda e: -cnt.get(e[0], 0)); used = 0
for e in order:
    if cnt.get(e[0], 0) and used + len(e[2]) <= pre_kb * 1024: e[1] = 1; used += len(e[2])
hdr = 8 + 12 * len(fx); off = hdr; tab = b''; data = b''
for c, fl, q in fx:
    if off < 0x280000 < off + len(q):          # (the 32X sees banks 9-13 in windows 1-5, bank 14 in 7: no effect across)
        data += b'\0' * (0x280000 - off); off = 0x280000
    tab += struct.pack('>BBHII', c, fl, 0, off, len(q)); off += len(q); data += q
    while off & 3: data += b'\0'; off += 1
assert off <= 0x300000, 'past bank 14 (3 MB)'
out = b'M9FX' + struct.pack('>HH', len(fx), rate) + tab + data
open(outp, 'wb').write(out)
onsets = []
print('%s: %d effects, %d bytes (%.1f s at %d Hz), %d bytes preloaded (%d effects, %.0f %% of the play log\'s sends)' % (
    outp, len(fx), len(out), len(data) / rate, rate, used, sum(1 for e in fx if e[1]),
    100.0 * sum(cnt.get(e[0], 0) for e in fx if e[1]) / max(1, sum(cnt.get(e[0], 0) for e in fx))))
