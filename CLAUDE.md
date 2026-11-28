# Read this first (for an AI working on this M92 FX port)

This port runs on the CD32X stack of [MicroNut99/CD32X-BootCamp](https://github.com/MicroNut99/CD32X-BootCamp) with
the Mega EverDrive PRO's FPGA, built the way Mega Man X CD32X (MiSTer's SNES core on the cart) and Super Hang-On CD32X
FX are. Read, in order: the BootCamp's `CLAUDE.md` and Evolution files; Mega Man X's README and docs/06-11 (the core,
the picture as runs, the 32X program); this repository's README and `docs/` in number order.

## Rules
1. **No game data in any repository, ever**: no ROM sets, recordings, pictures, dumps, converted data (`.gitignore`).
2. **The boot stack is off limits** unless MicroNut99 asks for a change by name; additions behind `HWFLAGS`, from the
   ledger, written back to it.
3. **Banks 28-31 are never used** (the 14 MB layout is pages 0-6).
4. **MiSTer's M92 core (GPL-2.0)** is fetched at a pinned commit, never copied in; our files around it say what they
   change. krikzz's `map_ssf` is used unchanged in a wrapper.
5. **Measure before building on an estimate.** MAME is the reference for the game's pictures; a green ares run is
   never a console pass.
6. **Quartus runs on the owner's PC** (`S:\KoboPort\sega-toolchain-12.1\sega\altera_lite`), from `.bat` files; give him
   exact paths. Work in the project's folder there.
7. Every round gets notes (`docs/`) and a row in the README.
