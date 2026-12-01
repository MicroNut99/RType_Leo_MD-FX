# 31 - R-Type Leo 32X MD+FX: where it stands (30 Nov 2026, 16:33)

The owner: "push what you know about R-Type to its repo". One page, from docs/16-30 and the console's videos.

## The kit to run

`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\sd_v15_fit19r\` - everything in it onto the SD card:
`R-Type_Leo_32X_MD+FX_V15.32X` (md5 d15b61f1...), its `.cue`, the `Track*` music, `mega-pro.rbf` (fit 19r seed 1, md5
b7ec1f6d..., the boot screen says **CORE 0121**).

## What the console has shown on it (16:00 video, every frame looked at)

- Boots; the game's self test **RAM TEST OK, ROM TEST OK**.
- The title, the attract demo, BEST PILOTS, the second demo play through.
- **The flickering dashes are gone**: the tree trunk in the demo, where the shared core (fit 10b) and fit 18r drew short
  dashes in most frames, 16 frames running clean.
- The status line: P 29-60, C 23-25 ms in play (the copy of a picture), Z 4-9 (V15 put stale line-table words right).

## The two causes of the lines, both found

1. **Late tile rows (the dashes)** - the core's graphics chip (GA23) asks the cart's PSRAM for each 8-pixel tile row and
   needs it back within 48 clocks. Fit 10b let a CPU ROM read go ahead of a pending tile row; a row back late is drawn
   from the old row. Reproduced in the bench against MiSTer's own core (docs/30): fit 10b's logic 325 of 413 demo frames
   differ, with the rule (`m92_psram.sv`: a CPU read never ahead of a pending tile row) 0. In fit 19.
2. **Stale line-table words (the long lines)** - the 32X's copy of a picture reads the line table (where each line starts)
   through the window, and the console's first read of a line can return an old word (docs/16-18, 28). V15 reads the
   table again past the cache and puts wrong words right (the Z count).

## What must not change

- **The SRAM write path is fit 10b's** (`m92_sram.sv`, the mapper, the pins). Every core that changed it - fits 11, 12,
  13, 17 - failed R-Type Leo's work RAM test on the console (WORK RAM BYTE / WORD CHECK NG). Fit 10b's and fit 19r's never.
- **A build is chosen by its pin report** (`io.tcl` -> `io.txt`): the SRAM's read (address out + 10 ns + data setup) and
  write enable against the address, **and the PSRAM's** (PSR0 / PSR1 address, OE, data setup). Fit 19r seed 1: SRAM 28.9 /
  2.0 ns, PSRAM1 address 15.4, OE 14.8. (Gun Force II's fit 19 seed 2 read the SRAM right and lost its background - its
  PSRAM 1 pins were the slowest: docs/30 section 6.)
- A new check of the core compares the cart bench (`tb_cart TB_CONSOLE=1`) with MiSTer's core (`tb`) frame by frame, in the
  scene the owner films - never only cart against cart.

## Open for R-Type Leo

- **The level select into Area 5 (striped) and levels that did not load (stage 4)** - seen on fit 10b-era cores
  (docs/16, 26). docs/26 blamed SRAM writes back to back; fit 17's cure for that broke the RAM test. Not yet seen on fit
  19r: the next video should start Area 5 and stage 4 from the menu's STAGE SELECT.
- The R-Type kit's program is V15; nothing in the program is waiting.

## Where things are

- Sources: `fpga/rtl` (fit 10b + the tile-row rule + the per-game macros), `fpga/mapper` (fit 10b's), `m92x/` (V15).
- The fit on the owner's PC: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit19\` (`build_m92_fit19r.bat`,
  each seed's `.rbf`, `io.txt`).
- ares: MicroNut99/ares_android main (`M92_FIT`, `ARES_32X_TIMING=everdrive`) - a replay of the core's pictures; it tests
  the 32X program, never the core.
