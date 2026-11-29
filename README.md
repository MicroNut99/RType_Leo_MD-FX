# R-Type Leo 32X MD+FX

(Repository: RType_Leo_MD-FX; the game's name is the owner's, 28 Nov 2026.)

R-Type Leo (Irem, 1992, M92 arcade board) on a Mega Drive + 32X with the **Mega EverDrive PRO**: the arcade's V33 CPU
and video run on the cart's FPGA (MiSTer's M92 core, slimmed), the 32X shows the pictures, the music plays from the SD
card through **MD+**, the effects on the 32X. A cart game: no Sega CD.

The M92 core lives here (`fpga/`) and is shared with [GunForce 2 32X CD-FX](https://github.com/MicroNut99/GunForce232x_CD-FX).

| Round | What | Result |
|---|---|---|
| [docs/01](docs/01_PLAN.md), 28 Nov 2026 | the plan; the fit tests (IremM92_FX fit 1-3) | the slimmed M92 core fits the EP4CE15: 10,299 logic elements (67 %), 30 of 56 M9K, timing met at 40 MHz |
| [docs/02](docs/02_MUSIC.md), 28 Nov 2026 | the music as MD+ tracks (`tools/split_md.sh`) | 10 tracks + a `.cue` in the work folder's `music\mdplus\`; which command plays which: M0 |
| [docs/03](docs/03_M0_SOUND.md), 28 Nov 2026 | M0: the sound commands in MAME (`tools/m0/`) | 10 music commands, each matched to its track; 98 effects; the sound CPU answers 0x20 with 0x00 / 0x13 in turn |
| [docs/04](docs/04_M1_THE_BENCH_AND_THE_SRAM.md), 28 Nov 2026 | M1: the core on a Verilator bench (`fpga/sim`); its RAMs in the cart's SRAM (`fpga/rtl/m92_sram.sv`) | 1,000 frames of the attract mode equal to the core as MiSTer has it |
| [docs/05](docs/05_M1_THE_PSRAM_GA22_AND_FIT_4.md), 28 Nov 2026 | M1: the ROMs in the two PSRAM chips (`m92_psram.sv`), a GA22 that waits for them, the SRAM fixed for play; fit 4 | 728 frames of play equal to MiSTer's core; **fit 4: 11,343 LEs (74 %), 33 M9K, 40 MHz met (+3.4 ns)** |
| [docs/06](docs/06_M2_THE_WHOLE_CART_FIT_6.md), 28 Nov 2026 | M2: the whole cart - krikzz's map_ssf + the core, the picture writer, the window; fit 6 | **14,862 LEs (96 %), 45 M9K, timing met**; 1,497 pictures read back through the window, 0 wrong |
| [docs/07](docs/07_M3_THE_32X_PROGRAM_AND_THE_CART.md), 28 Nov 2026 | M3: the 32X program (`m92x/`), the cart's file (`tools/m92_cart.sh`), the core in ares as a replay of its RTL; the writer's packed mode (Gun Force II); fit 7 | ares (a replay of the RTL): R-Type Leo's title and Area 1 at 44-58 pictures a second (copy 15-17 ms), Gun Force II's at 30 (packed, 23 ms); MD+'s commands; no SH2 read of the cart's ROM. Gun Force II cut 687 -> 4 pictures (packed). **Fit 7: 15,007 LEs (97 %), 45 M9K, timing met**; kits `sd_v01` ready for the console |
| [docs/08](docs/08_V02_EFFECTS_MENU_PLAYER2_FIT_8.md), 28 Nov 2026 | V02: the sound effects (each recorded from MAME, `tools/sfx/`; the frequent ones in SDRAM), the menu (DIP switches, the stage select, MiSTer's cheats, autofire, restart), player 2, the names; fit 8 (pause, reset, pokes, peek, pad 2) | bench: pause, poke, reset right, 0 wrong pictures; ares: effects, menu, cheats, MD+ paused; kits `sd_v02`; **fit 8 built: 14,841 LEs (96 %), 51 M9K, timing met** |
| [docs/09](docs/09_V03_THE_PROBLEMS_WORKED.md), 28 Nov 2026 | V03: R-Type Leo's score line (fit 9: the picture's first line per game), 0x20 / 0x21 (effects off, the fade), Gun Force II's hums looped, MD+ resume, CONTINUE / DEMO SOUNDS, X Y Z, SMOOTH 30 | bench 0 wrong with the new first line; ares: loops, resume, SMOOTH 30 steady; kits `sd_v03`; **fit 9 built: 14,890 LEs (97 %), timing met** |
| [docs/10](docs/10_V04_THE_AUDIT.md), 28 Nov 2026 | V04: the audit of the program, the core's contract and the tools | 7 errors fixed (effects past 5.9 s wrapped; RESTART resumed the old song; cheats poked too seldom; Mode's double use; ...); kits `sd_v04` with fit 9 - **ready for the console** |
| [docs/11](docs/11_V05_SAVES_22KHZ_FIT_10.md), 28 Nov 2026 | V05: the save (options + MAME's high-score table in bank 31, the EverDrive's battery RAM on its SD card), R-Type Leo's effects at 22 kHz, GA22's column cache (fit 10), ares' game RAM | ares: saved / put back in both games; bench: R-Type Leo 68.6 % of columns from the cache, 204,463 more drawn (fit 9 drew ~7.8 % fewer than MiSTer, none of them visible in this play: the pictures equal MiSTer's in play with or without the cache); kits `sd_v05` |
| [docs/12](docs/12_V06_SCREEN_DIAGS_AND_PERFORMANCE.md), 28 Nov 2026 | V06: SCREEN DIAGS OFF / ON / FULL (a second line: fit, GA22's counts, the cart's ns a word, the copy's share, blanks a picture), SMOOTH AUTO, the palette copy by colours used; fit 10's registers 10-12 (GA22's counts) | bench: the registers = GA22's counts; ares: both lines in both games; kits `sd_v06`; **fit 10b built: 15,026 LEs (98 %), timing met** (fit 10: 148 %, the tags in flip-flops) |
| [docs/13](docs/13_V07_SONGS_LOOP.md), 28 Nov 2026 | V07: the songs loop from their loop point - each cut into an intro (once) and a loop (repeated), MD+'s own commands; loops found in the soundtrack files (`tools/music/`) | 4 + 4 songs (scores 0.87-0.98); ares: the hand-over at 25 s, the pause counted; kits `sd_v07` |
| [docs/14](docs/14_V08_THE_FIRST_CONSOLE_RUN.md), 29 Nov 2026 | V08: **the first console run** (both games play; P 20-37, copies 29 ms) - the crash when Start is held: the 68000's interrupts ran from the cart (core-owned PSRAM); now it never takes one (pads by polling); breadcrumbs shown after a restart | ares: 68000 cart reads 0, menu and save as before; kits `sd_v08` |
| [docs/15](docs/15_V09_THE_COLOURS.md), 29 Nov 2026 | V09: the wrong colours in play (V07 videos, every frame: one picture in two shown a field in the old colours) - the swap asked for only during the picture | ares: rates as before; kits `sd_v09` |
| [docs/16](docs/16_V10_STAGE_SELECT.md), 29 Nov 2026 | V10: the menu's STAGE starts a new game in the chosen area (reset, coin and start sent) | ares: the restart; MAME: the coin's frame |
| [docs/17](docs/17_V11_THE_PALETTE_READ_PAST_THE_CACHE.md), 29 Nov 2026 | V11: the wrong colours - the palette read past the cache | console (owner): "screen looks better" |
| [docs/18](docs/18_V12_THE_SOUND_AND_THE_STATUS_LINES_COST.md), 29 Nov 2026 | V12: the clicks (the breadcrumbs lay in the sound buffers), the status text once a second (it cost pictures), the palette three reads a word | ares: no click; R-Type Leo P32 -> P59; kits `sd_v12` |
| [docs/19](docs/19_V13_THE_SLAVE_NEVER_READS_THE_CART.md), 29 Nov 2026 | V13: the short horizontal lines (console V12: a stale cache line in the copy while the slave read an effect from the cart) - the master feeds the effects | ares: sound as V12; kits `sd_v13` |
| [docs/20](docs/20_FIT_11_A_PSRAM_READ_IS_NEVER_CUT_SHORT.md), 29 Nov 2026 | Fit 11 + V14: the core's PSRAM reads were cut short whenever the 32X touched the cart (stray runs, bad ROM data on the console) - never cut now; bank 26 all the window's | bench: 37 M ROM answers 0 wrong; the fit: owner's Quartus |

You need your own `rtypeleo` ROM set. None of it is in this repository.
Work folder: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX`. Read [CLAUDE.md](CLAUDE.md) first.
