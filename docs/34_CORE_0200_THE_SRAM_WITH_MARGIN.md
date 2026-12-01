# 34 - core 0x0200: the SRAM with margin on every pin (30 Nov - 1 Dec 2026)

The owner, 30 Nov 2026: "YOU NEED TO TAKE OVER THIS PROJECT. REJECT THE PREVIOUS AI'S LOGIC AND USE YOUR OWN FROM THE
GROUND UP. IT PROBABLY NEEDS A NEW CORE WITH A BRAND NEW PERSPECTIVE."

(Written on branch `core-0200`. docs/32-33 are another session's, on `main`, at the same time: Gun Force II's memory
layout and fit 20g. This core does not use fit 20g's placements; its kit is `fpga/core0200`, not `fpga/fit20`.)

## 1. What was wrong, read from the hardware

The cart core keeps the M92's three big RAMs (the V33's work RAM, GA23's video RAM, GA21's sprite / palette buffer) in
the EverDrive PRO's asynchronous SRAM (10 ns, 512 KB). Every core from fit 4 to fit 20 (`m92_sram.sv`) gave it **one
access a 40 MHz clock**:

- **A read** was taken 25 ns after its address left a flip-flop. The fits' own pin reports (`io.txt`, docs/21-30) put
  the address at the pins 9-13 ns after the edge, the chip needs 10 ns, the data 5-9 ns of setup back in the FPGA:
  **24-32 ns needed, 25 ns given.**
- **A write** held WE (and, through krikzz's `top.sv`, CE and the byte enables: the same signals) low for a whole clock,
  with the address changing on the same edges. The chip writes for as long as WE is low: as the address moves, the
  word lands at the addresses the pins pass through. Fits 12 and 13 narrowed the pulse inside the clock; fit 17 put a
  clock between two writes; fits 18L / 20g pin the registers where a working build had them. docs/33 measured Gun
  Force II's fit 19g seed 1: WE low 2.9 ns past the address's change - RAM NG in the demo's third stage.

Nothing here can be constrained into safety: `top.sv` drives the pins through combinational logic, so each build's
routing decided whether the RAM held. That is why the same logic worked with one seed and failed with another, and why
every change anywhere "broke" the RAM test - each change moved the routing.

**The bench never saw it**: `tb_cart`'s SRAM answered a word a clock and wrote whatever WE touched, cleanly.

## 2. The bench's SRAM is now the console's chip

`tb_cart.cpp` (`TB_SRAM_IDEAL=1`: the old model):
- a read's word is there only once its address has stood a whole clock before the edge that takes it (0xDEAD otherwise);
- a write is judged at both clock edges: it counts only if its address stood at least half a clock when WE fell, did not
  move while WE was low nor at the edge WE rose, and OE was off. Any other is counted ("sram write violations") and
  writes the word at every address the pins showed.

**Fit 19's logic with this model, R-Type Leo from power-on:** 6,599,306 write violations in 40 frames (677 a frame from
frame 1, the RAM test's thousands from frame 15); the CPU stops. The model shows what the console shows when a build's
routing is unlucky - and fit 19 works on the console only because its routing happens to be lucky.

## 3. The new SRAM controller, `fpga/rtl/m92_sram2.sv`

- **A read: 2 clocks on the pins (50 ns)** - ~28 ns needed: ~22 ns to spare whatever the routing.
- **A write: 2 clocks**, the address and the data out with the chip deselected (OE and WE off); **WE from a
  falling-edge flip-flop**, low from the middle of the first clock to the middle of the second. The address and the data
  stand 12.5 ns before WE falls and 12.5 ns after it rises; the chip needs 0, the pins' skew is ~4 ns (docs/22). The
  falling-edge flip-flop is fed by a rising-edge one (`we_pre_n`): a half-clock path with no logic.
- **The chip's OE is its own signal** (`sram_oe`; `map_m92.sv` used to make it from `sr_we_n`, so OE could not be off
  without WE on). WE is high from configuration on.
- **The pixel is the schedule.** GA23 reads its video RAM every pixel (6 clocks, from `ce_pix`): it has a fixed place,
  ph 1-2; GA23 takes the word at the end of ph 5. The others have ph 3-0: two accesses a pixel (3-4, 5-0), in this
  order - the console's window reads, GA21 waiting for a word, the CPU's read, a write from the FIFO, GA21's read-ahead,
  the picture writer.
