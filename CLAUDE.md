# Read this first (for an AI working on this M92 FX port)

This port runs on the CD32X stack of [MicroNut99/CD32X-BootCamp](https://github.com/MicroNut99/CD32X-BootCamp) with
the Mega EverDrive PRO's FPGA, built the way Mega Man X CD32X (MiSTer's SNES core on the cart) and Super Hang-On CD32X
FX are. Read, in order: the BootCamp's `CLAUDE.md` and Evolution files; Mega Man X's README and docs/06-11 (the core,
the picture as runs, the 32X program); this repository's README and `docs/` in number order.

## Rules
1. **No game data in any repository, ever**: no ROM sets, recordings, pictures, dumps, converted data (`.gitignore`).
2. **The boot stack is off limits** unless MicroNut99 asks for a change by name; additions behind `HWFLAGS`, from the
   ledger, written back to it.
3. **Banks 28-30 are never used** (the 14 MB layout is pages 0-6). **Bank 31 only as the EverDrive's battery RAM for
   the save** (the owner, 28 Nov 2026: "All games can save"): the header's RA entry, the record in its first 256 odd
   bytes, written by the 68000 with RV = 1 and W = 1 - R-Type Leo docs/11, as Mega Man X's docs/16 and the BootCamp's docs/14.
4. **MiSTer's M92 core (GPL-2.0)** is fetched at a pinned commit, never copied in; our files around it say what they
   change. krikzz's `map_ssf` is used unchanged in a wrapper.
5. **Measure before building on an estimate.** MAME is the reference for the game's pictures; a green ares run is
   never a console pass.
6. **Quartus runs on the owner's PC** (`S:\KoboPort\sega-toolchain-12.1\sega\altera_lite`), from `.bat` files; give him
   exact paths. Work in the project's folder there.
7. Every round gets notes (`docs/`) and a row in the README.
8. **This repository is R-Type Leo's alone** (the owner, 30 Nov 2026): nothing of any other game - no code paths, builds,
   kits, notes or links.

## Pick up here (28 Nov 2026, after docs/12)

