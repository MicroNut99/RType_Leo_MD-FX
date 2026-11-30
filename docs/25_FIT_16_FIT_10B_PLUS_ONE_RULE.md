# 25 - fit 15 refused; fit 16: fit 10b and the tile-row rule, nothing else, four seeds (29 Nov 2026)

## Fit 15 (built 17:52) is not shipped

The pin constraints of docs/24 (the address no sooner than 9.5 ns) made the fitter delay the address and data paths
by routing: `m92_fit15.io.txt` has the address out from 13.15 to **31.83 ns** (a read would be ~42 ns), the summary -20 ns
of setup and -3.6 ns of hold on the core's clock. The constraints' frame offset (3.74 ns, docs/24) was an estimate; the
approach fails either way. All pin constraints are dropped.

## Fit 16 (version 0x0109)

The sources of fit 10b exactly (commit `df020e6`: the core the console has run with no RAM test failure) with one change,
docs/23's rule in `m92_psram.sv` (the CPU never ahead of a tile row), and fit 10b's `m92.sdc` (no pin constraints). Its
logic is fit 14's bench-tested one (fit 14 = this plus the bank 26 window change). Placement is the fitter's, so the
bat builds it with four seeds (`SEED` 1-4), each with its pin report; the seed whose SRAM pins come closest to fit 10b's
(the write enable rising ~1 ns after the address starts to move, a read near 28 ns) goes into the kits. Kit:
`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit16\build_m92_fit16.bat` (about 40 minutes).

## Fit 16 built (the owner's Quartus, 29 Nov ~18:05), four seeds; the pins against fit 10b's (slow model)

The bench on fit 16's exact sources (`tb_cart`, Gun Force II from power-on): 0 tile rows late; the pit screen's 109
frames equal to MiSTer's core (`tb.cpp`); 596 pictures through the window 0 wrong; 25.7 million ROM answers 0 wrong.

| Build | A read (address out + 10 + data setup) | WE rises after the next address starts to move (slow / fast) |
|---|---|---|
| fit 10b (the console: boots every time) | 28.1 ns | 1.4 / 2.0 ns |
| fit 11 (the console: RAM test failed once) | 32.3 | 1.0 / 0.0 |
| fit 14 (not shipped) | 23.7 | 5.5 / 3.8 |
| **fit 16 seed 1** | **29.8** | **1.0 / 2.0** |
| fit 16 seed 2 | 31.1 | 2.3 / 3.5 |
| fit 16 seed 3 | 31.8 | 1.8 / 2.2 |
| fit 16 seed 4 | 32.1 | 2.1 / 2.0 |

Seed 1 (rbf `95e0ebbf...`, 15,077 logic elements) is the closest to fit 10b: its write the same, its read 1.7 ns slower
(between fit 10b's and fit 11's). Kits `sd_v13_fit16` in both game folders: V13's program, seed 1's core.
