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

## Pick up here (28 Nov 2026, after docs/12)

- **The names (the owner): R-Type Leo 32X MD+FX and Gunforce2 32X MD+FX** (the repositories keep theirs). Both are
  **carts with MD+** - no Sega CD, no disc, no boot stack in the build (the BootCamp is background reading).
- One core for both (`fpga/`, **fit 10b** built: window version 0x0103), one 32X program (`m92x/`, `M92_GAME=1|2`, all of it in
  SDRAM), one file tool (`tools/m92_cart.sh`), the effects (`tools/sfx/`). Current kits: `sd_v09` in each game's folder (the save, SCREEN DIAGS, the songs' loops; docs/11-13).
- **The console ran V07 (29 Nov: both games play; the menu crashed - V08, docs/14).** ares is a replay of the core's RTL (`tools/ares_m92.patch`; the branch `m92`
  of ares_android, pushed): it proves the 32X program, never the game.
- The bench: `fpga/sim/build.sh` (`CART2=1`), `tb_cart` (`TB_CONSOLE`, `TB_PLAY`, `TB_FX`, `TB_TOP`, `TB_DUMP`, `TB_STEAL`).
- **V12 (docs/16-18): the stage select starts the game there; the palette read three times a word (the console's stale
  first read); the breadcrumbs moved out of the sound buffers (the clicks); the status text once a second (it cost
  pictures). Kits `sd_v12`. A fixed address in SDRAM must be behind the linker script's ASSERT; `m92x/m92x.elf` in the
  repository may be stale - the kit's build is in a temporary folder.**