- **The name (the owner): R-Type Leo 32X MD+FX** (the repository keeps its own). It is a **cart with MD+** - no Sega CD, no disc, no boot stack in the build (the BootCamp is background reading).
- The core (`fpga/`, **fit 10b** built: window version 0x0103), the 32X program (`m92x/`, all of it in SDRAM), the file
  tool (`tools/m92_cart.sh`), the effects (`tools/sfx/`). Kit `sd_v09` (the save, SCREEN DIAGS, the songs' loops; docs/11-13).
- **The console ran V07 (29 Nov: the game plays; the menu crashed - V08, docs/14).** ares is a replay of the core's RTL
  (ares_android `main`, the `m92` model): it proves the 32X program, never the game.
- The bench: `fpga/sim/build.sh` (`CART2=1`), `tb_cart` (`TB_CONSOLE`, `TB_PLAY`, `TB_FX`, `TB_TOP`, `TB_DUMP`, `TB_STEAL`).
- **V12 (docs/16-18): the stage select starts the game there; the palette read three times a word (the console's stale
  first read); the breadcrumbs moved out of the sound buffers (the clicks); the status text once a second (it cost
  pictures). Kit `sd_v12`. A fixed address in SDRAM must be behind the linker script's ASSERT; `m92x/m92x.elf` in the
  repository may be stale - the kit's build is in a temporary folder.**
- **V13 (docs/19): the slave never reads the cart (its reads made the master's window copy take stale lines: short dashes); the master feeds cart effects into rings. Kit `sd_v13`.**
- **Fit 11 + V14 (docs/20): a PSRAM read is never cut short (the mapper waits for the core's word); all of bank 26 is the window's. Any cart access outside bank 26 while the core runs takes a chip from it: keep them to the core's blank.**
- **Fit 11 failed on the console (RAM test NG). docs/21: the SRAM pins were never constrained - measured, a read is over 25 ns in the slow model and the write enable overlaps the address change. Fit 12: a centred write pulse, pin constraints, `report_datasheet` after every fit (`fpga/fit5/io.tcl`); never ship a fit without reading its io.txt.**
- **docs/23: the stray lines are GA23 tile rows back late (reproduced in the bench: `tb_cart` prints `ga23 layer ... rows late`; compare with `tb.cpp`). Fit 14 = fit 10b + the CPU rule never ahead of a tile row.** docs/24: fits 12-13 (gated writes) fail the RAM test on the console every time - dead; fit 14 not shipped (the write runs 5.5 ns into the next address); fit 15 = fit 14 + pin constraints for a whole-clock write that ends before the address moves. A hold clock after writes breaks the CPU (it takes its data after 2 clocks). docs/25: fit 15 refused (its address pins 31.8 ns: pin constraints dropped for good); fit 16 = fit 10b's sources (`df020e6`) + the tile-row rule only, four seeds, the seed closest to fit 10b's pins is shipped. Fit 16 built (seed 1 closest to 10b): kit `sd_v13_fit16`. **docs/26: two SRAM writes in clocks running kept WE low across the address change (~121 a frame) - fit 17 = fit 16 + a write waits a clock after a write; bench equal to fit 16. The shipped sources are in `fpga/rtl` + `fpga/mapper`; `fit_kit.sh` is fit 10b's (no pin constraints) + four seeds.** Open: fit 17 on the owner's Quartus.
- **docs/27: ares main `900ed9e` has fits 16 / 17 (`M92_FIT`, 17 default) and the window's SH2 timing from the console (use `ARES_32X_TIMING=everdrive`: 21 ms against the console's 20.6). Fit 17 built: seed 3 (read 28.9 ns) in kit `sd_v13_fit17`.** Open: fit 17 on the console.
- **docs/28: fit 17 FAILED R-Type's RAM test on the console (WORK RAM BYTE/WORD CHECK NG, twice) - every core that changed the SRAM's writes or pins (fits 11, 12, 13, 17) failed it; fit 10b never has. Do not change the SRAM write path again. `fpga/rtl` + `fpga/mapper` are fit 10b's again. V15 (program only): the long lines are line table words (packed: the table written by the program; run-length: read again past the cache). Kit `sd_v15` (V15 + fit 10b). Open: V15 on the console.**
- **docs/29: fit 18r = R-Type Leo's own core (fit 10b + `M92_GAME_BOARD`, `M92_VERSION` macros; bench equal to fit 10b frame for frame). Kit `fpga\fit18` on the owner's PC, `build_m92_fit18r.bat`.**
- **docs/29 (later): fit 18L = the core with fit 10b's SRAM-side register places (`fpga/fit18/sram_locs.tcl`). Kit `sd_v15_fit18r` (seed 3, read 27.5 ns, rbf 9b19d73e, CORE 0111).**
- **docs/30: the flickering dashes (the owner's outlined area) are GA23 tile rows late - fit 10b's logic differs from MiSTer's core in 325 of 413 frames of R-Type's demo (`tb_cart` against `tb`, every frame, attract mode from power-on); with fit 16's rule in `m92_psram.sv` 0 differ. Fit 19 = R-Type Leo's core + that rule, SRAM path fit 10b's (`fpga\fit19`, `build_m92_fit19r.bat`, version 0x0121). Compare a cart bench with MiSTer's `tb` frame by frame in the scene the owner films - never only cart against cart.**
- **docs/30 section 4: fit 19 built. Kit `RType_Leo_MD-FX\sd_v15_fit19r` (seed 1, rbf b7ec1f6d, CORE 0121).**
- **docs/30 section 5 (console, 30 Nov 16:00): fit 19r seed 1 - RAM test OK, the trunk's dashes gone. Choose a seed by the PSRAM pins (PSR0 / PSR1) as well as the SRAM's.**
- **docs/31: R-Type Leo's state on one page - start there for R-Type.**
- **docs/34 (branch `core-0200`, 1 Dec; the owner: "reject the previous AI's logic ... a new core"): core 0x0200 replaces
  `m92_sram.sv` with `m92_sram2.sv` - a read 2 clocks, a write 2 clocks with WE from a falling-edge flip-flop (12.5 ns of
  standing address on each side), so the RAM's safety no longer depends on a seed's routing (docs/28's "do not change the
  write path" was about changes that kept one access a clock). The bench's SRAM is the console's chip (`tb_cart`, writes
  judged at both edges): fit 19's logic dies on it, core 0x0200 passes. Kit `fpga\core0200` on the owner's PC,
  `build_m92_core0200r.bat` (0x0201); built, seed 3 in `sd_v15_core0201`. Open: the console.**
- **docs/35: the dashes are in core 0x0201's video (matched picture by picture with MiSTer's frames: the sun, lines
  86-100), and the bench draws that scene equal to MiSTer - console only. A 200 ns PSRAM read does not fit (483 k tile
  rows late). Core 0x0203 (`fpga\core0203`, `build_m92_core0203r.bat`) = 0x0201 + counts of PSRAM words unsettled at
  150 ns and of steals in registers 10-12; program V16 (kit `sd_v16_core0203`, its rbf after the build) shows T / G.
  To find a fault in a console video: match each picture with the bench's frames (`dm_ref`), never look for a frame
  unlike its neighbours - the 32X shows a picture two frames.**
- **docs/36 (1 Dec): V16 + core 0x0203 on the console - T 0 (PSRAM settled); the video's pictures equal MiSTer's but one sprite line; P20 in play (9 ms after the copy, console only: V17's Q/R measure it); the ship's blink = MiSTer's alternate frames at 20 a second (V17: one frame parity); the hang after the 4th demo = the sound stub answering 0x20 in the same clock (MiSTer's core in the bench hangs the same, MAME not): core 0x0204 answers 0.5 ms late + PSRAM CE# a clock after the address. Kit `sd_v17_core0204`. MAME 0.264 runs here (`apt install mame`, the owner's ROM zip): use it for what the game does.**
- **docs/37 (1 Dec): THE LINES = late tile rows: MiSTer's GA23 shifter takes the previous tile's row when a row is not back in 48 clocks - drawn 8 pixels right (measured, every level, x 60-180 lines 10-100). Core 0x0205 (`fpga/ga23_cart_patch.py`, `fpga\core0205`): rows asked for two tiles ahead (96 clocks). Find them in a video with `full.py` (no reference) and `classify.py` (against MiSTer's frames), never by eye or by a large-difference threshold.**
- **docs/38 (2 Dec): what made the rows late - the program's reads of bank 26 outside the window's zones (the lock once a picture, the pads, the poke port) were krikzz's mapper's PSRAM reads: chip 1 taken from the core (`map_m92.sv` sys1). Core 0x0206: all of bank 26 the window's (`fpga\core0206`, `build_m92_core0206r.bat`). The bench models them: `tb_cart TB_MAPSTEAL=1`. Any cart read outside bank 26 while the core runs still takes a chip.**
- **docs/39 (2 Dec): core 0x0206 halved the late rows (22 a run); G unchanged (~86 a second in play) - something still reads the PSRAM through the mapper. Core 0x0207 = 0x0206 + `m92_stealrec.sv` (registers 10, 11, 13-15: steals per chip, short ones, the last longer one's address / chip / length); V18 shows them (`A Y L K N G`, second status line). Kit `fpga\core0207`, `sd_v18_core0207`.**
- **docs/40 (2 Dec): the console's steals are glitches - 180,000 a second of 3 clocks or less (V18's `Y`), pulses where krikzz's decode and the window's disagree for nanoseconds. Core 0x0208: `m92_psram.sv` takes a steal only after 4 samples running (`M92_STEAL_MIN`), `map_m92.sv` never steals for the MD+ registers. Bench `TB_GLITCH=60` models them (0x0207 logic: waits to 182 clocks; 0x0208: 40). Kit `fpga\core0208`, `sd_v18_core0208`.**
- **docs/41 (2 Dec): core 0x0208 on the console - the lines are gone (the owner: "You fixed the video"). Saved cheats broke the game's RAM test (poked from the first blank): V19 pokes nothing before `hs_state` (the RAM test done). Kit `sd_v19_core0208`.**
- **docs/42 (2 Dec): with core 0x0208 the cart's effects were noise (the mapper's read granted too late for the SH2's 7 clocks). Core 0x0209: an effects buffer in the window (bank 26 + 0x48000, 512 words, filled by `m92_psram.sv` channel 3; asked at + 0x44000 / + 0x46000, busy at register 16); V20's `sfx.c` reads the effects there. Nothing reads the PSRAM through the mapper while the core runs. Bench `TB_FXBUF`. Kit `fpga\core0209`, `sd_v20_core0209`.**
- **docs/43 (2 Dec): audio checked against MAME (`mame/ref/`: wav, commands with times; the console = MAME + 47.6 s). Extra bursts over BEST PILOTS = a stale read of the sound log's pointer replaying old commands: V21 reads it until two reads agree. The console has 8-17 dB less treble above 3-5 kHz (after the samples, not changed). Kit `sd_v21_core0209`.**
- **docs/44 (2 Dec): V22 - SCREEN DIAGS off by default (the owner: "Turn the timing/diags off by default"; `M92_STATUS` 0, no forced FULL). Kit `sd_v22_core0209`.**
- **docs/45 (2 Dec): V22's audio = MAME's (no extra, none missing; 333 / 376 audible commands rise, the rest masked). docs/45 section 2: what each part of the console and the cart does.**
- **docs/46 (2 Dec): V23 - the ship never turns white: `m92_cart.sh` changes CPU 0x13A7 (call 13BBh, the white palette -> 13AAh) and 0x7F001 (padding, keeps the boot's ROM H0 CHECK; `NOFLASH=0` without). The white was the invulnerable blink, shown on one frame parity; INVULNERABLE holds it for good. Kit `sd_v23_core0209`.**
- **docs/47 (2 Dec): V24 - the ship upside down and backwards: a poke's write waits for the SRAM writer (bench up to 103 clocks) and goes to `poke_a` as it stands then, so the next poke's address read moved it (INVULNERABLE's 0x60 into E27FC, the ship's flip X / Y bits). `poke()` now reads a register 32 times after each poke. Bench `TB_POKES`, `TB_POKE_LINE`, `TB_POKE_WAIT`: 49 moved -> 0. Kit `sd_v24_core0209`. A core fix (the address latched with the value) is not made.**
- **docs/48 (2 Dec): V25 - START put in coins but no game began: INFINITE LIVES' 6 at 0xE229A on the title screen stops the start (MAME, that byte alone); the cheats are poked only when 0xE229D (the game's state) is 1, in play. STAGE and RESTART removed from the menu (the owner). Kit `sd_v25_core0209`.**
- **docs/49 (2 Dec): V26 - the owner: A, B or C start the game; START only adds coins and opens the menu (never starts). A press of A/B/C (X/Y/Z) with a credit (0xE003D > 0) sends that player's start. Kit `sd_v26_core0209`.**
- **docs/50 (2 Dec): V27 - A/B/C stopped starting after the first demo (V26 read the credits by peek; a single window read on the console can be the previous read's value). Every A/B/C press is a start now (MAME: no credit or in play, nothing happens); `peek()` uses `M_P` and reads the word until two agree; cheats only after the ship's launch (state 9) of a player's game, never in the demo. Kit `sd_v27_core0209`.**
