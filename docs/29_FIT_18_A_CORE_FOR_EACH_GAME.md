# 29 - fit 18: a core for each game (29 Nov 2026)

The owner: "I think we need separate cores for each of these games. Create a new core just for each game."

## What a game's core is

Fit 10b's sources exactly - the SRAM, PSRAM, writer and window logic untouched (docs/28: every core that changed the
SRAM's write path failed the RAM test on the console) - with two Quartus macros (`VERILOG_MACRO` in the project):

| Core | `M92_GAME_BOARD` | `M92_VERSION` (window register 6) |
|---|---|---|
| fit 18r, R-Type Leo | 0 (the board byte the 68000 writes: MiSTer's .mra) | 0x0111 |
| fit 18g, Gun Force II | 6 (bank mask 6) | 0x0112 |

`m92_cart_top.sv`: with `M92_GAME_BOARD` the M92 core's `board_cfg` is that constant (the board's choices - the bank
mask, the kick harness, the alternative map - fixed at synthesis) instead of the load port's byte; without it, fit 10b.
`m92_window.sv`: with `M92_VERSION` register 6 answers it; without, 0x0103. The program (V15) takes 0x0103 and up as fit 10.

## The bench (`tb_cart`, from power-on, 900 frames, the console reading every picture through the window)

| | Pictures (hash of every frame) | Window pictures checked | Sound log |
|---|---|---|---|
| R-Type Leo, fit 10b / fit 18r | equal, all 900 frames | 897 / 897, 0 wrong | equal |
| Gun Force II, fit 10b / fit 18g | equal, all 900 frames | 865 / 865, 0 wrong | equal |

`build.sh` takes `VDEFS` (Verilator defines: `+define+M92_GAME_BOARD=9'h006 +define+M92_VERSION=16'h0112`).

## The fit

`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit18\`: the kit is fit 10b's (its `.qsf` the same but the two
macros and the seed; `top.sv`, `m92.sdc`, the mapper and every library file but the two above byte-equal to `fit10b`'s).
`build_m92_fit18r.bat` (R-Type Leo, seeds 1-4), `build_m92_fit18g.bat` (Gun Force II, seeds 1-4); `build_m92_fit18.bat`
both in turn. Each seed's pin report (`io.txt`): the seed closest to fit 10b's SRAM timing (a read 28.1 ns, the write
enable 1.4 ns past the address) goes into that game's kit.