- **The CPU and GA21 are held only for reads** - the CPU through MiSTer's own ROM wait (`cpu_rom_ready`, whose catch-up
  gives back the clocks lost), GA21 through its clock enable. **A write never holds the CPU**: holding the V33 inside its
  write cycle lost the write (found by the read-for-read trace at frame 262: the buffer test's word never written). The
  write is followed through its strobe (MiSTer's block RAM is written in every clock of it: the last one stays) and goes
  into a 4-word FIFO when the strobe ends or moves to another word. A CPU read waits only for a write to its own word;
  GA21's reads only for writes to the buffer.
- **GA21's copy is read ahead.** GA21 copies the buffer at 9 MHz (1,024 palette words, then the sprite list, up to 7
  passes); read on demand, each word cost it up to 5 clocks and the copy ran into the next picture (the palette late in
  lines 0-2, the console's red stripe in the bench). The buffer port is a stream of up to 4 words from the one asked
  for; a word outside it starts it again there; a write to the buffer empties it.

Size (yosys, generic 4-input LUTs, the statistics counters left out): 619 LUTs + ~395 flip-flops; `m92_sram.sv` 823 LUTs
+ 354 (646 logic elements in fit 19r). The fit is the owner's Quartus.

Version **0x0201** (R-Type Leo, board 0x00) / **0x0202** (Gun Force II, board 0x06): the boot screen's CORE line.

## 4. Measured (the bench, MiSTer's core `68a4683` as the reference, every frame's picture hashed)

R-Type Leo, 1,800 frames from power-on (`TB_PLAY=1`: the demo, a coin at 600, start at 700, then play):

| | write violations | frames unlike MiSTer's | where |
|---|---|---|---|
| fit 19 logic, the old (ideal) SRAM | - | 108 | 276-291, 296, 376 (the boot's garbage fill and test), 495, 514-601 (the title's logo a frame apart), 703 |
| **core 0x0200, the console's SRAM** | **0** | **113** | the same spans: 275-291, 295-296, 375-376, 494-495, 513-601, 703 |

- The self test: **RAM TEST OK, ROM TEST OK**. From frame 704 (play) to 1,800: every frame equal to MiSTer's.
- The CPU's reads equal MiSTer's, read for read, up to read 732,449 (frame ~298) - where fit 19's logic also leaves
  MiSTer: an I/O read's place in a wait loop. The frames' differences are timing (the cart's ROM path is not MiSTer's
  SDRAM), not data: fit 19 and core 0x0200 differ from MiSTer in the same places.
- GA21's copy: 45,534 clocks in MiSTer, 45,900-47,400 here; never in a shown line after the boot test (frames 266-267,
  the self test's own copies).
- The CPU held 0.86 % of clocks (MiSTer's catch-up gives them back); the write FIFO never full when a write came.
- The window: 1,797 pictures checked through it, 0 wrong.

Gun Force II, 1,200 frames (`gunforc2`, board 0x06): fit 19g's logic 229 frames unlike MiSTer's, core 0x0200 250, in
the same spans (466-512 the boot's garbage fill, then the pit's title animation a frame apart); 0 write violations; the
CPU held 3.30 % (made up), the FIFO full for 48 half-clocks in all; 1,095 pictures through the window, 0 wrong.

**What the bench cannot say**: the console. It says the controller's timing has margin on every pin by construction,
and that the game sees the same RAM as MiSTer's core. The console decides.

## 5. The fit and the kit

`fpga/core0200/build_m92_core0200r.bat` (R-Type Leo) and `build_m92_core0200g.bat` (Gun Force II), on the owner's PC in
`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\core0200\` with its own `mega-ed-pub` (fit 19's sources and
krikzz's base, `m92_sram2.sv` in place of `m92_sram.sv`). Three seeds each; no register placements, no pin constraints.
A seed is taken if timing is met; the pin report (`io.txt`) shows the read's 50 ns and the write's half clocks.

### Core 0x0201 (R-Type Leo) built, 30 Nov 19:17

All three seeds fit and meet timing (slow model, 40 MHz): 14,997 / 15,000 / 15,014 logic elements (97 %; fit 19r 14,960),
setup slack +3.83 / +3.43 / +4.40 ns. The SRAM's pins (slow model; the falling-edge flip-flop's WE is "Fall"):

| seed | SRM_A out max / min | WE (fall edge) out max / min | SRM_D in setup | write: address before WE falls / after WE rises | read: needed of 50 ns |
|---|---|---|---|---|---|
| 1 | 13.5 / 5.0 | 9.9 / 8.0 | 7.6 | 7.6 / 8.1 ns | 31.1 ns |
| 2 | 11.2 / 5.5 | 10.8 / 9.2 | 6.9 | 10.5 / 7.2 ns | 28.1 ns |
| 3 | 12.5 / 5.2 | 10.8 / 9.1 | 7.7 | 9.1 / 7.3 ns | 30.2 ns |

(Before WE falls: 12.5 + WE's fastest - the address's slowest; after WE rises: 50 + the address's fastest - 37.5 - WE's
slowest; a read: the address's slowest + the chip's 10 ns + the data's setup. Fits 10b-19 had 25 ns for the read and
-1.5 to -2.9 ns after WE.) Every seed has 7 ns or more on every side, so the PSRAM's pins chose: **seed 3** (PSR0 out
18.1 ns, PSR1 13.9, setups 8.0 / 7.0) is the closest to fit 19r seed 1's (17.9 / 15.4, 7.7 / 7.7), the R-Type core that
ran clean on the console. Kit **`RType_Leo_MD-FX\sd_v15_core0201`**: `sd_v15_fit19r` with seed 3's `mega-pro.rbf`
(md5 `a7dd9f7d...`, CORE 0201), the program V15 unchanged.
