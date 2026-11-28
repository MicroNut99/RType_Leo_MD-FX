#!/usr/bin/env python3
"""loops.py <survey.txt> <survey.wav> : each long command's loop, from MAME's own output (the sound board plays the
same notes again, so the waveform itself repeats): for a probe 10 s long taken at 20 s and at 40 s from the start,
the lag (8-270 s) where the samples match best (normalised correlation of the 11 kHz signal). Prints the loop
length, the intro (where the first repeat begins = probe start - lag... found by sliding back) and the score."""
import sys, wave, numpy as np
from scipy.signal import fftconvolve
log = [l.split() for l in open(sys.argv[1]) if l.strip()]
cmds = [(c, int(f)) for c, f in log if c != 'end']; endf = int([f for c, f in log if c == 'end'][0])
w = wave.open(sys.argv[2]); n = w.getnframes(); SR = w.getframerate()
a = np.frombuffer(w.readframes(n), dtype=np.int16).reshape(-1, w.getnchannels()).astype(np.float32).mean(1)
spf = n / (endf + 1)
for i, (c, f) in enumerate(cmds):
    s1 = int((cmds[i + 1][1] if i + 1 < len(cmds) else endf) * spf)
    seg = a[int(f * spf):s1]
    env = np.convolve(np.abs(seg), np.ones(SR // 20) / (SR // 20), 'same'); on = np.nonzero(env > 100)[0]
    st = on[0]; x = seg[st:]
    res = []
    for p0 in (20, 40):
        pr = x[p0 * SR:(p0 + 10) * SR]
        if len(x) < (p0 + 10 + 9) * SR: continue
        # correlation of the probe against the rest after it
        rest = x[(p0 + 8) * SR:]
        num = fftconvolve(rest, pr[::-1], 'valid')
        e = np.sqrt(fftconvolve(rest ** 2, np.ones(len(pr)), 'valid')) * np.linalg.norm(pr) + 1e-9
        r = num / e; k = int(np.argmax(r)); lag = (k + 8 * SR) / SR
        res.append((lag, r[k]))
    if not res: print(f"{c}: too short"); continue
    L = res[0][0]
    # the loop's start: the earliest t where x[t:t+5s] equals x[t+L:t+L+5s]
    Ls = int(round(L * SR)); best = None
    for t in np.arange(0, min(60, len(x) / SR - L - 5), 0.05):
        u = x[int(t * SR):int((t + 5) * SR)]; v = x[int(t * SR) + Ls:int((t + 5) * SR) + Ls]
        if len(v) < len(u): break
        cc = np.dot(u, v) / (np.linalg.norm(u) * np.linalg.norm(v) + 1e-9)
        if cc > 0.98: best = t; break
    print(f"{c}: loop {L:7.3f} s (score {res[0][1]:.4f}" + (f"; again from 40 s: {res[1][0]:7.3f} s, {res[1][1]:.4f}" if len(res) > 1 else "") +
          f"); the loop begins {best if best is not None else float('nan'):.2f} s after the first sound")
