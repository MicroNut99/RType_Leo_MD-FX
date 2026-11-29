# 05 - M1 continued: the ROMs in PSRAM, a GA22 that waits, and fit 4 (28 Nov 2026)

docs/04 moved the RAMs into the SRAM. This round moves the ROMs into the two PSRAM chips, changes the one part of
the core that cannot wait for them (GA22, the sprite drawer), and fits the whole core on the owner's Quartus.

## How fast the ROMs must answer (the core's own timing, read from its files)

| Reader | What it reads | When it needs the data | PSRAM (175 ns a 16-bit read, 7 clocks at 40 MHz) |
|---|---|---|---|
| GA23 (tiles) | 32 bits a tile row, a row every 8 pixels a layer, 3 layers | the next 8 pixels' load: **1.2 µs** | one read in each chip at once: fine |
| GA22 (sprites) | 64 bits a 16-pixel column | MiSTer's GA22: a fixed slot of 4 clocks of 13.33 MHz - **225 ns**, no waiting | two reads a chip: 350 ns - **too slow** |
| The CPU (MiSTer's ROM cache, kept) | 64 bits a missing cache line | waits (the core makes up the lost clocks: `deferred_ce`) | fine |

How many sprite columns a line, from MAME over a whole game of R-Type Leo (`tools/m0/sprstat.lua`, 25 minutes, the
.mra's cheats): **at most 100 columns on one line, 8.9 on average; 99.9 % of lines 50 or fewer**.

## The cart's GA22 (`fpga/ga22_cart_patch.py`)

MiSTer's GA22 with its slot machine replaced: a scanner walks the same sprite list, the same 212 slots a line, with
the core's own arithmetic, and hands each visible column to a fetcher that asks the ROM, waits for the data, and
writes the line buffer through a holding stage (the next fetch overlaps the 8-clock line-buffer write). In list order,
as the core. A line whose columns are not all drawn by its end loses the rest (counted). The line buffer, the scan-out
and V are MiSTer's.

## The PSRAM controller (`fpga/rtl/m92_psram.sv`)

The three ROM channels of the core in place of MiSTer's SDRAM; clk_ram is clk_sys on the cart. Each 16-bit word of
the core's ROM space goes to one chip by its address (an even word to chip 0, an odd one to chip 1), so a tile row is
one read in each chip at the same time and a sprite column or a cache line two. Each chip takes the next word in the
order tiles, sprites, CPU. A read holds its address 7 clocks (175 ns; Gate of Thunder measured 160 ns on the console).
The ROMs packed: CPU ROM 512 KB, sprites 2 MB, tiles 1 MB a chip, **3.5 MB a chip** - chip 0 from 1 MB (after the 68000's
and the 32X's program), chip 1 from 0 (bank 16), bank 26 left for the core's window. A unit bench (random requests on
all three channels, 17,410 answers) found 0 words wrong.

**Both chips are the core's once it runs.** krikzz's `map_ssf` uses chip 0 for the 68000's cart reads; after the start
the 68000 and the SH2s must not read the cart's ROM (the program copied to RAM / SDRAM first; the 68000's interrupts
come from the cart's jump table, so it polls instead). That is the 32X program's design (M3).

## The SRAM controller, fixed for play

Play (`TB_PLAY=1`: a coin, start, fire, the stick swept) found what the attract mode had not: a palette word copied
one entry late every few frames (GA21's copy reads the buffer once a 9 MHz clock and must have the word within one
waiting clock). Two changes in `m92_sram.sv`: the CPU asks only for reads (`cpu_live` now includes the bus's read
signal: a write's address no longer costs a slot before the write itself), and the word read again after a byte write
waits for everything else. **Since: 728 frames of play equal to the core as MiSTer has it, with the core's GA22 and with
the cart's.** Every port's waits: the CPU 0 (its re-reads 2), the buffer 0, VRAM at most 2 of its 4.

## Fit 4: the core alone (owner's Quartus 25.1, 28 Nov 15:48)

`fpga/fit4/` (`make_fit4.sh` makes the files; `build_fit4.bat` on the owner's PC): MiSTer's core with the cart's SRAM,
PSRAM, GA22 (the first, unpipelined version) and sound latches, MiSTer's ROM cache, all pins virtual but the clock.

| | Fit 4 | The EP4CE15 |
|---|---|---|
| Logic elements | **11,343 (74 %)** | 15,408 |
| Memory | 259,840 bits, **33 M9K (59 %)** | 56 M9K |
| Timing, clk_sys 40 MHz | **met: +3.443 ns** (slow 85 C), hold +0.129 ns | |

With krikzz's `map_ssf` (Metal Slug's figure: 1,754 logic elements, ~13 M9K): about 13,100 logic elements (85 %) and
46 M9K - about 2,300 logic elements for the picture writer and the 32X's window (Mega Man X's fit with its writer: 99 %).

## Still to do in M1

The long play runs (3,600 frames: the cart's SRAM and GA22 against the core; the whole cart core with its PSRAM), then
Gun Force II on the same bench. Results in the next notes.
