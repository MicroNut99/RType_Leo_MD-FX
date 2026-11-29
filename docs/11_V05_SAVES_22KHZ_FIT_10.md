# 11 - V05: the saves, R-Type Leo's effects at 22 kHz, GA22's column cache (fit 10) (28 Nov 2026)

The owner, 28 Nov 20:41, of docs/10's list: "No saves <<< what why?" - then "All games can save. Go back to bootcamp"
(and krikzz's mega-ed-pub, Dracula X: "almost all of the EDCD games save to the SDCard"); yes to 22 kHz effects, the
sprite cache and songs that loop without their intro; "update ARES with the 64 KB RAM and any new CORE information".

## 1. The save

Why there was none: CLAUDE.md's rule 3 (banks 28-31 never used) and V01's note that the cart's SRAM is the core's. Both
were read too widely. **Bank 31 is the EverDrive's battery RAM, its own chip** (krikzz's `everdrive.sv`: `ram3` / the
`BRM_*` pins; the core has `ram2`, the SRAM chip - `fpga_pro/top.sv`), which `map_ssf` (unchanged in every fit) shows in
any window set to bank 31, written with W on. The EverDrive's OS keeps it on the SD card as
`MEGA/gamedata/<the .32X's name>/bram.srm` when the header declares save RAM (the BootCamp's docs/14 and its
"Saving to the Mega EverDrive PRO's SD card" note; Mega Man X's cart build, its docs/16, the same way). Rule 3 now
says so in both repositories.

**The header** (`src/crt0.s`): `RA`, 0xF8 0x20, 0x200001-0x23FFFF (the BootCamp's range, Mega Man X's).

**The 68000** (`src-md/crt0.s`): in its start's RV = 1 window (the SH2s still waiting) window 7 = bank 31, its first
256 odd bytes into `sav_buf` (its RAM), window 7 = bank 14 again (the effects). Three commands: 0x0A (COMM2 = an
index: COMM2 = the byte), 0x0B (COMM2 = index << 8 | byte: into `sav_buf`), 0x0C (`sav_buf` into bank 31: RV = 1,
CTRL0 = 0xA000 - P and W -, window 7 = 31, the 256 odd bytes, window 7 = 14, W off, RV = 0; through `md_rv`: the master
in SDRAM with its interrupts off, the slave held). They are tested before the command ranges (a first build put them
after, where everything above 0x09 ends in "unknown": ares showed nothing saved).

**The record** (`src/main.c`), 256 bytes: "M9S" + the game ('1' R-Type Leo, '2' Gun Force II), version 1, flags (bit 0:
the high scores are in it), the options at 6-15 (LIVES, DIFFICULTY, CONTINUE, DEMO SOUNDS, AUTOFIRE, 2 PLAYERS,
SMOOTH 30, COPY, STATUS, the cheats as bits), the high-score bytes from 16, the sum of bytes 0-253 at 254 and its
complement at 255. Anything else reads as no save. Not saved: STAGE (a choice for one game).

**The options**: read before the core starts; the DIP switches sent to the load port then (the game reads them at its
start), the rest set. Saved when the menu closes with any of them changed.

**The high scores, as MAME's hiscore plugin keeps them** (`plugins/hiscore/hiscore.dat`):

| Game | hiscore.dat | Ready (MAME, the attract mode) |
|---|---|---|
| R-Type Leo | 0xE221E, 0x38 bytes (first 0x40, last 0x20); 0xE2256, 3 (0x40 .. 0x01); and 4 bytes of video RAM, 0xDC148-0xDC154 | from frame ~500 (a RAM test pattern at 100-200, zeros at 300) |
| Gun Force II | 0xEA5AE, 0x4B bytes (first 0x00, last 0xA6) | from frame ~700 |

The poke port reaches the CPU's RAM only, not video RAM: **measured in MAME** (0xE2256 set to 99 99 99 at frame 600),
the HUD draws "HI- 9999" from 0xE2256 when it appears (frame ~1,400), so R-Type Leo's four video RAM bytes are drawn
by the game from what is put back. The master SH2, every half second (`hs_step`): until the table is ready, it
looks; once it has seen it **not** ready since the core's start or reset (the RAM test: never from what the SRAM held
before) and then ready, it pokes the saved bytes in and keeps a copy; after that it reads the table and saves a
change once it has stood 3 s. RESTART does it all again after the core's reset. The peeks and pokes are made with the
master's interrupts off (the blank's cheats use the same port).

