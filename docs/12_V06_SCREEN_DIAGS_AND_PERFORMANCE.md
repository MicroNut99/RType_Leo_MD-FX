# 12 - V06: screen diagnostics, performance, fit 10's registers (28 Nov 2026)

The owner, 28 Nov 22:01: "Make sure to include screen diagnostics. Include everything you can think of to improve
performance. Make the visibility of the screen diags turn on and off in the options."

## 1. SCREEN DIAGS (the menu, saved with the options)

STATUS became **SCREEN DIAGS < OFF / ON / FULL >**. ON is V05's line at the picture's foot (lines 216-223); FULL adds a
second line above it (lines 207-214), in both picture kinds (runs: `rle_text` now keeps two lines' runs; 8-bit: two
text rows). The second line:

| | | Source |
|---|---|---|
| `FIT` | the core's fit (7-10) | register 6, the version |
| `G` | sprite columns drawn a second, thousands | **fit 10's register 10** (GA22's count, read each picture: 16 bits wrap inside a second) |
| `H` | of them from GA22's column cache, % | register 11 |
| `Q` | lines that ended before all their columns were drawn, a second (0 = every sprite drawn) | register 12 |
| `U` | the copy's nanoseconds a word (palette + picture words / the stopwatch): **the console's cart bus, measured** | WDT |
| `Y` | the copy's share of the second, % | WDT |
| `J` | pictures held 1 / 2 / 3+ blanks this second (one figure: even motion) | `flip()` |
| `A1` / `A2` | SMOOTH AUTO's choice | |
| `R` | sound effects read from the cart since the start (the slave on the cart bus with the copy) | `sfx.c` |

ares (the model answers 0 for registers 10-12: the replay has no GA22): R-Type Leo `FIT10 G0 H0 Q0 U610 Y73 J38/11/0
R1`; Gun Force II (8-bit pictures, copies of 19-20 ms) `FIT10 G0 H0 Q0 U555 Y60 J0/30/0 R9`.

## 2. Fit 10's registers 10-12

GA22's counts (`st_cols`, `st_hits`, and a new `st_short`: a line ended with its scanner unfinished or a column in
flight - docs/11 found `st_drop` blind to the unscanned ones) leave GA22 as `dg_*` ports (`ga22_cart_patch.py`), through
`m92.sv` (`m92_cart_patch.py`) and `m92_cart_top.sv` into `m92_window.sv`. Bench (`tb_cart`, R-Type Leo, 1,000 frames of
play, the registers read through the window every 300 frames as the 32X does): frame 750 read 49,390 / 284 / 0 = GA22's
counts at the read at frame 450; 997 pictures read back, 0 wrong; 0 lines short. The fit 10 kit
(`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit10\build_m92_fit10.bat`) has the cache (docs/11) and these.

**Fit 10 on the owner's Quartus (28 Nov 23:03): failed, 22,746 logic elements (148 %)** - the cache's tag RAM (256 x
15) became 3,840 flip-flops and their multiplexers (GA22: 4,127 registers, was 361); its data RAM had become block RAM.
**Fit 10b**: tag and data in one RAM, 256 x 79, `ramstyle = "M9K"`, its write and its read in blocks of their own
(the bench: the same counts and registers as fit 10's, 997 pictures 0 wrong). **Built 23:07: 15,026 logic elements
(98 %), 424,192 memory bits, timing met (setup +3.981 ns at 40 MHz, hold +0.346 ns), rbf md5 `36ab15c1...`** - in both
`sd_v06` kits as `mega-pro.rbf`. (`fit10n`, without the cache, made for a failure: not needed.)

## 3. Performance: what was done, and what was weighed

Done:
1. **GA22's column cache** (fit 10, docs/11): the sprites at MiSTer's count on any line.
2. **The palette copy only as far as the colours used** (`(ncol + 8) >> 3` blocks of 8 words, not 32): up to 248 words a
   picture fewer over the cart bus.
3. **SMOOTH < OFF / ON / AUTO >**: AUTO holds each picture two blanks while a copy of the last second took 17 ms or more
   (some pictures one blank, some two: the motion jerks), one blank again after two seconds of copies under 14 ms. OFF
   stays the default (the owner's choice on the console: `J` shows the effect).
4. **The diagnostics above**: `U` gives the console's own cart speed, which every further step depends on (ares:
   555-610 ns a word).

Weighed, not done:
- **DMA for the copy** (the master's DMAC channel 0, cart to frame buffer): the copy is the cart bus's speed; a DMA reads
  the same bus, no faster, and the master has nothing else to do meanwhile.
- **The slave copying half**: both SH2s share the one cart bus.
- **Only the lines that changed**: both games scroll every frame - nearly every line changes.
- **Fewer words a picture**: the writer already chooses runs or 8-bit by size (docs/07); the 32X has no smaller mode.
- **PSRAM page reads** (a sprite column's second word in a page, faster than 175 ns): the chips' page timing is not
  known; a console probe first (Gate of Thunder measured 160 ns for a plain read).

## 4. ares

`m92fx_board.h`: registers 10-12 answer 0 (`eb5ba6b` on the `m92` branch, pushed).

## The kits (`sd_v06`)

`R-Type_Leo_32X_MD+FX_V06.32X` (md5 `711b6509...`), `Gunforce2_32X_MD+FX_V06.32X` (`68d249e0...`), `README_V06.txt` (every
letter of both lines), the `.cue` and tracks, fit 10b's `mega-pro.rbf` (`36ab15c1...`; on fit 9 the FULL line shows `FIT9` without G H Q). A new name: a new save (V05's options start again at their defaults).
