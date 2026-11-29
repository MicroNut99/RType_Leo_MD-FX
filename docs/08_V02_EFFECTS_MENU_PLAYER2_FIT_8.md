# 08 - V02: the sound effects, the menu, the stage select, player 2; fit 8 (28 Nov 2026)

**The names (the owner, 28 Nov 19:51): R-Type Leo 32X MD+FX and Gunforce2 32X MD+FX** - the ROM header's titles, the
menu, the files (`R-Type_Leo_32X_MD+FX_V02.32X`, `Gunforce2_32X_MD+FX_V02.32X`, their `.cue` the same name). The
repositories keep their names.

The owner, 28 Nov 2026, after fit 7: "add all missing from both games". Missing after V01: the sound effects (the cart
has no sound board), an options menu (Mega Man X's), a way to pause, the second player, the arcade's DIP switches and
cheats. All of it is here; the pause, the restart, the cheats and player 2 need **fit 8**.

## The sound effects (`tools/sfx/`, `m92x/src/sfx.c`)

| | R-Type Leo | Gun Force II |
|---|---|---|
| effects (docs/03's survey) | 98 (0x06 / 0x07, the 2 s jingles, among them) | 186 (171 + the 15 long quiet loops) |
| the file (11,025 Hz, 8 bits mono) | 635 KB, 57.5 s | 2.64 MB, 239 s (each cut at 3 s) |
| copied to SDRAM before the core starts | 41 effects, 159 KB: **96 % of the play log's sends** | 26, 160 KB: **99 %** |

- `rec.sh` + `eff1.lua`: one MAME run an effect (the main CPU suspended at frame 400, the command to the sound board at
  403, its time from the survey + 0.4 s); 1 s a run. (One recording with a state loaded between the effects drifted:
  MAME's wav gains half a frame at each load.) `m92_sfx.py`: each cut to its sound (1 % of the loudest), averaged to
  11,025 Hz, one gain for all (the game's own balance), flagged for SDRAM by how often `tools/m0/play.lua` saw it sent.
- The cart: `tools/m92_cart.sh SFX=` puts the file at 0x480000 (banks 9-14, after PSRAM chip 0's ROMs); the 68000 puts
  banks 9-13 in windows 1-5 and 14 in window 7 (no effect crosses the two). Once the core runs both chips are its own:
  an effect not in SDRAM is read from the cart as it plays, the mapper taking a chip for each read (docs/06's grant).
  The SDRAM set makes that rare: in ares, 27,000 such reads in 30 s of R-Type Leo (~900 a second).
- The 32X: Mega Man X's engine (the slave's DMA into the PWM at 22,041 Hz, six voices, the 11,025 Hz samples stepped);
  the master starts an effect from the core's sound log - every command not a song. R-Type Leo's 0x06 (game over) is an
  effect now, not MD+'s track 11. The slave is held in SDRAM while the 68000 has RV = 1 for MD+.

## The menu (`m92x/src/main.c`; Start held half a second)

RESUME, LIVES and DIFFICULTY, **STAGE** (below) (the DIP switches of MiSTer's `.mra`: the 68000 writes them into the load port, command
0x08; the game reads them at its next start), the cheats of MiSTer's `.mra` (R-Type Leo: INFINITE LIVES, INVULNERABLE,
MAXIMUM POWER; Gun Force II: INFINITE LIVES, INVULNERABLE, INFINITE AMMO, INFINITE TIME - poked at every picture, both
players' with 2 PLAYERS), AUTOFIRE (B repeated), 2 PLAYERS (pad 2), RESTART, STATUS, CREDITS. The core is paused under
it, MD+ stops (the song again on RESUME), the effects stop. A tap of Start is a coin and a start, sent when let go. Nothing
is saved (banks 28-31 are never used; the SRAM is the core's). With fit 7 the pause, the cheats, 2 PLAYERS and RESTART are
greyed out.

## The stage select (the owner, 19:52: "add level loading to the options")

As MiSTer's "Starting Stage" cheats (Gun Force II's `.mra`: type 11, at every frame the byte written only when it reads
the first stage's value): a new game starts at the chosen stage; once it is cleared the byte moves on and the cheat no
longer matches; a game over and a new game start there again.

| | The byte | Found | Checked in MAME (`tools/m0/stage.lua COND=`, the game's music) |
|---|---|---|---|
| R-Type Leo | 0xE21D7, 0 = Area 1 ... 5 = the final area | `stage.lua`: the RAM at two frames of each of the six areas - the only byte equal within each area and +1 from area to area | 2: Area 3's song (0x03) at the start, its boss at 7,488; 5: the final area's (0x0A) |
| Gun Force II | 0xE00B3, 1 = Mission 1 ... 5 | its `.mra` (missions 2-4; 5 measured) | 3: song 0x04 (Mission 3-1's); 5: 0x02 (Mission 5-1's) |

The 32X reads the byte back (the peek, fit 8) and writes it at every picture while it reads the first stage's value.
Menu text: "Ported by MicroNut99" centred near the foot, after CREDITS (the owner, 19:54).

## Fit 8: the core's side (`m92_window.sv` version 0x0101, `m92_cart_top.sv`, `m92_sram.sv`)

| Window (bank 26) | What |
|---|---|
| + 0x40180 / + 0x40182 (read) | pause / run: MiSTer's `pause_rq` (the CPU stops at the next blank; the picture goes on); register 7 bit 2 paused |
| + 0x40184 (read) | the core reset for 16 clocks (the window, the key, the memories kept): the game from its start |
| + 0x50000 + (a << 1), then + 0x4C000 + (v << 1) (reads) | a poke: word a of the CPU's RAM (0xE0000 + 2a), v = {byte enables, byte}: through the writer's SRAM port, ahead of the picture; the SRAM's held CPU word read again after it |
| + 0x70000 + (b << 1) (read) | player 2's inputs (start 2, coin 2) |
| register 8 / 9 (+ 0x40010 / 12) | the peek: the word at the poke's address, read from the SRAM by the window's console port when its lines are idle after each + 0x50000 read; 9 bit 0 busy |

Bench (`tb_cart TB_FX=1`, R-Type Leo, 660 frames): paused from frame 405 to 460 (the read at 400 and 460), the poke at
500 (`ff5a`: the low byte written, the high one kept), the peek at 510 (`ff5a`, not busy), the reset at 600 (the frames from 0 at 604), and 598 pictures
read back through the window, 0 wrong.

Kit `S:\...\RType_Leo_MD-FX\fpga\fit8\build_m92_fit8.bat`. Fit 7 was 97 % (401 logic elements left); fit 8 adds ~100.

## ares (`ARES_32X_TIMING=console`, the m92 model: fit 8 by default, `M92_FIT=7` the older)

R-Type Leo V02: the effects in play (`E50` on the status line, the PWM's level up from the start of play), the menu over
the paused game (screenshot: INFINITE LIVES and INVULNERABLE on), RESUME: the DIP switches written (`0x000001`), the
cheats poked at every picture, MD+ stopped and the song again. Gun Force II V02: the menu (its four cheats), the effects
(`E77`), 30 pictures a second as V01. No SH2 read of the cart but the effects' banks. A green ares run is never a console
pass.

## The kits (`sd_v02` in each game's folder)

`R-Type_Leo_32X_MD+FX_V02.32X` (md5 `701440da...`), `Gunforce2_32X_MD+FX_V02.32X` (`a69199b6...`), their `.cue` and tracks,
`README_V02.txt`, and fit 7's `mega-pro.rbf` until fit 8 is built (then fit 8's, renamed).

## Not known

The effects' level against MD+'s music (one voice at full is half the PWM's width - the owner's ears); the M92 sound
driver's own rules (which effect cuts which) - here a command restarts itself, else a free voice, else the oldest; Gun
Force II's quiet loops end after 3 s (the game's stop command for them is not known); the cheats' second lines with
MiSTer's flag 000001 (R-Type Leo's invulnerability) are poked like the others.