- **V13 (docs/19): the slave never reads the cart (its reads made the master's window copy take stale lines: short dashes); the master feeds cart effects into rings. Kits `sd_v13`.**
- **Fit 11 + V14 (docs/20): a PSRAM read is never cut short (the mapper waits for the core's word); all of bank 26 is the window's. Any cart access outside bank 26 while the core runs takes a chip from it: keep them to the core's blank.**
- **Fit 11 failed on the console (RAM test NG). docs/21: the SRAM pins were never constrained - measured, a read is over 25 ns in the slow model and the write enable overlaps the address change. Fit 12: a centred write pulse, pin constraints, `report_datasheet` after every fit (`fpga/fit5/io.tcl`); never ship a fit without reading its io.txt.**
- **docs/23: the stray lines are GA23 tile rows back late (reproduced in the bench: `tb_cart` prints `ga23 layer ... rows late`; compare with `tb.cpp`). Fit 14 = fit 10b + the CPU rule never ahead of a tile row.** docs/24: fits 12-13 (gated writes) fail the RAM test on the console every time - dead; fit 14 not shipped (the write runs 5.5 ns into the next address); fit 15 = fit 14 + pin constraints for a whole-clock write that ends before the address moves. A hold clock after writes breaks the CPU (it takes its data after 2 clocks). docs/25: fit 15 refused (its address pins 31.8 ns: pin constraints dropped for good); fit 16 = fit 10b's sources (`df020e6`) + the tile-row rule only, four seeds, the seed closest to fit 10b's pins is shipped. Fit 16 built (seed 1 closest to 10b): kits `sd_v13_fit16`. **docs/26: two SRAM writes in clocks running kept WE low across the address change (~121 a frame) - fit 17 = fit 16 + a write waits a clock after a write; bench equal to fit 16. The shipped sources are in `fpga/rtl` + `fpga/mapper`; `fit_kit.sh` is fit 10b's (no pin constraints) + four seeds.** Open: fit 17 on the owner's Quartus.
- **docs/27: ares main `900ed9e` has fits 16 / 17 (`M92_FIT`, 17 default) and the window's SH2 timing from the console (use `ARES_32X_TIMING=everdrive`: Gunforce2 30 ms, R-Type 21 ms against the console's 29 / 20.6). Fit 17 built: seed 3 (read 28.9 ns) in kits `sd_v13_fit17`.** Open: fit 17 on the console.
- **docs/28: fit 17 FAILED R-Type's RAM test on the console (WORK RAM BYTE/WORD CHECK NG, twice) - every core that changed the SRAM's writes or pins (fits 11, 12, 13, 17) failed it; fit 10b never has. Do not change the SRAM write path again. `fpga/rtl` + `fpga/mapper` are fit 10b's again. V15 (program only): the long lines are line table words (packed: the table written by the program; run-length: read again past the cache). Kits `sd_v15` (V15 + fit 10b). Open: V15 on the console.**
- **docs/29: fit 18r / 18g = a core for each game (fit 10b + `M92_GAME_BOARD`, `M92_VERSION` macros; bench equal to fit 10b frame for frame). Kit `fpga\fit18` on the owner's PC, `build_m92_fit18r.bat` / `build_m92_fit18g.bat`. Open: pick each game's seed by its io.txt, kits, the console.**
- **docs/29 (later): fit 18L = the per-game cores with fit 10b's SRAM-side register places (`fpga/fit18/sram_locs.tcl`). Kits: R-Type `sd_v15_fit18r` (seed 3, read 27.5 ns, rbf 9b19d73e, CORE 0111), Gun Force II `sd_v15_fit18g` (read 28.7 ns, rbf 521ba043, CORE 0112). Open: both on the console.**
- **docs/30: the flickering dashes (the owner's outlined area) are GA23 tile rows late - fit 10b's logic differs from MiSTer's core in 325 of 413 frames of R-Type's demo (`tb_cart` against `tb`, every frame, attract mode from power-on); with fit 16's rule in `m92_psram.sv` 0 differ. Fit 19 = per-game cores + that rule, SRAM path fit 10b's (`fpga\fit19`, `build_m92_fit19r.bat` / `g.bat`, versions 0x0121 / 0x0122). Compare a cart bench with MiSTer's `tb` frame by frame in the scene the owner films - never only cart against cart. Open: fit 19's seeds, kits, the console.**
- **docs/30 section 4: fit 19 built. Kits `RType_Leo_MD-FX\sd_v15_fit19r` (seed 1, rbf b7ec1f6d, CORE 0121), `GunForce2\sd_v15_fit19g` (seed 2, rbf 981766ed, CORE 0122). Open: both on the console (the RAM test, the dashes).**
- **docs/30 section 6 (console, 30 Nov 16:00): R-Type on fit 19r seed 1 - RAM test OK, the trunk's dashes gone. Gun Force II on fit 19g seed 2 - the background turns flat green (the build, not the logic: the bench equals MiSTer); its PSRAM 1 pins were the slowest. `GunForce2\sd_v15_fit19g` now holds seed 1 (rbf 072620a4); fallback `sd_v15_fit18g`. Choose a seed by the PSRAM pins (PSR0 / PSR1) as well as the SRAM's. Open: Gun Force II seed 1 on the console.**
- **docs/31: R-Type Leo's state on one page - start there for R-Type.**
- **docs/32: a tiles-only chip (`m92_psram_gf.sv`, `M92_GF_MEM`) fails - one chip reads a tile row in 16 clocks, three layers miss GA23's 48. The tiles need both chips; keep the shared layout + fit 19's rule.**
- **docs/33: Gun Force II fit 19g seed 1 - green background at 81 s of the demo, then RAM NG + OBJ BUFFER RAM LOW NG (SRAM WE 2.9 ns past the address). Fit 20g = fit 19g logic with every register at fit 18Lg's place (`fpga/fit20/regs_locs.tcl`, `build_m92_fit20g.bat`, 0x0132). Until a fit 20g seed proves itself, Gun Force II's kit is `sd_v15_fit18g`. Never ship a seed whose SRAM WE overlap is past 2.1 ns.**
- **docs/34 (branch `core-0200`, 1 Dec; the owner: "reject the previous AI's logic ... a new core"): core 0x0200 replaces
  `m92_sram.sv` with `m92_sram2.sv` - a read 2 clocks, a write 2 clocks with WE from a falling-edge flip-flop (12.5 ns of
  standing address on each side), so the RAM's safety no longer depends on a seed's routing (docs/28's "do not change the
  write path" was about changes that kept one access a clock). The bench's SRAM is the console's chip (`tb_cart`, writes
  judged at both edges): fit 19's logic dies on it, core 0x0200 passes both games. Kit `fpga\core0200` on the owner's PC,
  `build_m92_core0200r.bat` / `g.bat` (0x0201 / 0x0202). Open: the fit, then the console.**
