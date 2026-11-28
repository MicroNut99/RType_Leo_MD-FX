# 04 - M1: the core on the bench, and its RAMs in the cart's SRAM (28 Nov 2026)

The plan (docs/01) put the M92 core's three big RAMs in the EverDrive PRO's SRAM and said the bench decides whether
one SRAM keeps up. This round builds the bench and answers that: **it does, with the pictures unchanged.**

## The bench (`fpga/sim/`)

| File | What it is |
|---|---|
| `build.sh <core> <out>` | Verilator 5.020: MiSTer's M92 core (`MiSTer-devel/Arcade-IremM92_MiSTer` at `68a4683`, fetched, not in this repository) with the files below. `CART=1` builds the cart's version, `RAMSTAT=1` counts the RAMs' accesses. |
| `sim_rams.sv` | The core's block RAMs (Altera `altsyncram` in the core) as plain Verilog with the same read timing. |
| `stubs.sv` | What the cart leaves out: the sound board (the command latch kept and logged; the sound CPU's answers as MAME gives them, docs/03), MiSTer's cheat engine, the EEPROM. |
| `mra2sdr.py` | MiSTer's `.mra` for the game turned into what the core's ROM loader leaves in SDRAM (the stream, the regions at their `m92_pkg.sv` places, the sprites reordered), ROMs found by CRC in the owner's zip. |
| `tb.cpp` | clk_sys 40 MHz and clk_ram 120 MHz (MiSTer's PLL); the core's SDRAM channels answered from the image (`TB_LAT`, or `TB_PSRAM`: the cart's two PSRAM chips); out: a hash a frame, pictures, the sound commands; `TB_TRACE` every value the CPU takes from its bus; `TB_PLAY` scripted play. |
| `../m92_cart_patch.py` | MiSTer's `rtl/m92.sv` with the cart's changes, each found by its exact text (see below). |
| `../rtl/m92_sram.sv` | The SRAM controller (ours). |

The bench runs the core at about one frame a second in Claude's container. The plain build (the core as MiSTer has
it) boots R-Type Leo to its title (pictures checked against MAME's by eye; MAME runs the boot about 70 frames
faster, its V33 timing being its own) and sends the same sound commands as MAME, in the same order.

## How much the RAMs are used (`RAMSTAT=1`, the attract mode, 700 frames)

| RAM | New addresses a frame | When |
|---|---|---|
| VRAM (GA23) | 81,801 | always one clock after the pixel clock (one access every 6 clk_sys; the data wanted 6 clocks later) |
| CPU work RAM | 73,545 as the address bus moves, **2,488** where the read is the RAM's | the CPU's bus: an address to its use in 2 clocks when it catches up after a ROM wait |
| BUFRAM (GA21) | 72,052 as the address bus moves, **4,927** while GA21 copies or the CPU is at it | GA21's copy reads a word every 9 MHz clock and wants it by the next |
| PALRAM | 16,413 | stays in block RAM (16 KB) |

## The SRAM controller (`fpga/rtl/m92_sram.sv`)

One SRAM access a clk_sys (40 MHz, 25 ns: address and data from flip-flops, the read taken at the next edge; 10 ns
parts). Each port's new address (or write) becomes a request; a request alone is served the clock it is seen, as the
block RAM's address register was. The order: the CPU, then the buffer, then VRAM - VRAM first once it has waited 2
clocks. The CPU and the buffer ask only when their data is read (the core's read mux; GA21 copying or the CPU at the
buffer). The layout: work RAM at SRAM word 0x00000, VRAM 0x08000, the buffer 0x10000 (176 KB of the 512 KB).

`m92_cart_patch.py` makes the cart's `m92.sv`: the four RAM instances out, `m92_sram` in, its pins new ports, the
high-score port (a MiSTer menu feature) off the work RAM, and the bench's view of the CPU's bus.

## The result: 1,000 frames, equal

The cart's build against the plain one, the same SDRAM model, the attract mode (boot, the title, the demo):

| Try | Order | Longest wait (CPU / VRAM / buffer) | Frames different of 1,000 |
|---|---|---|---|
| 1 | VRAM, buffer, CPU; every address change | - | the game restarted at frame 307 (`TB_TRACE`: a stack word read one clock late) |
| 2 | CPU, buffer, VRAM | 0 / **5** / 2 | 18 (VRAM's 5-clock waits) |
| 3 | CPU, VRAM, buffer | 0 / 2 / **3** | 433 (the buffer's 3-clock waits) |
| **4** | **CPU, buffer, VRAM; VRAM first after 2; CPU and buffer only when read** | **1 / 2 / 2** | **0** |

Writes overtaken before their turn: 0 in every run. The SRAM is busy about 89,000 clocks of a frame's 666,667 (13 %).

Still to do in M1: the same with play (`TB_PLAY`), the PSRAM side (`TB_PSRAM`: the next section when measured), then
the fit (M2).
