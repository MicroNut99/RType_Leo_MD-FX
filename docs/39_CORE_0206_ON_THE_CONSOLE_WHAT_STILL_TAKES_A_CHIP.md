# 39 - core 0x0206 on the console; what still takes a chip: core 0x0207 records it, V18 shows it (2 Dec 2026)

The owner, 2 Dec 10:21, with V17 + core 0x0206's video (8 min 36 s, the attract twice): "looking better. But there are
still lines."

## 1. The video (`full.py`, `classify.py` against MiSTer's frames: offset 370, the second attract 17,404)

| | core 0x0204 | 0x0205 | **0x0206, 1st attract** | **0x0206, 2nd attract** |
|---|---|---|---|---|
| Area 1 | 42 | 6 | 5 | |
| Area 2 | 104 | 9 | 1 | |
| Area 3 | 294 | 25 | 14 | |
| Area 4 | 273 | 2 | 2 | |
| **areas 1-4** | **713** | **42** | **22** | **21** |
| areas 5-6 | 218 | - | 1 | 1 |

Half of the 0x0205 count gone; the rest in the same place. **Many come back at the same game frame in both attracts** (MiSTer's
2,294-2,298, 8,858-8,876, 9,322, 9,864, 10,438): matched pixel for pixel, a cloud row of layer 2 drawn 8 pixels right.

The bench draws those frames equal to MiSTer's (core 0x0206's logic with the console's reads, MiSTer's 2,288-2,303 = the
bench's 2,286-2,301, 0 pixels off; the longest tile row wait 40 clocks of 96). Console only, again.

## 2. The mapper still takes a chip

The status line's `G` (words the mapper interrupted) is the same with core 0x0206 as before: 73-98 a second in play,
140-320 on still screens (`ocr.py`). Core 0x0206 sends no read of bank 26 to the mapper, the 68000 runs in its own RAM
(the Z80 held), the SH2s' code, constants, vectors and DMA are all in SDRAM (`mars_ram.ld`, crt0.s), no effect plays in the
demos (`E0`). Nothing the program does should reach the PSRAM - and something does, about 86 times a second in play
(the slave's PWM buffer rate is 86.1 a second: 22,041 / 256 - a match, not yet a cause).

Not knowing what it is, the next step measures it on the console.

## 3. Core 0x0207 and V18

`fpga/rtl/m92_stealrec.sv` (in `m92_cart_top.sv`; `M92_STEALREC_OFF` without): for each chip taken by krikzz's mapper
(map_m92.sv `sys0` / `sys1`, sampled as m92_psram.sv samples them) - a count per chip, the count of those held 3 clocks or
less (a glitch, not a read), and for the last one held longer: the cart address on the bus then (the mapper's bank + the
CPU's address), its chip and its length in 40 MHz clocks. Window registers 10, 11 (were the PSRAM settling counts: 0 on
the console since docs/36), 13, 14, 15. Checked alone in Verilator (a 2-clock glitch, a 20-clock read of 0xD12346, a 10-clock
read of 0x4A0010: counted and recorded as such); the core builds in the bench (`VDEFS=+define+M92_VERSION=16'h0207`).

V18 (program only): with core 0x0207 the status box has its second line (SCREEN DIAGS goes to FULL by itself):

`A<chip 0>/<chip 1> Y<short> L<address, hex> K<chip> N<clocks> G<words interrupted>` - a second's counts, the last
longer steal. The address says who: bank 26 (0xD0xxxx-0xD7xxxx) the window, 0x480000-0x77FFFF the effects (banks 9-14),
0x000000-0x0FFFFF the program, else something reading the core's ROMs.

Kit: `fpga\core0207` (`build_m92_core0207r.bat`, version 0x0207 = 519, three seeds), `sd_v18_core0207` (V18 + the
tracks; its `mega-pro.rbf` after the build). Wanted from the console: a photo or a few seconds of video of the two
status lines in play and on a still screen.

### Core 0x0207 built (2 Dec 11:20-11:38): three seeds, 14,777-14,801 logic elements (96 %), all timing met

| seed | setup slack | SRAM address out max / min | WE (fall) max / min | write: before WE / after WE | read of 50 ns |
|---|---|---|---|---|---|
| 1 | +3.26 | 13.5 / 6.4 | 12.7 / 11.1 | 10.1 / 6.2 ns | 34.9 ns |
| **2** | **+3.49** | 13.6 / 5.3 | 9.7 / 8.1 | **7.0 / 8.1 ns** | **32.0 ns** |
| 3 | +3.53 | 14.6 / 6.7 | 11.3 / 8.9 | 6.8 / 7.9 ns | 33.1 ns |

Seed 2 in kit **`sd_v18_core0207`** (rbf `af0e6a76...`, CORE 0207, program V18 `ba7dec1c...`): both write margins 7 ns or
more, the shortest read.
