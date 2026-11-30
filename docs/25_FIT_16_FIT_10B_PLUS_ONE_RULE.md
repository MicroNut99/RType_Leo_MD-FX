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
