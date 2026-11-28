# R-Type Leo MD-FX - 01: the plan (28 Nov 2026)

The owner, 28 Nov 2026: "GO" on R-Type Leo and Gunforce 2, after the M92 fit tests. Both run on Irem's **M92** board,
so both use **one cart core**, kept here in `fpga/` (Gunforce 2's repository, MicroNut99/GunForce232x_CD-FX, uses it).

## 1. The game and the board

R-Type Leo (Irem 1992, MAME `rtypeleo`, the owner's set in `S:\...\sega\RType_Leo_MD-FX\R-Type-Leo_Arcade_EN.zip`):

| | |
|---|---|
| Main CPU | NEC V33, 9 MHz |
| Sound | NEC V35 (encrypted) + YM2151 + Irem GA20 (PCM): **not on the cart** (section 4) |
| Video | GA21 (sprite control) / GA22 (sprite drawing, line buffers) / GA23 (three tile layers, row scroll), 320 x 240, 2,048 colours |
| ROM set | 7.6 MB: main 1 MB, sound 128 KB, tiles 2 MB, sprites 4 MB, GA20 samples 512 KB |
| Players | 2 |

## 2. What is measured (IremM92_FX fit tests, the owner's PC, Quartus 25.1 Lite, EP4CE15F23C8)

MiSTer's Irem M92 core (MiSTer-devel/Arcade-IremM92_MiSTer, GPL-2.0):

| Build | Logic elements | Memory | Note |
|---|---|---|---|
| fit 1 b: the core, no sound board | 27,475 (178 %) | 1.50 Mbit (291 %) | does not fit |
| fit 2 b2: also no cheat engine | 16,661 (108 %) | 291 % | does not fit |
| fit 3 c1: the V33 CPU alone | 7,895 (51 %) | 0 | |
| fit 3 c2: RobertPeip's V30 alone | 9,004 (58 %) | 0 | bigger: not a way down |
| **fit 3 c3: the core slimmed** (no sound board, cheat engine, EEPROM, MiSTer ROM cache, JTAG editor; video RAM, CPU RAM and the sprite buffer in the cart's SRAM) | **10,299 (67 %)** | **240,640 bits, 30 of 56 M9K** | **fits; timing met at 40 MHz (+3.9 ns)** |

To add (estimates until built): krikzz's `map_ssf` (1,754 logic elements, ~13 M9K, measured for Metal Slug), the
SRAM controller and the 32X link (~1,500-2,500 from Metal Slug's glue): **~13,500-14,500 logic elements (88-94 %),
~43 of 56 M9K.** Gate of Thunder and Mega Man X run at 94-99 %.

## 3. The core (`fpga/`, shared with Gunforce 2)

The Mega Man X / Super Hang-On FX way: the arcade's CPU and video run on the cart's FPGA, the 32X shows the pictures.

- **MiSTer's M92 core, slimmed** as fit 3 c3, wrapped around krikzz's `map_ssf` unchanged (off until a key, as every
  FX core). The core's files are fetched at a pinned commit, never copied into a repository; ours say what they change.
- **The cart's SRAM (512 KB)**: the video RAM (64 KB), the CPU's RAM (64 KB), the sprite buffer (16 KB), the picture
  buffers for the 32X (two or three, ~72 KB each as Super Hang-On's): ~360 KB.
- **PSRAM**: the main program (1 MB), the tiles (2 MB), the sprites (4 MB), in the 14 MB layout (banks 0-27; banks
  28-31 never). Tiles and sprites on different chips, so the two video fetches can run at once.
- **The picture**: the core's 320 x 240 output written as 32X run-length words (Mega Man X's fit 9, Super Hang-On's
  `sh_writer.sv`), 224 of the 240 lines shown (which 224: a choice per game), the 2,048 colours reduced to the
  32X's 256 a picture (as Gate of Thunder's merge, done in the core).
- **The pad**: the 32X program passes the Genesis pad to the core's inputs (6-button: the arcade's 2 buttons + start).

### The SRAM's load (read from the core's `ga23.sv`; to be checked on the bench)

- GA23 reads the video RAM in an 8-slot cycle at the pixel clock (6.66 MHz): two words per layer for three layers, one
  CPU slot, one spare - **one 16-bit access a pixel, ~6.7 M a second**, the data wanted the next pixel (150 ns).
- The V33's work RAM: at most one access per bus cycle (2 clocks at 9 MHz): **~4.5 M a second**, worst case.
- The sprite buffer: a 16 KB copy a frame (~0.5 M a second); the 32X reading a picture: ~35,840 words a frame
  plain, fewer as runs (~2 M a second).
- Sum **~14 M accesses a second**; the SRAM (10 ns) at 50 MHz, two clocks an access, gives **~25 M**. It fits with
  margin if the controller serves the video's slot on time - the first thing the bench proves (M1).

### The PSRAM's load

- Tiles: a 32-bit fetch per 8 pixels per layer, three layers: ~2.5 M fetches a second (~5 M 16-bit reads).
- Sprites: GA22 draws each line's sprites into a line buffer from the sprite ROM; R-Type Leo's busy scenes are the
  test. One PSRAM chip each for tiles and sprites; the program's reads share the tile chip.

## 4. Sound and music (not on the FPGA)

- **Music: MD+** (this is a cart game, no CD): the game's music recorded from MAME, played from the SD card by the
  EverDrive's MD+ (as OutRun and Mega Man X), the core reporting the sound board's commands.
- **Effects: the slave SH2** on the 32X's PWM, recorded from MAME, played when the core reports the command (as
  Mega Man X's 165 effects).

## 5. Milestones

- **M0** - the core's register map and the game's sound commands: MAME's `m92.cpp` and the core's `m92.sv`; the list of
  the game's commands to the sound board, recorded (music tracks / effects).
- **M1 - the core on the bench** (Verilator, as `tools/fpga/snes_sim` / `cart.sh`): the slimmed core with the SRAM and
  PSRAM controllers and their timing, against MAME's pictures for the attract mode, frame for frame.
- **M2 - the fit with everything** (`map_ssf`, the controllers, the picture writer): Quartus on the owner's PC; timing.
- **M3 - the cart**: the 32X program (copy the runs, the palette, the pad), the 68000 (boot, MD+), the 14 MB cart ROM +
  `mega-pro.rbf`. ares: a model of the core (on a branch, when the owner asks).
- **M4 - the console**: a diagnostic first (the core's status words), then the attract mode, then play.
- **M5 - music and effects; M6 - options** (as Mega Man X: saves on the SD card, invulnerability, the picture's lines).

## 6. Expected

The game at the arcade's own speed (the CPU and video in the FPGA); on screen **~40-60 pictures a second, 30 the floor**
(a plain 320 x 224 copy at the console's cart speed), from Mega Man X (59-60 in ares, copy 5-11 ms) and Super Hang-On
FX (53-60 on the console). An estimate until M4.

## 7. Rules

1. No game data in any repository: no ROMs, recordings, pictures, dumps (`.gitignore`).
2. The boot stack is off limits unless the owner asks by name; banks 28-31 are never used.
3. MiSTer's core keeps its GPL-2.0; krikzz's `map_ssf` is used unchanged in a wrapper.
4. Measure before building on an estimate. A green ares run is never a console pass.
5. Every round gets `docs/NN_*.md` and a row in the README.
