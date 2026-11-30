# 26 - fit 17: no two SRAM writes in clocks running (29 Nov 2026)

The owner, 18:14: "do you know what R-Type's problem is?" - the level select into a striped Area 5, levels that do not load,
the black screen after the demo, the RAM test on newer fits. The bench (whose SRAM is ideal) draws Area 5 right.

## Found

`m92_sram.sv` issues one access a clock. When two writes came in clocks running (the core's, or the picture writer's
words, or one of each), the write enable stayed low from the first into the second while the address changed: the chip
was never released between them, and the first word can be written at any address the pins pass through on the way to
the second (an asynchronous SRAM writes for as long as WE is low). The bench's new count (`tb_cart`: "sram back-to-back
writes"): **R-Type Leo, 1,000 frames of play: 121,006 such pairs, ~121 a frame, in every frame.** They corrupt the SRAM -
the CPU's work RAM, GA23's video RAM (the tile maps: a level's background), GA21's sprite buffer - only on the console,
where the pins are real; how often depends on each fit's pin timing (fit 10b's happens to be kind: inferred).

## Fit 17 (version 0x010A)

A write candidate waits one clock after a write (reads do not; the CPU's reads keep their deadline). Bench, R-Type Leo, 1,000
frames of play: **0 back-to-back writes**; the CPU / VRAM / buffer waits as before (0.001 / 0.001 / 0 clocks on average, 2 /
3 / 0 at most); **every frame equal to fit 16's**; 0 writes lost; 997 pictures through the window 0 wrong; 41 million ROM
answers 0 wrong.

Sources: fit 16's (fit 10b, `df020e6`, + docs/23's tile-row rule) + this; no pin constraints (`fit_kit.sh` is fit 10b's
again; the shipped sources are the repository's `fpga/rtl` and `fpga/mapper` now). Four seeds, each with its pin report:
`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit17\build_m92_fit17.bat`.

Also (fit 16's sources, R-Type Leo's attract mode, 1,500 frames, every 10th against MiSTer's core): the title's colour
cycling one frame apart (timing), no wrong tiles.