**ares** (the model's game RAM, section 4; `--ramcart <file>` keeps the cart's 16 MB between runs, bank 31 with them):

| Run | What the model's RAM did | Result |
|---|---|---|
| R-Type Leo 1 | blank, MAME's frame 300 at 1 s, frame 800 at 4 s, a new top score at 14 s (99 99 09 "CLAUD") | the record written at 17 s: `4D 39 53 31 01 01`, the options, the table, the sum |
| R-Type Leo 2 | the same without the new score | 59 pokes at 4.5 s: the "CLAUD" table back, nothing saved again; status `V0H` |
| R-Type Leo 3 | menu: LIVES to 2, B | saved on leaving; the next start's core gets DIP 0x000001 before it starts |
| R-Type Leo 4 | menu: RESTART | the core reset, the RAM test again, the table put back again (118 pokes in all), nothing saved |
| Gun Force II 1, 2 | frames 300 / 900, a changed table at 10 s | saved; then 75 pokes, the changed bytes back |

The save's file on the card is named after the `.32X`: **a new version's name is a new save** (Mega Man X found the same).

## 2. R-Type Leo's effects at 22,050 Hz

`sfx.c` already took the rate from the file's header (its step = rate / 22,041 Hz). The 98 effects recorded from MAME
again (`tools/sfx/rec22.sh`: as `rec.sh`, each recording cut to start at frame 380 as it is written - the container's
disk; `m92_sfx.py` `SFX_FROM=10`) - **at 11,025 Hz they make V04's file byte for byte** (the recording checked) - then
at 22,050 Hz with no averaging: **1,269,372 bytes** (V04: 635,344). The SDRAM preload 160 -> 192 KB (`PRE_MAX`; the
program and its buffers end at 0x06038A70: 27 KB below the master's stack at 0x0603F800): 25 effects, 91 % of the play log's sends (at 160 KB: 88 %;
V04 at 11 kHz: 96 %). ares: 74 effects started in 30 s of play, no trap. Measured on MAME's own recordings: they carry
~1 % of their energy above 5.5 kHz, so what changes is mostly the 11 kHz version's steps, little new treble. Gun
Force II's file stays at 11 kHz (3.05 MB of the 3 MB of windows already).

## 3. GA22's column cache (fit 10)

Docs/06: GA22 lost 3,271 sprite columns of 2.4 million (0.13 %) on the busiest lines - a column is a 64-bit PSRAM read,
~27 clocks of 40 MHz with the tiles and the CPU around it, so ~94 fit a line (2,544 clocks) and the busiest need up to
100. `ga22_cart_patch.py` now puts a **direct-mapped cache of 256 columns** in front of the fetcher: index the column
address's bits 10-3 (the row and the code's low 4 bits), tag bits 24-11 and a valid bit, 64 bits of data - 256 x 15 and
256 x 64 bits, **3 M9K** (5 were free) -, filled from the PSRAM's answers (the ROM never changes), cleared after a reset
(256 clocks; every look a miss meanwhile). A hit: 3 clocks; a miss: 2 more than before.

And a hazard the cache would have made lasting: on a new request `m92_psram.sv` starts a channel again while a chip may
still be reading the old request's word, which then lands in the new one. A fetch a new line cut off mid-read (only on
a line that was dropping) could so take one wrong word - drawn once before; kept for ever in a cache. Now such a
fetch's answer is waited for (`f_drain`) before the next is asked.

