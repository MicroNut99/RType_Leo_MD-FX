# 23 - fit 14: the stray lines are tile rows that came back late (29 Nov 2026)

The owner, 16:41: go back to the videos already sent and find the cause - no more videos of the same problem.

## The old videos, measured

The R-Type Leo videos (13-41-32, 13-46-45): runs of 3-10 wrong pixels, each one picture line high, x 40-180; the wrong
pixels are not the picture shifted.

## Reproduced in the bench, with no console in it

`tb_cart` (the whole cart core: SRAM, PSRAM, GA22, the window, the 32X's reads) against `tb.cpp` (MiSTer's core as it is),
from power-on, every frame: runs of 8 pixels (one tile row) starting at x = 7 mod 8 (the layer's scroll).

The new count in `tb_cart` (`ga23 layer`): GA23's three layers ask for their next tile row when they load the current one,
one after another through `ga23_sdram`, and each row must be back by that layer's next load, 48 clocks later; otherwise
the shifter loads the old row. On a busy screen **hundreds of rows a frame came back late**. A row read is
14 clocks without a wait (the PSRAM's 7 and the handshakes); three in a row and a word of another channel in the way take
it to the limit, and `m92_psram`'s CPU rule (a CPU read that has waited 48 clocks goes first) put the CPU's two words
ahead of a waiting tile row.

## Fit 14 (version 0x0107)

`m92_psram.sv`: the CPU rule never goes ahead of a tile row (it still goes ahead of sprites). Bench: R-Type Leo, 1,000 frames
of play: 2 late rows (frames 328 and 356, the boot screens), 997 pictures 0 wrong, 41 million ROM answers 0 wrong; the
longest tile row 39 clocks of 48.

Everything else is fit 10b's - the core the console ran without boot problems: `map_m92.sv` as fit 10b (no write gate:
fits 12 and 13 out), the window's bank 26 strobes (fit 11) kept, the SRAM read constraints of fit 12 kept (they only ask
the fitter for faster pins). The fit's bat writes the pins' timing (`m92_fit14.io.txt`). Kit:
`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit14\build_m92_fit14.bat`.

docs/20-22's readings (cut PSRAM reads, the SRAM's write timing) were not the cause of the lines: they were never
reproduced, and this is.
