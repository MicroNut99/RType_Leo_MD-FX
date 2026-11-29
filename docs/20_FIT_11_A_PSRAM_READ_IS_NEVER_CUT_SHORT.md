# 20 - fit 11 and V14: a PSRAM read is never cut short (29 Nov 2026)

The owner, 29 Nov 13:44-14:00 (V13 on the console, three videos and a marked screenshot): the lines are still there in
both games, in the same part of the screen (left of the middle, the top two thirds); the stage select leads to a broken
level; "all kinds of screen problems and level loading issues"; "is there a problem with the core?" **Yes.**

## What the videos show

- Lone short horizontal runs of wrong pixels, a picture in three (R-Type Leo 13-46-45, 64-78 s: 140 of 419 pictures;
  Gun Force II 13-51-04: 26 of 390): x 40-180, lines 20-140 in both games, in both picture kinds (runs and 8 bits) -
  so made by the core, not by the copy (`tools/m0/video_lines.py`, `t3` / `t4`).
- R-Type Leo: after the second demo's high scores the screen stays black (1:44-2:18, `P60 S60`: the core runs).
- R-Type Leo, the menu's STAGE at AREA 5: the level plays, its background is vertical stripes. The same start in the
  bench (the cart's RTL, `TB_STAGE=4`, new) and in MAME: the background right. So on the console the ROM's data is not
  what was loaded.

## The cause

`m92_psram.sv` gave a chip's pins to krikzz's mapper two clocks after the 68000 or an SH2 touched the cart, and
**dropped the core's word in flight - its address held 50-150 ns, then changed**. A PSRAM reads its cells destructively
and writes them back inside its cycle: an address taken away early can lose data. And `m92_window.sv` called only the
picture, the registers and the sound log its own: the lock (every picture), the pad (every blank), the poke and the
pause were read from PSRAM chip 1 by the mapper - a chip taken from the core each time, in every second of play, with
or without sound. Effects read from the cart (the slave until V12, the master in V13) took chip 0 the same way.
Two results: the core's tile and sprite words arrive late (the bench with `TB_STEAL=600`: half the frames differ from
the run without - the stray runs), and on the console the ROM's contents go bad as the game runs (inferred from the
stripes and the levels that never load: the bench's chip model cannot lose data).

## Fit 11 (version 0x0104)

- `m92_psram.sv`: the word in flight is finished before the mapper gets the pins (at most 7 clocks later); the pins are
  the mapper's for at least four clocks, and the core starts again a clock after it has gone. No read is cut.
- `m92_window.sv`: all of bank 26 is the window's (`ours`): its strobes take no chip.
- Bench (`tb_cart`, R-Type Leo, 900 frames of play, with and without 1.9 million chip grabs): 37 million ROM answers 0
  wrong, 897 pictures read back 0 wrong.
- The kit: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit11\build_m92_fit11.bat`.

## V14 (the 32X program; works with fit 10b too)

Effects not in SDRAM are fed in flip()'s wait when the core has just finished a picture (its blank: nothing fetched),
1,200 samples a voice; the main loop feeds only a voice under 700 samples ahead. `FIT11` on the FULL status line.
ares: the sound's level as V13's, no trap.

## Fit 11 built (the owner's Quartus, 29 Nov 14:24)

15,051 logic elements (98 %), 424,192 memory bits, timing met (setup +4.103 ns at 40 MHz, hold +0.385 ns), rbf md5
`833dc05c...` - in both `sd_v14` kits as `mega-pro.rbf` (R-Type Leo V14 `55809aa7...`, Gun Force II V14 `801b82bc...`).
