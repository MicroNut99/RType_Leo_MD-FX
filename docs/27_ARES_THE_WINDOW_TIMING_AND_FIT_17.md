# 27 - ares: the window's SH2 timing from the console, fit 17's model and recordings (29 Nov 2026)

The owner: "make sure to send the timing results to ares for integration. SH2 timing is important." Then "update
ARES with your core". Both are in ares_android `main` (`900ed9e`, pushed; branch `m92` the same). `tools/ares_m92.patch`
is the branch's own commits.

## 1. What the console measured

The SCREEN DIAGS line in the owner's videos (fit 10b, V12/V13; every frame read for docs/18-19) gives the master
SH2's picture copy from the window (`C`, the middle figure):

| Game | Console | ares `console` timing before | Per 16-bit word: console / ares |
|---|---|---|---|
| Gunforce2, the pit screen (B35: 35,000 words) | **29 ms** | 21 ms | 830 / 600 ns |
| R-Type Leo, Area 1 (W28 on the console, W24 in the replay) | **24 ms** | 15 ms | 857 / 625 ns |

The window answers ~230 ns a word slower on the console than ares' plain cart timing assumes, in both games, the same
amount. That matches the hardware: the window fills its two 8-word lines from the SRAM between the core's own accesses.

## 2. What ares now does

- **A board hook, `sh2Window(address)`** (`board.hpp`): true for an SH2 read that a cart core's window answers. The
  EverDrive PRO's `m92` model returns true for bank 26 below + 0x40000 (the picture) while the core runs.
- **A timing key, `win`** (`M32X::Timing::winRead`, x16 clocks): added to each such read, its hold too; `stats.winRead`
  counts them. `ARES_32X_TIMING=console` has `win=4.7`. With it: **Gunforce2 29 ms (console 29), R-Type Leo 21 ms for
  24,000 words (console's rate: 20.6)**; R-Type's pictures a second drop to 30 as on the console (a copy over 16.7 ms).
- **`ARES_32X_TIMING=everdrive`** (on main from the Super Turrican 2 MD+FX port, fitted to that console's own window)
  gives these two games **30 / 21 ms with no `win`** (tried: `win` 0.8 gave 32 / 22, 3.1 gave 36 / 25). So it already
  models the EverDrive's FPGA window; **use `everdrive` for these carts**. `win` stays in `console` only.

## 3. Fit 17 in ares

- `M92_FIT=16|17` (versions 0x0109 / 0x010A); **17 is the default**. The fits change the core inside, so in the replay
  only the version changes; their effect comes in through the recording.
- **New recordings from fit 17's RTL** (`fpga/sim` built from this repository's `fpga/rtl` + `fpga/mapper`, `tb_cart`
  with `TB_DUMP`; work folder `m92w/rec17/`, not committed):
  - R-Type Leo, `TB_PLAY=1`, 1,800 frames (1,799 pictures): 0 SRAM back-to-back writes, 0 ROM answers wrong,
    tile rows late: layer 2 twice (frames 328 and 356), layers 0 / 1 none.
  - Gunforce2, `TB_PLAY=2 TB_CONSOLE=1 TB_DUMP_FROM=1500`, 2,500 frames (1,000 pictures dumped): 0 back-to-back writes,
    0 late tile rows, 2,111 pictures through the window 0 wrong.
- Both replayed in ares with the V13 carts: no traps, the pictures right as far as seen. `console`: R-Type C 21 W24 P30,
  Gunforce2 C 29 B35 P30. `everdrive`: R-Type C 21, Gunforce2 C 30 P29.

The replay proves the 32X program and its timing, never the core: a green ares run is not a console pass.

## 4. Fit 17 built (the owner's Quartus, 29 Nov 18:59), four seeds; the pins (slow model)

| Build | A read (address out + 10 + data setup) | WE rises after the address starts to move |
|---|---|---|
| fit 10b (boots every time) | 28.1 ns | 1.4 ns |
| **fit 17 seed 3** | **28.9** | **2.0** |
| fit 17 seed 1 | 31.9 | 1.9 |
| fit 17 seed 4 | 31.5 | 2.7 |
| fit 17 seed 2 | 33.2 | 1.4 |

Seed 3 (15,068 logic elements, rbf md5 `88966cac...`) is the closest to fit 10b. Kits **`sd_v13_fit17`** in both game
folders (`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\sd_v13_fit17\`,
`S:\KoboPort\sega-toolchain-12.1\sega\GunForce2\sd_v13_fit17\`): V13's program, seed 3's core.
