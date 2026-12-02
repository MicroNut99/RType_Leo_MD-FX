# 37 - the lines: a tile row late, drawn 8 pixels right; core 0x0205 asks two tiles ahead (1 Dec 2026)

The owner, 1 Dec 21:09, with V17 + core 0x0204's video (60 frames a second, 5 min): "The horizontal lines are still
there. I dont understand why you cannot see them. Every single version is an attempt to get rid of them. 1. Can you not
see them? 2. ... Tell me why and what is the problem?"

## 1. What V17 + core 0x0204 fixed (the same video)

- **The hang**: the attract runs through all six areas' demos and back to the title (docs/36's sound answer).
- **30 pictures a second in play**: `P29-30`, `C0+22..27+0`, `Q0+0 R1` - the 9 ms after the copy are gone (the status
  runs are made with a table: docs/36).
- **The lines are not fixed** - more of them than with core 0x0203 (vs2.py: lines 66-85 of demo 1's sun, x 80-160, in
  most pictures from 0:35 to 0:42).

## 2. What the lines are, measured

Each picture of the video (25-45 s) matched with MiSTer's frame (offset 323 frames); a line standing out from the lines
above and below in the video but not in MiSTer's (`vs2.py`). Then, for each such line, the video's pixels against
MiSTer's same line moved sideways: **at a shift of +7 to +9 pixels they match exactly** (0 pixels off, 2,320 lines 73 and
79, 2,184 line 74, 2,209, 2,233, 2,218 ...). The dash is a stretch of layer 2 drawn one tile (8 pixels) to the right.

That is how MiSTer's GA23 shows a late tile row: a layer asks for a tile's row at a load and its shifter takes the row
register at the next load, 8 pixels (48 clocks) later, whatever is in it (`ga23_layer.sv`, `.row(sdr_data)`). A row not
back by then leaves the previous tile's row there: drawn again, 8 pixels on. On the sun's diagonal edge that is a dark
streak into the sun; on a plain area nothing shows.

On the cart the rows come from the PSRAM, which also serves the CPU, the sprites and the mapper's steals of a chip. The
bench never has one late in play; the console does - its status line counts the mapper's steals in play (`G` 10-99 a
second in this video; none with V16 + 0x0203, which had fewer lines). Every core from fit 4 on kept MiSTer's 48 clocks.

## 3. Core 0x0205: the row asked for two tiles ahead

`fpga/ga23_cart_patch.py` (the cart's copies of `ga23_layer.sv` and `ga23_sdram.sv`, MiSTer's otherwise; `build.sh`
uses them for `CART2`, `NO_GA23_AHEAD=1` without):
- the layer reads the attribute of the next tile (x + 8; x - 8 flipped) and asks for its row at once; the row is kept in
  one of two slots by the request's number; the shifter takes the row asked for two loads before, the palette, priority,
  flip and offset a load later than MiSTer's. **A row has 96 clocks.** At most two rows asked and not come; a third
  load asks for nothing (its tile shows a stale row, as MiSTer's late one) - the numbers never slip.
- `ga23_sdram.sv`: a layer may have two rows waiting (MiSTer's kept one; a second request while the first waited was lost).

With every row in time the picture is MiSTer's: the same tile at the same load. One difference: a scroll written by the
CPU at the start of a line reaches the line's first tile a tile later - **2 pixels on line 224 (the HUD's top)** in some
frames (bench, 0-2,400 against core 0x0204: 1,659 of 1,800 demo frames equal to MiSTer's, the others these 2 pixels -
checked at 1,467, 1,477, 1,478).

**Rows made late on purpose** (`M92_BG_DELAY=40`: one row in 16, by its address, not started before it has waited 40
clocks; bench only), demo 1 frames 1,600-1,699 against MiSTer's:

| | pixels off a frame (mean / max) |
|---|---|
| MiSTer's GA23 (cores to 0x0204) | 5,724 / 6,071 - the dashes everywhere |
| core 0x0205's | 1,164 / 1,582 - a few left where a run of late rows passes 96 clocks |

The console's late rows are far fewer than one in 16; the console decides. Kit: `fpga\core0205`
(`build_m92_core0205r.bat`, version 0x0205), program V17 unchanged, `sd_v17_core0205` (its rbf after the build).

## 4. The whole video, every level (`full.py`, `classify.py` in the work folder)

Every new picture of the 5-minute video (17,920 frames) without a reference: a run of 4+ pixels on a line that matches
the lines above and below taken 8 pixels to the left and not as they are. Then, where MiSTer's frames exist (areas 1-4;
the offset 320-324 frames to 2:10, 572 after), each run against MiSTer's line: TRUE when the video differs from it and
equals it 8 pixels to the left.

| demo | late rows (TRUE runs) |
|---|---|
| Area 1 (sun) | 42 |
| Area 2 (jungle) | 104 |
| Area 3 (red sky) | 294 |
| Area 4 | 273 |

All of them in one place on the screen: x 60-180, lines 10-100 - the owner's "same area in every level". Areas 5-6
(after the old hang) wait for MiSTer's frames past frame 10,700 (`bref7`, `M92_SND_DELAY`, running).

### Core 0x0205 built (1 Dec 22:45-22:56): three seeds, 14,679-14,705 logic elements (95 %), 6,098 registers (+312: the slots)

| seed | setup slack | SRAM address out max / min | WE (fall) max / min | write: before WE / after WE | read of 50 ns |
|---|---|---|---|---|---|
| **1** | **+3.77** | 14.0 / 5.6 | 12.0 / 10.2 | 8.7 / 6.1 ns | 32.7 ns |
| 2 | +1.60 | 17.8 / 7.0 | 13.0 / 11.2 | 5.9 / 6.5 ns | 36.6 ns |
| 3 | +3.23 | 12.8 / 5.3 | 8.4 / 6.6 | 6.3 / 9.4 ns | 30.4 ns |

Seed 1 in kit **`sd_v17_core0205`** (rbf `eb6e1825...`, CORE 0205, program V17).
