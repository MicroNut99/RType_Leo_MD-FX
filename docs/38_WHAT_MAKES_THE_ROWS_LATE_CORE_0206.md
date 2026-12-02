# 38 - what makes the rows late: the 32X's lock read takes a PSRAM chip; core 0x0206 (2 Dec 2026)

The owner, 1 Dec 23:25, with V17 + core 0x0205's video: "the problem isnt as bad on the first level. its still there. but
it persists across all levels. same thing."

## 1. Core 0x0205 on the console (the video, `full.py` + `classify.py` against MiSTer's frames, offset 334)

| demo | late rows, core 0x0204 | core 0x0205 |
|---|---|---|
| Area 1 | 42 | 6 |
| Area 2 | 104 | 9 |
| Area 3 | 294 | 25 |
| Area 4 | 273 | 2 |
| **areas 1-4** | **713** | **42** |
| Areas 5-6 (MiSTer's frames 10,600-17,700 since 2 Dec, `M92_SND_DELAY`) | 218 | the 0x0205 video ends in area 5's start: 0 in its 101 pictures |

The ones left are in the same place: x 60-180, lines 10-100 (areas 5-6 with core 0x0204: x 47-159, lines 6-169, half of
them above line 42). Two tiles ahead cut them by 94 %; it did not remove what
makes a row late.

## 2. What makes a row late

The bench never had a row late in play (docs/35: waits up to 34-42 clocks of the 48), the console has several a second.
The only thing the console has that the bench did not: **the mapper's reads of the PSRAM**. `map_m92.sv` gives a chip to
krikzz's mapper whenever the 68000 or an SH2 reads the cart outside the window (`sys1 = rom1.oe & !ours`): the chip's
pins are the mapper's for as long as the read lasts and the core's word on them is read again after. A tile row is one
word in each chip, so a chip taken is every tile row waiting.

`m92_window.sv`'s `ours` covered three zones of bank 26 (the picture, registers + 0x40000-0x400FF, the sound log). The
program's other reads of bank 26 - **the lock (+ 0x40100 + 2 x buffer), once a picture**, the pads (+ 0x60000 /
0x70000, when a pad changes), the poke port, pause / run / reset - were outside them: each one a read of PSRAM chip 1
through the mapper. The lock is read just after the core publishes a frame, at the same point of every frame: the start
of the next frame's picture, lines 10-100. That is the place.

The status line's `G` (words the mapper interrupted: 50-100 a second in play, V17) counts some of them; it does not
follow the dashes second by second (`ocr.py`: the status line read off both videos), because a steal that finds the chip
idle is not counted and a late row shows only on an edge of the picture.

## 3. The bench with the mapper's reads (`tb_cart` `TB_MAPSTEAL=1`)

A console read with CE and OE, not the window's (`ours`), outside bank 31: PSRAM chip 1 (banks 16-30) or 0 (0-15) given
to the mapper for the read's length (`TB_CON_T`, 24 clocks). Attract mode from power-on, 2,000 frames:

| core logic | mapper reads | tile rows asked again before the last came (MiSTer's late) | the longest wait |
|---|---|---|---|
| 0x0204 (MiSTer's GA23) | 3,859 | 1,539 in 1,124 frames | 72 clocks |
| 0x0205 (two tiles ahead) | 3,859 | waits of 63+ clocks: 134 | 132 clocks |
| **0x0206** | **0** | **0** | **40 clocks** |

Without `TB_MAPSTEAL` 0x0204's logic had 7 in 11,800 frames (docs/37's run). The late rows by line follow the reads by line (the bench locks
as soon as the front changes: its lines 0-7 and 56-63; the console's poll loop locks a few milliseconds later).

## 4. Core 0x0206

`m92_window.sv`: `ours = armed && w26` - every read of bank 26 is the window's and never reaches the PSRAM (the core's
data in chip 1 ends in bank 22; nothing reads the PSRAM through bank 26). `M92_WINDOW_ZONES_ONLY` builds the old decode.
Everything else is core 0x0205's. Kit `fpga\core0206` on the owner's PC (`build_m92_core0206r.bat`, version 0x0206, three
seeds), program V17 unchanged.

Left on the cart, in play only: the effects not copied to SDRAM (4 % of the sends, docs/08) are read from banks 9-14 by
the master (chip 0) between two copies. The demos play none (`E0`). If dashes show in play while such an effect sounds,
those reads go into the core's blank next.

### Core 0x0206 built (2 Dec 00:55-01:09): three seeds, 14,661-14,723 logic elements (95-96 %), 6,098 registers

| seed | setup slack | SRAM address out max / min | WE (fall) max / min | write: before WE / after WE | read of 50 ns |
|---|---|---|---|---|---|
| **1** | **+1.62** | 11.8 / 5.6 | 8.2 / 6.3 | 7.0 / 9.9 ns | 30.3 ns |
| 2 | +3.43 | 15.7 / 6.0 | 9.3 / 7.7 | 4.5 / 9.2 ns | 36.7 ns |
| 3 | **-2.66 (fails)** | 14.3 / 6.1 | 9.5 / 7.9 | 6.6 / 9.3 ns | 34.0 ns |

Seed 1 in kit **`sd_v17_core0206`** (rbf `cc66362d...`, CORE 0206, program V17): both write margins 7 ns or more, the
shortest read. (PSRAM address out 15.9 / 16.6 ns, against a 175 ns read.)
