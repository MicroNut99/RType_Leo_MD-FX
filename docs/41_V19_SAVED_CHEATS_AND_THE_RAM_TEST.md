# 41 - core 0x0208 on the console: the lines gone; V19: saved cheats wait for the game's RAM test (2 Dec 2026)

The owner, 2 Dec 14:06, with V18 + core 0x0208 (seed 3), 8 min 21 s: **"You fixed the video AWESOME."** - "But saving the
options corrupts the game and prevents it from restarting or reloading."

## 1. What the video shows (from 5:40)

1. Menu: options changed, closed - `SAVED: OPTIONS, HIGH SCORES`; RESTART: the title, as it should.
2. Menu again: DEMO SOUNDS, INFINITE LIVES, INVULNERABLE, MAXIMUM POWER, AUTOFIRE on; saved; RESTART: a screen of coloured
   stripes, then a red screen with a line of sprites - the game lost.
3. The game loaded again from the SD card (the record now in `bram.srm`): **WORK RAM BYTE CHECK NG, WORK RAM WORD CHECK NG,
   ROM TEST OK** - the game stops.
4. `bram.srm` deleted in the EverDrive's menu, the game loaded: RAM TEST OK, ROM TEST OK, the title.

## 2. Why

The cheats (INFINITE LIVES, INVULNERABLE, MAXIMUM POWER: MiSTer's .mra cheats, bytes of the CPU's RAM) are poked through
the window at every blank (`cheats_poke`, docs/10). Saved on (docs/11's record, byte 15), they are on from the first blank
of the next start - and after RESTART - while the game is testing that RAM: it reads back what the poke wrote, not its
pattern, and stops on NG. The save itself (bank 31) and the record are right; the high scores already waited for the RAM
test (`hs_state`, docs/11) - the cheats did not.

## 3. V19 (program only; core 0x0208)

`cheats_poke` (the cheats and the stage select) does nothing until `hs_state` is 1: the high-score table seen not ready
since the core's start or reset, then ready - after the RAM test (MAME: the table ready at frame ~500, the stage select's
coin at 600). RESTART and STAGE set it back to 0.

Kit `sd_v19_core0208` (V19 + core 0x0208 seed 3, `mega-pro.rbf` `5cb76af8...`, the file `3b18f97a...`). Its save is
`MEGA/gamedata/R-Type_Leo_32X_MD+FX_V19.32X/bram.srm` - a new folder, the V18 one is not read.
