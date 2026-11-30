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

## Fit 18 built (21:27-21:45): the pins, against fit 10b

| Build | A read (address out + 10 + data setup) | WE rises after the address starts to move |
|---|---|---|
| fit 10b | 28.1 ns | 1.4 ns |
| fit 18r seed 1 / 2 / 3 / 4 | 32.0 / 31.8 / 30.6 / 33.4 | 1.7 / 1.4 / 1.5 / 1.8 |
| fit 18g seed 1 | 33.0 | 1.6 |

Every `.rbf` differs (from each other and from fit 10b's); every one places the SRAM's pin paths worse than fit 10b - fit
10b's placement was the lucky one, not its logic. None shipped. Gun Force II's seeds 2-4 were stopped part way.

## Fit 18L: the SRAM's registers where fit 10b has them

`fpga/fit18/sram_locs.tcl` (quartus_sta, in fit 10b's built project): every register on an SRAM pin's fan-in or fan-out
and its place (`set_location_assignment`). `build_m92_fit18L.bat` (owner's PC, `fpga\fit18L\`) adds those places to fit
18's R-Type Leo and Gun Force II projects, builds both, and writes the pin reports of both and of fit 10b with the same
`io.tcl`.

ares (same evening, the owner: "fix the broken merges so it can be compiled"): the Windows workflow had failed on every
push since the merges after v1.15 - Sapphire's `sapphire-huchost.hpp` (`dlfcn.h`) and the `mmx` child process (fork,
pipes) are POSIX. Fixed on main (`f2e151a`): LoadLibrary / GetProcAddress on Windows, the mmx SNES Linux-only. Windows
and Android builds green.

## Fit 18L built (22:17-22:22; the first run's list was empty - the script's port names, fixed)

`sram_locs.qsf`: 39 SRAM ports, 376 keepers on their paths, 51 registers placed (krikzz's `pi_io` / `sys_cfg` and the
mapper's registers, `m92_sram`'s `sram_we_n` and `sram_be_n`; the rest of the keepers are the MD bus's pins).

| Build | A read | WE rises after the address moves |
|---|---|---|
| fit 10b (its own report, the same `io.tcl`) | 28.1 ns | 1.6 ns |
| **fit 18Lg, Gun Force II** (rbf 521ba043) | **28.7** | **1.5** |
| fit 18Lr, R-Type Leo | 31.9 | 3.1 |

Gun Force II's core is the closest to fit 10b of any build since: kit `GunForce2\sd_v15_fit18g` (V15 + fit 18Lg), beside
`sd_v15` (V15 + fit 10b). R-Type Leo's is not shipped; `build_m92_fit18Lr_seeds.bat` builds it with the same places and
seeds 2-5.

## R-Type Leo's core, seeds 2-5 with the same places (23:41)

| Seed | A read | WE rises after the address moves | rbf |
|---|---|---|---|
| 2 | 32.7 | 3.7 | 95876e09 |
| **3** | **27.5** | **2.1** | **9b19d73e** |
| 4 | 29.6 | 1.2 | e1212cfe |
| 5 | 30.1 | 0.6 | 1da0b8b7 |

Seed 3: the fastest read of any build (fit 10b 28.1), its write 0.5 ns later than fit 10b's. Kit
`RType_Leo_MD-FX\sd_v15_fit18r` (V15 + seed 3, version 0x0111). The owner tests the new cores only: `sd_v15_fit18r`,
`GunForce2\sd_v15_fit18g`.
