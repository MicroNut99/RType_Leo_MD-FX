#!/usr/bin/env python3
"""survey_ana.py <survey.txt> <survey.wav> [out.csv]
The sound-board survey (tools/m0/survey.lua) read back: each command's sound - its level, how long it lasts, whether
it is still going at the end of its slot (music) - from MAME's -wavwrite file and the frame each command was sent."""
import sys, wave, numpy as np
log = [l.split() for l in open(sys.argv[1]) if l.strip()]
cmds = [(int(c, 16), int(f)) for c, f in log if c != 'end']
endf = int([f for c, f in log if c == 'end'][0])
w = wave.open(sys.argv[2]); sr = w.getframerate(); n = w.getnframes()
a = np.frombuffer(w.readframes(n), dtype=np.int16).reshape(-1, w.getnchannels()).astype(np.float32)
mono = a.mean(1)
# frames to samples: the wav's last sample is the run's last frame (MAME writes from frame 0)
spf = n / (endf + 1)
fps = sr / spf
blk = int(sr / 20)                                   # 50 ms
out = open(sys.argv[3], 'w') if len(sys.argv) > 3 else None
print(f"# {len(cmds)} commands, {sr} Hz, {fps:.3f} frames a second")
print("cmd  peak_rms  sounding_s  last_s  at_end   class")
for i, (c, f) in enumerate(cmds):
    s0 = int(f * spf); s1 = int((cmds[i + 1][1] if i + 1 < len(cmds) else endf) * spf) - int(0.1 * sr)
    seg = mono[s0:s1]
    nb = len(seg) // blk
    r = np.sqrt((seg[:nb * blk].reshape(nb, blk) ** 2).mean(1)) if nb else np.zeros(1)
    on = r > 60
    snd = on.sum() * 0.05
    last = (np.nonzero(on)[0][-1] + 1) * 0.05 if on.any() else 0
    at_end = on[-20:].mean() if nb >= 20 else 0       # the slot's last second
    cls = 'silent' if not on.any() else ('music' if at_end > 0.5 and last > (nb * 0.05 - 1.5) else 'effect')
    line = f"{c:02x}  {r.max():8.0f}  {snd:9.2f}  {last:6.2f}  {at_end:5.2f}   {cls}"
    print(line)
    if out: out.write(f"{c:02x},{r.max():.0f},{snd:.2f},{last:.2f},{at_end:.2f},{cls}\n")
