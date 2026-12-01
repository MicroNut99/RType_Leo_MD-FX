# 35 - the dashes: console only; core 0x0203 measures the PSRAM's read on the console (30 Nov 2026)

The owner, 30 Nov 20:19, on core 0x0201's video (19:55): "THERE ARE DASHES" - and 20:49, with two marked pictures: the
left middle of the picture, the top two thirds; "basically the same spot on the screen in all levels".

## 1. Found in the video, against MiSTer's core

docs/34 section 6 was wrong: its search looked for a line unlike the video frames before and after it, and the 32X shows
each picture for two frames, so a dash is in two frames running and was never seen. This time each picture of the video
(29-39 s, the first demo) was matched with MiSTer's own frame (`tb`, frames 1,400-2,000: the best of 600, sampled at each
game pixel's centre - the capture's grid is x 322 + 4.1 x, y 39.5 + 4.5 y): 0.1-0.5 % of a picture's pixels differ by the
capture alone. The dashes stand out on the big sun: lines 86-100, x 100-160 (36.3, 38.2, 38.4, 39.0 s), 5-14 pixels on
one line where the sun is missing and the sky behind it shows. Inside the owner's area.

## 2. The bench draws the same scene right

`tb_cart` with core 0x0201's logic (the console's SRAM model, the console reading every picture through the window),
frames 1,400-2,000: **every frame equal to MiSTer's, pixel for pixel** (596 of 596), 0 SRAM write violations, the tile
rows in time (2 late, both in the boot screens). So the core's logic does not make the dashes; the cart's hardware does.
Every core since fit 4 has them in the same place, whatever its SRAM controller (fit 19's 25 ns reads, core 0x0201's
50 ns); what all of them share unchanged is `m92_psram.sv`: a PSRAM word taken 7 clocks (175 ns) after its address.

The pattern fits a PSRAM word taken before it settled: a tile row comes back as other data (here: transparent, so the
layer behind shows) on one line. Where the PSRAM is busiest - the tiles of three layers, the sprites of the next line,
the CPU - is a fixed part of each line, which would put the fault in the same place on every screen. Inferred, not proven.

## 3. A later PSRAM read does not fit

Tried first in the bench: the word taken at 200 ns (`M92_PS_LAT=8`, one clock more a read). GA23's third layer then waits
up to 55 clocks for a tile row where it has 48: **483,089 tile rows late in 2,000 frames, 588 of 596 demo frames unlike
MiSTer's**. The PSRAM has no clock to spare at 40 MHz (the longest wait at 175 ns: 41 of 48). Not built.

## 4. Core 0x0203: core 0x0201, and the console counts how the PSRAM's words settle

- `m92_psram.sv`: each word is also sampled a clock before it is taken (150 ns; taken at 175 as before). A read whose two
  samples differ is counted - all reads, and the tile rows' alone -, and the mapper's steals of a chip. Nothing else
  changes: the same drawing, the same timing (bench: the first 120 frames equal to core 0x0201's).
- The window's registers 10-12 carry the three counts (GA22's column counts are no longer shown).
- The program **V16**: the status line ends in **`T<n>`**, tile row words a second that were still changing between 150
  and 175 ns; `G<n>` if the mapper took a chip. SCREEN DIAGS FULL: `N` all reads, `T`, `G`.

What T says on the console decides the next step. T well above 0: the PSRAM's words come late on the cart, 175 ns is
marginal, and the cure is a PSRAM read with more time that still fits the 48 clocks. T 0 with the dashes still there:
the PSRAM is settled in time and is not the cause, and the next suspect is measured the same way. G above 0: something
reads the cart while the core runs, and a stolen chip makes tile rows late.

### Built (30 Nov 22:12-22:18): three seeds, 15,083-15,085 logic elements (98 %), timing met (+3.7 to +4.3 ns)

| seed | SRAM address out max / min | WE (fall) max / min | PSRAM 0 address out / data setup | PSRAM 1 address out / data setup |
|---|---|---|---|---|
| **1** | 13.5 / 5.4 | 9.6 / 8.0 | 16.6 / 12.1 | 14.8 / 13.2 |
| 2 | 12.0 / 5.6 | 9.0 / 7.6 | 18.2 / 13.2 | 15.0 / 15.5 |
| 3 | 12.1 / 5.4 | 9.3 / 7.2 | 16.7 / 15.3 | 15.8 / 15.6 |

The second sample of each PSRAM word costs its data pins 4-8 ns of setup (core 0x0201 seed 3: 8.0 / 7.0): the time
left for the chip is ~4 ns shorter than on core 0x0201. Seed 1 has the most (175 - 16.6 - 13.2 = 145 ns at worst). Kit
**`sd_v16_core0203`**: V16 + seed 1 (rbf `5bd85d2e...`, CORE 0203).
