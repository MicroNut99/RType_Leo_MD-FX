# 30 - fit 19: the dashes are late tile rows - reproduced against MiSTer's core, the rule back (30 Nov 2026)

The owner (14:33, two videos of the per-game cores, V15): "two new cores, same exact problem the shared core had. Do all
three cores have something in common...? I gave you the area where the horizontal lines occur."

## 1. The videos (14:25 Gun Force II on fit 18Lg, 14:28 R-Type Leo on fit 18Lr seed 3)

- Both boot; R-Type Leo's self test passes (RAM TEST OK) on its own core.
- **R-Type Leo, the demo's tree trunk (35.1-35.3 s)**: dashes on the trunk, one line tall, 4-8 pixels, another place each
  frame (the trunk is the foreground tile layer; the dash shows another piece of the trunk or the layer behind).
- **Gun Force II, the title (30.5-34 s, a still picture: each frame against the median)**: dashes on 73 of 105 frames, x
  71-137, lines 5-56 - inside the owner's outline (x 54-161, the top two-thirds).

## 2. Reproduced: fit 10b's logic against MiSTer's core

`tb_cart` (fit 10b's logic, the console reading every picture) and `tb` (MiSTer's core alone), R-Type Leo from power-on
without input, every frame written; the demo starts at frame 1,420. Frames 1,425-1,837, each cart frame against MiSTer's
(the best of 0 / +1 / +2 frames):

| Logic | Frames that differ | Pixels | GA23 tile rows late (1,900 frames) |
|---|---|---|---|
| fit 10b (= fits 18r / 18g / 18L) | **325 of 413** | 9,964 | layer 0: 12, layer 1: 2,504, layer 2: 23,667 |
| **fit 19 (+ the tile-row rule)** | **0** | 0 | 0 / 0 / 2 (1,850 frames) |

The differences are short horizontal runs on the tile layers (frame 1,772: two on the trunk beside GAME OVER). docs/23's
finding, now seen against the reference in the scene the owner filmed. Earlier checks missed it: "0 wrong through the
window" compares the window with the core's own picture; cart against cart compares the fault with itself; docs/26's
check against MiSTer stopped at frame 1,500, every 10th frame.

**What the three cores share**: fit 10b's `m92_psram.sv`, where a CPU ROM read that waited 48 clocks goes ahead of a tile
row. Fits 16 and 17 had the rule against it (never ahead of a pending tile row); fit 17 failed R-Type Leo's RAM test for
its other change (the SRAM write gap), and docs/28 went back to fit 10b - the rule went out with it. That was the mistake.
The owner's fit 17 video of Gun Force II (29 Nov 20:42) agrees: its title has 1 dash on lines 19-56 in 36 frames; today's
core 33 in 36 (lines 8-16 have them in both: not yet compared with MiSTer's title).

## 3. Fit 19

Fit 18's per-game cores (`M92_GAME_BOARD`, versions 0x0121 R-Type Leo / 0x0122 Gun Force II) + the rule in
`m92_psram.sv` (fit 16's line). `m92_sram.sv`, the writer, the window, the mapper: fit 10b's, byte for byte (docs/28's rule
kept: nothing on the SRAM's write path). Gun Force II, 1,150 frames from power-on: 0 late rows, 1,057 pictures 0 wrong.

The kit: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit19\` - `build_m92_fit19r.bat`,
`build_m92_fit19g.bat` (five seeds each, fit 10b's SRAM-side register places, each seed's pin report).

## 4. Fit 19 built (15:20-15:36), five seeds a game; the pins (slow model)

| Seed | R-Type Leo: A read / WE past the address | Gun Force II |
|---|---|---|
| 1 | **28.9 / 2.0** (rbf b7ec1f6d) | 29.4 / 2.9 |
| 2 | 31.4 / 2.4 | **29.9 / 1.9** (rbf 981766ed) |
| 3 | 30.1 / 1.3 | 32.6 / 1.5 |
| 4 | 31.6 / 0.7 | 28.2 / 3.6 |
| 5 | 31.6 / 3.8 | 30.1 / 0.0 |

For reference: fit 10b 28.1 / 1.6; the cores the console ran on 30 Nov, both booting, R-Type Leo's RAM test OK: fit 18Lr seed
3 27.5 / 2.1, fit 18Lg 28.7 / 1.5; fit 17 seed 3 (Gun Force II booted and played on it) 29.1 / 2.2. The choice keeps both
figures inside what has run: R-Type Leo seed 1, Gun Force II seed 2 (seed 4 reads faster but its write enable is 3.6 ns
past the address, more than anything that has run). Timing met on both (worst slack +0.11 ns).

Kits: `RType_Leo_MD-FX\sd_v15_fit19r` (V15, CORE 0121), `GunForce2\sd_v15_fit19g` (V15, CORE 0122).

## 5. Gun Force II's title against MiSTer's core (fit 19's logic, 1,500 frames from power-on)

- Frames 700-1,494 (the self test, the pit, the logo rising, the still title from ~1,420): **no frame of fit 19's differs
  from MiSTer's by dashes**; 30 frames differ as whole pictures (the logo's movement a frame apart: timing). 0 late rows.
- MiSTer's still title is still: 122 of the last frames equal the next one. So the dashes the console shows on the
  title's lines 8-16 (x 71-104) - on today's core and on fit 17's video alike - are **not the game's animation and not
  the late tile rows**: the bench does not draw them. A second fault, the console's only, open. (Fit 10b's logic on the
  pit screen: 46,351 rows flagged late in 1,150 frames, yet its pictures there equal MiSTer's - a late row is not always a
  wrong pixel; R-Type Leo's demo is where it shows.)
- Next: the still title on fit 19 on the console, measured the same way (each frame against the median), says what is left.

## 6. Fit 19 on the console (the owner, 15:55-16:00, three videos)

- **R-Type Leo, fit 19r seed 1 (CORE 0121)**: boots, RAM TEST OK, the title, the demo, BEST PILOTS, the second demo. **The
  trunk's dashes are gone**: 16 frames running of the trunk (34.6-35.1 s) clean, where the 14:28 video (fit 18Lr) had dashes in
  most. The status line shows Z 4-9: V15's second read of the line table did put words right (docs/28's stale table words are
  real on the console).
- **Gun Force II, fit 19g seed 2 (CORE 0122): broken** - two starts. Self test OK; the pit shows for a few seconds (first
  start) or one frame (second), then **the background is a flat green** for good (the logo and the text still drawn; the next
  screen green too). The bench's fit 19 title equals MiSTer's (section 5): this is the build on the console, not the logic.
  Its PSRAM chip 1 pins are the slowest of the seeds looked at (address 17.3 ns, OE 16.5; fit 18Lg, which draws the pit:
  16.6 / 14.6) - the tile data reading as nothing would give exactly a flat backdrop. Inferred, not proven. **A seed is now
  chosen by its PSRAM pins as well as its SRAM pins.**
- Gun Force II's kit `sd_v15_fit19g` now holds seed 1 (rbf 072620a4: SRAM 29.4 / 2.9, PSRAM 1 address 16.2, OE 14.9); seed
  2's core is in `GunForce2\_to_delete`. `sd_v15_fit18g` (no rule, draws the pit, has the dashes) stays as the fallback.
