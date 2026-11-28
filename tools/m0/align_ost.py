#!/usr/bin/env python3
"""align_ost.py <survey.txt> <survey.wav> <ost.mp3> <map> : each music command's exact start in the soundtrack and
its loop. <map> = "cmd:track_start_s,..." (the tracklist's start of the track the command matched, match_ost.py).
For each: MAME's first 8 s searched within +-15 s of that start (where the track really begins); then the
soundtrack's own repeat (the lag, 30-300 s, at which the track's features match themselves best) = its loop length."""
import sys, subprocess, wave, numpy as np
from scipy.signal import fftconvolve
sys.path.insert(0, __file__.rsplit('/', 1)[0])
SR = 11025; HOP = SR // 20; NF = 1024
def feats(x):
    nb = (len(x) - NF) // HOP
    idx = np.arange(NF)[None, :] + HOP * np.arange(nb)[:, None]
    S = np.abs(np.fft.rfft(x[idx] * np.hanning(NF), axis=1))
    edges = np.unique(np.geomspace(4, NF // 2, 25).astype(int))
    B = np.stack([S[:, a:b].sum(1) for a, b in zip(edges[:-1], edges[1:])], 1)
    L = np.log(B + 1e-3); L -= L.mean(1, keepdims=True)
    return L / (np.linalg.norm(L, axis=1, keepdims=True) + 1e-9)
def xc(O, Q): return sum(fftconvolve(O[:, b], Q[::-1, b], 'valid') for b in range(O.shape[1])) / len(Q)
log = [l.split() for l in open(sys.argv[1]) if l.strip()]
cmds = dict((c, int(f)) for c, f in log if c != 'end'); order = [c for c, f in log if c != 'end']
endf = int([f for c, f in log if c == 'end'][0])
w = wave.open(sys.argv[2]); n = w.getnframes()
a = np.frombuffer(w.readframes(n), dtype=np.int16).reshape(-1, w.getnchannels()).astype(np.float32).mean(1)
spf = n / (endf + 1)
ost = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', sys.argv[3], '-ac', '1', '-ar', str(SR), '-f', 's16le', '-'],
                                   capture_output=True).stdout, dtype=np.int16).astype(np.float32)
O = feats(ost); T = len(ost) / SR
for item in sys.argv[4].split(','):
    c, ts = item.split(':'); ts = float(ts)
    i = order.index(c); f = cmds[c]
    s1 = int((cmds[order[i + 1]] if i + 1 < len(order) else endf) * spf)
    seg = a[int(f * spf):s1]
    env = np.convolve(np.abs(seg), np.ones(SR // 20) / (SR // 20), 'same'); st = np.nonzero(env > 100)[0][0]
    Q = feats(seg[st:st + 8 * SR])
    lo = max(0, int((ts - 15) * 20)); hi = min(len(O), int((ts + 15 + 8) * 20))
    sc = xc(O[lo:hi], Q); k = int(np.argmax(sc)); start = (lo + k) / 20
    # the loop: the track's features against themselves, the first 20 s after the start found again later
    R = O[int(start * 20):int(min(T, start + 330) * 20)]
    probe = R[:20 * 20]
    s2 = xc(R, probe); lags = np.arange(len(s2)) / 20
    ok = (lags >= 30)
    L = lags[ok][np.argmax(s2[ok])] if ok.any() else 0
    print(f"{c}: start {start:8.2f} s (tracklist {ts:.0f}, score {sc[k]:.3f}); repeats after {L:6.2f} s (score {s2[ok].max() if ok.any() else 0:.3f})")