**The bench** (`tb_cart`, the whole cart core with the PSRAM model, `TB_PLAY=1 TB_CONSOLE=1`, 1,500 frames; fit 9's
GA22 against fit 10's):

| | Columns drawn | From the cache | Dropped (counted) | PSRAM sprite reads | Pictures read back |
|---|---|---|---|---|---|
| R-Type Leo, fit 9 | 2,427,156 | - | 3,271 | 2,427,722 (27.4 clocks) | 1,497: 0 wrong |
| R-Type Leo, fit 10 | **2,631,619** | **1,804,197 (68.6 %)** | **0** | 827,422 (25.4 clocks) | 1,497: 0 wrong |
| Gun Force II, fit 9 | 2,185,161 | - | 0 | 2,185,161 (27.4) | 1,327: 0 wrong |
| Gun Force II, fit 10 | 2,185,105 | 5,665 (0.3 %) | 0 | 2,179,440 (25.6) | 1,327: 0 wrong |

**What the drop counter missed**: it counted only the columns in flight when a line ended, not the ones the scanner
had not reached (it waits for the fetcher). R-Type Leo with the cache draws **204,463 more columns** in the same 1,500
frames - fit 9 drew ~7.8 % fewer than MiSTer's GA22 (2,631,683 reads in the reference run below), not 0.13 % fewer
(docs/06's figure was this counter's). Gun Force II's counts agree with and without (none to lose: its repeats are a
frame apart, past 256 columns, so its cache rarely hits; R-Type Leo's sprites repeat within lines and between
neighbours). "0 wrong" above is the window against the core's own picture: it says nothing of the sprites.

**Against MiSTer's core as it is** (the docs/04 bench, `tb.cpp`: a hash a frame; the reference build, then the cart's
GA22 with and without the cache; R-Type Leo, the same scripted play, 1,500 frames):

| Build, timing | Frames different from MiSTer's |
|---|---|
| the cache, MiSTer's SDRAM timing | **0** - the cache's data is right |
| the cache, the cart's PSRAM (`TB_PSRAM=21`: 175 ns a word) | 107 |
| no cache (fit 9's GA22), the same PSRAM | **the same 107** |

The 107 are the start-up screens - frames 276-291 (the RAM test's noise, which depends on timing: looked at), 376, 495,
514-601 - and frame 703, 10 pixels of one line of the title's logo as it appears; **the play (frames 704-1,500) is equal
to MiSTer's in every frame, with or without the cache**. So the ~7.8 % of columns fit 9 does not draw change nothing
on screen in this run (sprites parked off the visible lines, inferred), and the cache changes no picture here. It is
kept for fit 10: it makes the count MiSTer's, which matters only where a visible line has more columns than ~94 (busier
moments than these 13 s of Area 1); `--nocache` makes fit 10 without it if the fit's timing needs the room.

## 4. ares (MicroNut99/ares_android, the `m92` model)

The owner's word: the model goes into ares. `m92fx_board.h`:
- **The game's RAM, 64 KB** (0xE0000-0xEFFFF): blank at the core's start and reset, the pokes written into it, the peek
  answered from it (the even byte the low half, as the core); `M92_RAM=<s>:<file>,...` loads a MAME dump of
  0xE0000-0xEFFFF at that second of the core's time (the game writing its RAM, which the replay has not).
- **The fits**: `M92_FIT=7|8|9|10`, default 10 (version 0x0103); fit 9's load port word 2 (the picture's first line)
  taken and shown.
- **The save**: the 68000's writes to bank 31 are the save (the battery RAM's own chip), not a trap; counted.
- `M92_TRACE=1` also shows the peeks (the first 8, then at powers of two) and each RAM load.

Committed on the `m92` branch (`db985a0`, with the release notes' v1.15 entry); `tools/ares_m92.patch` is the
branch against ares_android's main (5 commits).

## 5. Songs without their intro

MD+'s commands are run by the cart's MCU (`mdp.sv` passes each word on), whose firmware is not public; the BootCamp and
the other ports know 0x11 / 0x12 / 0x13 / 0x14 / 0x15. Terraonion's MegaSD developer manual (MD+ follows the MegaSD's
commands) names the rest; its link needs the owner's go to be read from here. Open.

## The kits (`sd_v05`)

`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\sd_v05\` - `R-Type_Leo_32X_MD+FX_V05.32X` (md5 `3573c90a...`), and
`...\GunForce2\sd_v05\` - `Gunforce2_32X_MD+FX_V05.32X` (`62d0432f...`); the `.cue` and tracks, `README_V05.txt`, fit 9's
`mega-pro.rbf` (V05 needs nothing of fit 10: the save and the effects are the 32X program's). ares: both boot, no trap.
