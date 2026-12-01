# 30 - fit 19: the dashes are late tile rows - reproduced against MiSTer's core, the rule back (30 Nov 2026)

The owner (14:33, a video of fit 18's core, V15): "same exact problem the shared core had. Do the cores have something
in common...? I gave you the area where the horizontal lines occur."

## 1. The video (14:28, R-Type Leo on fit 18Lr seed 3)

- It boots; the self test passes (RAM TEST OK) on its own core.
- **R-Type Leo, the demo's tree trunk (35.1-35.3 s)**: dashes on the trunk, one line tall, 4-8 pixels, another place each
  frame (the trunk is the foreground tile layer; the dash shows another piece of the trunk or the layer behind).

## 2. Reproduced: fit 10b's logic against MiSTer's core

`tb_cart` (fit 10b's logic, the console reading every picture) and `tb` (MiSTer's core alone), R-Type Leo from power-on
without input, every frame written; the demo starts at frame 1,420. Frames 1,425-1,837, each cart frame against MiSTer's
(the best of 0 / +1 / +2 frames):

| Logic | Frames that differ | Pixels | GA23 tile rows late (1,900 frames) |
|---|---|---|---|
| fit 10b (= fits 18r / 18L) | **325 of 413** | 9,964 | layer 0: 12, layer 1: 2,504, layer 2: 23,667 |
| **fit 19 (+ the tile-row rule)** | **0** | 0 | 0 / 0 / 2 (1,850 frames) |

The differences are short horizontal runs on the tile layers (frame 1,772: two on the trunk beside GAME OVER). docs/23's
finding, now seen against the reference in the scene the owner filmed. Earlier checks missed it: "0 wrong through the
window" compares the window with the core's own picture; cart against cart compares the fault with itself; docs/26's
check against MiSTer stopped at frame 1,500, every 10th frame.

**What the cores share**: fit 10b's `m92_psram.sv`, where a CPU ROM read that waited 48 clocks goes ahead of a tile
row. Fits 16 and 17 had the rule against it (never ahead of a pending tile row); fit 17 failed R-Type Leo's RAM test for
its other change (the SRAM write gap), and docs/28 went back to fit 10b - the rule went out with it. That was the mistake.

## 3. Fit 19

Fit 18's core (`M92_GAME_BOARD`, version 0x0121) + the rule in
`m92_psram.sv` (fit 16's line). `m92_sram.sv`, the writer, the window, the mapper: fit 10b's, byte for byte (docs/28's rule
kept: nothing on the SRAM's write path).

The kit: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit19\` - `build_m92_fit19r.bat`
(five seeds, fit 10b's SRAM-side register places, each seed's pin report).

## 4. Fit 19 built (15:20-15:36), five seeds; the pins (slow model)

| Seed | A read / WE past the address |
|---|---|
| 1 | **28.9 / 2.0** (rbf b7ec1f6d) |
| 2 | 31.4 / 2.4 |
| 3 | 30.1 / 1.3 |
| 4 | 31.6 / 0.7 |
| 5 | 31.6 / 3.8 |

For reference: fit 10b 28.1 / 1.6; fit 18Lr seed 3 (booted on 30 Nov, RAM test OK) 27.5 / 2.1. Seed 1 keeps both figures
inside what has run. Timing met (worst slack +0.11 ns).

Kit: `RType_Leo_MD-FX\sd_v15_fit19r` (V15, CORE 0121).

## 5. Fit 19 on the console (the owner, 16:00)

- **R-Type Leo, fit 19r seed 1 (CORE 0121)**: boots, RAM TEST OK, the title, the demo, BEST PILOTS, the second demo. **The
  trunk's dashes are gone**: 16 frames running of the trunk (34.6-35.1 s) clean, where the 14:28 video (fit 18Lr) had dashes in
  most. The status line shows Z 4-9: V15's second read of the line table did put words right (docs/28's stale table words are
  real on the console).
