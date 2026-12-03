#!/bin/bash
# m92_cart.sh <game.sdr> <out dir> - the M92 cart for the Mega EverDrive PRO (docs/07): R-Type Leo MD-FX as a 32X
# cartridge file. No Sega CD, no disc, no boot stack: the 32X boots the program
# (m92x/) from bank 0 as any 32X cartridge; beside it on the SD card go the core's mega-pro.rbf (fpga/, fit 6 on) and,
# for the music, the .cue and tracks of docs/02 (MD+).
#   <game.sdr>  the core's ROM image as MiSTer's loader leaves it (fpga/sim/mra2sdr.py from the owner's ROM set)
#   <out>/R-Type_Leo_32X_MD+FX_<VERSION>.32X (the owner's name, 28 Nov 2026) - the file holds the game: the work folder only.
# The file (cart byte addresses = file offsets; banks of 512 KB):
#   bank 0        the program (the 68000's and the SH2s', m92x.32x)
#   0x100000-     PSRAM chip 0 from CHIP0_BASE = 0x100000 (banks 2-8): the core's even words (fpga/rtl/m92_psram.sv)
#   0x800000-     PSRAM chip 1 from CHIP1_BASE = 0 (banks 16-22): its odd words
# Each word as the core reads it (its little-endian SDRAM word) at its chip's place: the EverDrive's PSRAM gives the
# file's even byte as the word's high half (Gate of Thunder docs/33), so each pair of bytes is swapped here.
# SFX=<the effects file> (docs/08, tools/sfx/m92_sfx.py): at cart 0x480000 (banks 9-14, after chip 0's ROMs; the 68000
# puts them in windows 1-5 and 7). VERSION=Vnn (V01), M92_STATUS=0|1 (1). MUSIC_CUE=<the mdplus .cue> (docs/02): its text again as <name>.cue in <out>,
# the name MD+ looks for (the tracks it names must be copied beside it). ROOTDIR: the toolchain (/opt/toolchains/sega).
# NOFLASH=0: the ROM as it is (by default two bytes of the CPU ROM are changed: docs/46, the ship's white blink).
set -e
SDR=$(readlink -f "$1"); O=$2; REPO=$(cd "$(dirname "$0")/.." && pwd)
R="${ROOTDIR:-/opt/toolchains/sega}"; V="${VERSION:-V01}"
NAME=R-Type_Leo_32X_MD+FX_$V
mkdir -p "$O"; O=$(readlink -f "$O")
T=$(mktemp -d); cp -r "$REPO/m92x/." "$T/"; rm -rf "$T/build" "$T"/*.elf "$T"/*.32x "$T"/src-md/*.o "$T"/src-md/*.bin "$T"/src-md/*.elf
make -C "$T" ROOTDIR="$R" M92_VER="$V" M92_STATUS="${M92_STATUS:-1}" > "$O/${NAME}_build.log" 2>&1 \
  || { tail -20 "$O/${NAME}_build.log"; exit 1; }
python3 - "$T/m92x.32x" "$SDR" "$O/$NAME.32X" "${SFX:-}" <<'PYEOF'
import sys, os
prog, sdrp, out, sfx = sys.argv[1:5]
p = open(prog, 'rb').read(); sdr = open(sdrp, 'rb').read()
assert p[0x100:0x108] == b'SEGA SSF' and len(p) <= 0x100000, 'the program must fit banks 0-1'
assert len(sdr) == 0x1000000, 'not a 16 MB .sdr'
if os.environ.get('NOFLASH', '1') != '0':      # docs/46: no white blink of the ship (the 32X shows one frame in two:
    sdr = bytearray(sdr)                        # the blink was a ship white all through its invulnerable time)
    assert sdr[0x13A6:0x13A9] == b'\xe8\x12\x00' and sdr[0x7F001] == 0, 'not the R-Type Leo (World) ROM this patch is for'
    sdr[0x13A7] = 0x01                          # 13A6 call 13BBh (the white palette 1ABh) -> call 13AAh (the ship's own)
    sdr[0x7F001] = 0x11                         # padding in ROM H0 takes the 0x11 back: the boot's ROM H0 CHECK stays OK
    print('the ship\'s white blink removed (NOFLASH=0 keeps it)')
CHIP_BASE = (0x100000, 0x000000); CHIP_FILE = (0x000000, 0x800000)
def pack(a):                                    # m92_psram.sv's pack(): the chip's byte offset of the core's word pair
    o = (a >> 2) << 1
    if (a >> 22) & 3 == 3: return o - 0x380000  # tiles 0xC00000-
    if (a >> 22) & 1: return o - 0x180000       # sprites 0x400000-
    return o                                    # the CPU's ROM 0-
f = bytearray(0xB80000)                         # up to chip 1's 3.5 MB (banks 0-22; 14 MB is banks 0-27)
f[:len(p)] = p
top = 0
for lo, hi in ((0x000000, 0x100000), (0x400000, 0x800000), (0xC00000, 0xE00000)):
    for a in range(lo, hi, 2):
        c = (a >> 1) & 1
        x = CHIP_FILE[c] + CHIP_BASE[c] + pack(a & ~3)
        f[x] = sdr[a + 1]; f[x + 1] = sdr[a]    # the core's word w = sdr[a] | sdr[a+1] << 8: its high byte first
        top = max(top, x + 2)
assert top <= len(f) and top <= 0xE00000, 'past bank 27'
assert not any(f[len(p):0x100000]), 'the program overlaps chip 0'
if sfx:
    x = open(sfx, 'rb').read(); assert x[:4] == b'M9FX' and len(x) <= 0x300000, 'not an effects file, or past bank 14'
    assert not any(f[0x480000:0x480000 + len(x)]), 'the effects overlap the ROMs'
    f[0x480000:0x480000 + len(x)] = x; print('the effects: %d bytes at cart 0x480000' % len(x))
open(out, 'wb').write(f)
print('%s: %d bytes (%d banks), the program %d bytes, the ROMs to 0x%06X' % (out, len(f), len(f) // 0x80000, len(p), top))
PYEOF
if [ -n "$MUSIC_CUE" ]; then cp "$MUSIC_CUE" "$O/$NAME.cue"; echo "$O/$NAME.cue (copy the tracks it names beside it)"; fi
rm -rf "$T"
