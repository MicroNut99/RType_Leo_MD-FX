# 35 - the dashes: console only; core 0x0203 reads the PSRAM later and measures it (30 Nov 2026)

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

## 3. Core 0x0203: the read at 200 ns, and the console counts what 175 ns would have read

- `m92_psram.sv`: `PS_LAT` from the kit's macro `M92_PS_LAT` (8 here: 200 ns). Each word is also sampled one clock
  earlier (175 ns, the old moment); a read whose two samples differ is counted - all reads, and the tile rows' alone - as
  are the mapper's steals of a chip.
- The window's registers 10-12 carry the three counts (GA22's column counts are no longer shown).
- The program **V16**: the status line ends in **`T<n>`** - tile row words a second that were not settled at 175 ns
  (they were what made a dash before; now they are read right). `G<n>` if the mapper took a chip. SCREEN DIAGS FULL:
  `N` all reads, `T`, `G`.

What the console's T says decides the next step: T above 0 - the PSRAM was too slow at 175 ns, and 200 ns is the cure
(no dashes); T 0 and dashes still there - the PSRAM is not the cause, and the next suspect is measured the same way.
