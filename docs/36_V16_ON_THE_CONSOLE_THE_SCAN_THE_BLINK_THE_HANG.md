# 36 - V16 + core 0x0203 on the console: every picture against MiSTer's, the blink, the hang (1 Dec 2026)

The owner's video, 1 Dec 05:45 (3 min 30 s, 60 frames a second, kit `sd_v16_core0203`): "scan for missing frames, tiles and
glitching. its 60fps and there are many problems. Demo crashes at the end." Then: "Turn off RType ship blink. RType never
blinks."

## 1. The method

- **The reference**: MiSTer's core in the bench (`tb`, the core as MiSTer has it, `68a4683`), the attract mode from power-on,
  every frame to 11,800 (PNG, `work/r_ref`). The cart's own logic beside it (`tb_cart`, core 0x0203, `TB_CONSOLE=1`).
- **The video**: sampled at each game pixel's centre (the capture's grid as docs/35: x 322 + 4.1 x, y 39.5 + 4.5 y), a new
  picture wherever 0.05 % of the pixels changed: 4,000 pictures in 12,641 frames.
- **Each picture against MiSTer's frames** (the best of 50 around video frame - 121): pixels off by more than 60, and runs
  of 5-80 pixels on one line off by more than 100 with the lines above and below right (a dash, a line of a layer missing).

## 2. What the console showed

