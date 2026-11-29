#!/bin/bash
# rec22.sh <game>: each effect of <game>.elist alone into w_<game>/<cmd>.wav (as rec.sh), each cut to start at frame 380
# as soon as it is written (the disk): m92_sfx.py then slices at frame 10 (SFX_FROM=10)
g=$1; mkdir -p w_$g
for e in $(tr ',' ' ' < $g.elist); do c=${e%%:*}; h=${e##*:}
  E_CMD=$c E_HOLD=$h /usr/games/mame $g -rompath /home/claude/m92w/roms -skip_gameinfo -nothrottle -video none -sound none \
    -samplerate 22050 -wavwrite w_$g/$c.wav -debug -debugger none -autoboot_script eff1.lua > /dev/null 2>&1
  python3 - w_$g/$c.wav <<'PY'
import sys, wave
p = sys.argv[1]; w = wave.open(p); prm = w.getparams(); d = w.readframes(w.getnframes()); w.close()
a = int(380 * prm.framerate / 59.941) * 4
o = wave.open(p, 'wb'); o.setparams(prm); o.writeframes(d[a:]); o.close()
PY
done
echo done $g
