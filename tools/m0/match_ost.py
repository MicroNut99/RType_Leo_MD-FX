#!/usr/bin/env python3
"""match_ost.py <survey.txt> <survey.wav> <ost.mp3> <tracklist.txt> [clip_s]
Each music command MAME played alone (tools/m0/survey.lua, S_LIST) found in the owner's soundtrack: log band energies
(20 a second, 24 bands), each command's first clip_s seconds from its first sound slid along the whole soundtrack
(normalised correlation, FFT), the best place named by the tracklist's track. Needs ffmpeg, numpy, scipy."""
import sys, subprocess, wave, numpy as np
from scipy.signal import fftconvolve
SR = 11025; HOP = SR // 20; NF = 1024
def feats(x):
    nb = (len(x) - NF) // HOP
    idx = np.arange(NF)[None, :] + HOP * np.arange(nb)[:, None]
    S = np.abs(np.fft.rfft(x[idx] * np.hanning(NF), axis=1))
    edges = np.unique(np.geomspace(4, NF // 2, 25).astype(int))
    B = np.stack([S[:, a:b].sum(1) for a, b in zip(edges[:-1], edges[1:])], 1)
    L = np.log(B + 1e-3)
    return L - L.mean(1, keepdims=True)            # loudness out: the shape of the spectrum a frame
log = [l.split() for l in open(sys.argv[1]) if l.strip()]
cmds = [(c, int(f)) for c, f in log if c != 'end']; endf = int([f for c, f in log if c == 'end'][0])
w = wave.open(sys.argv[2]); n = w.getnframes(); assert w.getframerate() == SR
a = np.frombuffer(w.readframes(n), dtype=np.int16).reshape(-1, w.getnchannels()).astype(np.float32).mean(1)
spf = n / (endf + 1)
ost = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', sys.argv[3], '-ac', '1', '-ar', str(SR), '-f', 's16le', '-'],
                                   capture_output=True).stdout, dtype=np.int16).astype(np.float32)
tl = []
for l in open(sys.argv[4], encoding='utf-8', errors='replace'):
    l = l.strip().replace('\r', '')
    if l[:1].isdigit() and ':' in l.split()[0]:
        m, s = l.split()[0].split(':'); tl.append((int(m) * 60 + int(s), l.split(' ', 1)[1]))
clip_s = float(sys.argv[5]) if len(sys.argv) > 5 else 30
O = feats(ost); On = O / (np.linalg.norm(O, axis=1, keepdims=True) + 1e-9)
print(f"# soundtrack {len(ost)/SR:.0f} s; clip {clip_s:.0f} s; score = mean cosine of the frames (1 = the same)")
for i, (c, f) in enumerate(cmds):
    s1 = int((cmds[i + 1][1] if i + 1 < len(cmds) else endf) * spf)
    seg = a[int(f * spf):s1]
    env = np.convolve(np.abs(seg), np.ones(SR // 20) / (SR // 20), 'same')
    on = np.nonzero(env > 100)[0]
    if not len(on): print(f"{c}: silent"); continue
    st = on[0]; dur = (on[-1] - st) / SR
    q = seg[st:st + int(clip_s * SR)]
    if len(q) < NF * 4: print(f"{c}: {dur:.1f} s, too short to match"); continue
    Q = feats(q); Qn = Q / (np.linalg.norm(Q, axis=1, keepdims=True) + 1e-9)
    # sum over bands of the cross-correlation = sum over frames of cosine at each lag
    sc = sum(fftconvolve(On[:, b], Qn[::-1, b], 'valid') for b in range(On.shape[1])) / len(Qn)
    k = int(np.argmax(sc)); t = k * HOP / SR
    name = [nm for s, nm in tl if s <= t + 0.5]; tno = len(name) + 1
    second = np.sort(sc)[-int(5 * 20)] if len(sc) > 200 else 0
    print(f"{c}: sounds {dur:5.1f} s; best at {t:7.1f} s = track {tno:02d} '{name[-1] if name else '?'}'"
          f" (+{t - [s for s, nm in tl if s <= t + 0.5][-1]:.1f} s), score {sc[k]:.3f}")