| | |
|---|---|
| **T (docs/35)** | **0 from start to end**: no PSRAM tile word was still changing at 150 ns. The PSRAM's read time is not the dashes' cause. |
| **The pictures** | 3,475 compared up to the hang: **every one is MiSTer's frame**, 0.1-1.6 % of pixels off - the capture (green and red edges, the encoder's key frame every 250 frames). |
| **Dashes** | none of docs/35's on the sun. **One event**: video 2:47 (pictures 10,024 and 10,030, Area 4's demo) - on one line (137, then 143) the explosions' sprites are missing in runs of 15-21 pixels, 36 apart, the background right under them. A sprite row that came back transparent (GA22), as docs/35's tile rows did. Console only (the bench: 0). |
| **Pictures a second** | **20 in play** (each picture 3 frames; Area 3: 30). V15 + core 0x0201: 29-30. The status line: `C0+24+9` - 9 ms after the copy that V15 did not have (`C0+26+0`). In ares, the same V16 (and one with the console's longer status text): `C0+30+0`. Console only; cause not found. |
| **The blink** | MiSTer's core draws the ship and a white copy of it on alternate frames (frames 1,480-1,487). At 60 a second: a steady ship. The 32X showing every third frame alternates them: a 10 Hz blink. |
| **The end** | 2:59: after the 4th demo's BEST PILOTS the screen stays black; the core runs (S60), the game is stuck. **MiSTer's core in the bench does the same at the same frame** (black from frame 10,720 to 11,800) - not the console. |

## 3. The hang, read in the bench

- Frame 10,732: the game writes sound command **0xB7** (word 0xC2B7) - never seen in MAME. Frame 10,733: a task spawns
  objects in a loop (`0x9566`, handler 0x9261) **403 times** into a table of 320 (ss:0x2AF0-0x8EF0, 0x50 each); the next
  allocation (`0x4873`: search for a free slot) loops for ever.
- MAME 0.264 (the owner's ROM set), 205 s of attract, **Demo Sounds Off as on the cart** (the .mra's DIP bit 6 = 0): the
  same commands, then after the 5th 0x20 nothing, and the title and the 5th demo come. Demo Sounds On: the same.
- The bench with demo sounds on (`TB_DIP=40`) gives MAME's commands one for one (an offset of 75-78 frames).
- **The cause: the sound board's answer came in the same clock as the command.** The stub (`m92_sound_cart.sv`) answers
  each 0x20 at once; a sound CPU answers later. The bench with the answer 20,000 clocks (0.5 ms) late (`M92_SND_DELAY`):
  every frame equal to before up to 10,737, then no 0xB7 - the fade, the title (frame 11,054: the title's picture) and on,
  as MAME. Demo sounds on with the answer at once: 0xB7 at the same frame and the same hang.

## 4. What changes

**Core 0x0204** (`fpga/core0204/build_m92_core0204r.bat`, the owner's `RType_Leo_MD-FX\fpga\core0204\`): core 0x0203 and
- `m92_sound_cart.sv`: the answer to each 0x20 0.5 ms after it (the hang);
- `m92_psram.sv`: a chip selected a clock after its address is on the pins (it changed on the same edge as CE# fell; the
  read is still taken 175 ns after the address, 150 after CE#). The docs/35 measure said the words are settled; a word
  read from a half-changed address would be settled too, and wrong - the sprite line at 2:47 is such a word or not, the
  console will say. Bench: 2,100 frames equal to core 0x0203 frame for frame.

**Program V17** (works on 0x0203 too):
- **the blink**: only frames of the same parity as the last one shown are taken (any after 3 blanks with none). At 30
  pictures a second nothing changes; at 20 it is 15 steady ones in place of 20 that blink. ares (replay of core 0x0204's
  RTL): P30, `C2+29+0`.
- the status line: T (always 0) replaced by **`Q<a>+<b>`** - the milliseconds a picture of the post: the registers' reads,
  the status runs - and **`R<n>`**, the times a second the status runs were made again; X and F leave line 1 (in FULL).
  Where the 9 ms go is the next measure. The runs are made with a table (`bit8`), not a shift by a variable (the SH2 has
  none: a library call a pixel).

Kit **`sd_v17_core0204`**: V17 + core 0x0204's rbf once built.

### Core 0x0204 built (1 Dec 10:18-10:26): three seeds, 15,077-15,117 logic elements (98 %), timing met (+2.6 to +4.5 ns)

| seed | setup slack | SRM_A out max / min | WE (fall) max / min | PSR0 A out / D setup | PSR1 A out / D setup |
|---|---|---|---|---|---|
| **1** | **+4.48** | 14.3 / 6.8 | 10.6 / 9.0 | 14.3 / 15.2 | 13.0 / 12.6 |
| 2 | +3.76 | 13.8 / 5.7 | - | 16.0 / 13.7 | 12.7 / 14.4 |
| 3 | +2.58 | 12.3 / 5.7 | - | 15.4 / 12.6 | 14.9 / 16.2 |

Seed 1: the SRAM write 7.2 ns before WE falls and 8.7 after it rises, a read 33 ns of 50; the PSRAM's address 25 ns before
CE# and 175 ns before the word is taken. Kit **`sd_v17_core0204`**: V17 + seed 1 (rbf `878c9d9a...`, CORE 0204).

**Core 0x0204's logic in the cart bench** (`tb_cart`, `TB_CONSOLE=1`, 11,150 frames from power-on): no 0xB7; after the 5th
0x20 (frame 10,719) the fade, the title again and on (488 different pictures from frame 10,600, the last at 11,149);
10,580 pictures through the window, 0 wrong; ROM answers 0 wrong.

## 5. The dashes are in this video too (found again, 1 Dec afternoon)

Section 2's scan missed them: they are low in contrast (the sun's pale yellow against the sky's darker yellow, under the
60 it counted), so its "dashes" were runs off by more than 100. Found with `vscan.py` (work folder): a line that stands out
from the lines above and below it in the video but not in MiSTer's frame. Demo 1, on the sun's upper edge (the owner's
area): pictures 1,930-2,410 of the video, lines 68-92, e.g. 0:36.7 (line 68, x 104-108 and 112-116), 0:36.8, 0:36.9, 0:37.2.

- **The layer**: MiSTer's core in the bench with its layers switched off one at a time (`tb` `TB_LAYERS`, new): the sun and
  the sky round it are both GA23's layer 2. The dash pixels are layer 2's own sky colour - not a layer missing.
- **Not a stale word**: the cart bench with one chip's tile-row words replaced by that chip's previous word (`M92_FAULT`,
  `tb_cart TB_FAULT=frame:line0:line1:chips`, new) gives other colours (black, white), not the console's.
- **A tile row from another line**: at 0:36.8 and 0:37.2 the dash is, pixel for pixel, layer 2 three lines higher (dy -3)
  - the right tile, the wrong row of it. The row in a tile is the PSRAM address's low bits: an address read wrong. The
  others match no single line (perhaps the two chips wrong differently; not shown).
- That is what core 0x0204's PSRAM change addresses: in 0x0203 the address and CE# changed on the same edge (pins skewed by
  routing could start a read on a half-changed address); in 0x0204 the address stands 25 ns before CE# falls. The console
  decides. If the dashes stay: a core that reads each tile row twice and counts the mismatches.
