#!/bin/bash
# rec.sh <game>: each effect of <game>.elist alone into w_<game>/<cmd>.wav
g=$1; mkdir -p w_$g
for e in $(tr ',' ' ' < $g.elist); do c=${e%%:*}; h=${e##*:}
  E_CMD=$c E_HOLD=$h /usr/games/mame $g -rompath /home/claude/m92w/roms -skip_gameinfo -nothrottle -video none -sound none \
    -samplerate 22050 -wavwrite w_$g/$c.wav -debug -debugger none -autoboot_script eff1.lua > /dev/null 2>&1
done
echo done $g
