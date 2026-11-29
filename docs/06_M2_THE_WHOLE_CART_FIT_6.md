# 06 - M2: the whole cart, fit 6 (28 Nov 2026)

## What the cart core is now (`fpga/`)

| File | What it does |
|---|---|
| `mapper/map_m92/map_m92.sv` | krikzz's `map_ssf` (mega-ed-pub `7064f45`, MIT) instantiated unchanged; a PLL makes 40 MHz from the cart's 50 MHz for the core; once the core runs, both PSRAM chips and the SRAM are its. |
| `rtl/m92_cart_top.sv` | MiSTer's M92 core (patched: `m92_cart_patch.py`, `ga22_cart_patch.py`) with the cart's memories, the picture writer and the window. The core is held in reset until the window starts it. |
| `rtl/m92_sram.sv` | The SRAM: the core's work RAM, video RAM and sprite buffer (docs/04), and in the clocks they leave free the picture writer's words and the console's reads. |
| `rtl/m92_psram.sv` | The ROMs in the two PSRAM chips (docs/05); the CPU's request first once it has waited 48 clocks. |
| `rtl/m92_rom_cache.sv` | MiSTer's CPU ROM cache with its arrays written so Quartus puts them in block RAM (fit 5 had the tags in 2,816 flip-flops: 107 %). |
| `rtl/m92_writer.sv` | Each picture's 224 lines (from line 8) as the 32X's run-length mode: colours numbered per picture, the palette, the line table, the runs; three buffers in the SRAM. More than 255 colours (the title's logo: ~1,100) - the picture is flagged and the next ones use a fixed 3-3-2 palette until one fits again. The core shows 319 pixels a line: the 320th is black. |
| `rtl/m92_window.sv` | Bank 26: the locked picture's words, the registers, the start, the lock, the inputs, the sound log, the load port (the key 'M92K', the board byte, the DIP switches). Two 8-word line buffers ahead of the console's reads. |

The window's map (bank 26, byte offsets): + 0x00000 the locked picture (palette at + 0, info at + 0x200, the frame
buffer's image at + 0x400); + 0x40000 the registers; + 0x40080 start; + 0x40100 + 2b lock picture b; + 0x41000 the
load port; + 0x4E000 the sound log; + 0x60000 + (b << 1) the inputs.

## Fit 6 (owner's Quartus 25.1, 28 Nov 18:07): fits, timing met

| | Fit 6 | The EP4CE15 |
|---|---|---|
| Logic elements | **14,862 (96 %)** | 15,408 |
| M9K | **45 (80 %)** | 56 |
| The core's 40 MHz (the PLL) | met, setup +3.111 ns | |
| krikzz's 50 MHz | met, +8.089 ns | |
| Hold, every clock | met (+0.448 ns at worst) | |

`S:\...\RType_Leo_MD-FX\fpga\fit6\m92_fit6_mega-pro.rbf`. Not for the console yet: nothing starts it until the 32X program
(M3) writes the key. (Fit 5 failed at 107 %: the ROM cache's tags in flip-flops, fixed by `m92_rom_cache.sv`.)

## The bench (`fpga/sim`)

| Run | Frames | Result |
|---|---|---|
| The cart's SRAM and GA22, MiSTer's SDRAM timing, scripted play, against the core as MiSTer has it | **3,600** | **every frame equal** |
| The whole cart core (`tb_cart.cpp`: SRAM and PSRAM as the chips, the console reading every picture through the window, decoding the runs, comparing with the core's own picture) | 1,500 of play | **1,497 pictures read back: 0 wrong**; 4 flagged (the title's colours: not shown), 127 in the fixed palette |

PSRAM, the same run: tiles 8.3 clocks on average (27 at most), sprites 27, the CPU 27.5 (71 at most - it was 2,495 before
its 48-clock rule). **GA22 lost 3,271 sprite columns of 2.4 million (0.13 %) on the busiest lines**: the next thing to
improve if it shows. A cache would hold 80-84 % of the tile reads and 66-76 % of the sprite reads (256-1,024 entries);
11 M9K are free.

## Next (M3)

The 32X program: Mega Man X's, its layout changed to this window's. Once the core runs, the 68000 and the SH2s must
not read the cart's ROM for long (both PSRAM chips are the core's): the SH2s' code in SDRAM, the 68000's loop in its RAM.
