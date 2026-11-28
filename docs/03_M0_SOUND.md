# 03 - M0: the game's sound commands, measured in MAME (28 Nov 2026)

The cart has no sound board: the main CPU's commands to it (I/O port 0x00, a byte) go to MD+ (music) and the 32X
(effects). This round finds out what each command is, from MAME, and which track of the owner's soundtrack each
music command plays. Gun Force II was measured in the same runs: its numbers are in GunForce232x_CD-FX's docs/03.

## How (`tools/m0/`, MAME 0.264 from Ubuntu's `mame` package, in Claude's container)

| Tool | What it does |
|---|---|
| `survey.lua` | The sound board alone: at frame 400 the main CPU is suspended (`-debug -debugger none`, `suspend 0`) and a save state taken; each command is played from that state for a set time, MAME writing the sound (`-wavwrite`, 11,025 Hz). A reset of the sound board between commands (port 0xC0) left it silent, so the state is loaded again instead. |
| `survey_ana.py` | Each command's sound from the survey: level, length, still sounding at the end of its 10 s (music) or not (effect). |
| `match_ost.py` | Each music command's first 20 s (log spectrum, 20 a second) slid along the owner's whole soundtrack MP3: the best place, named by the tracklist. |
| `align_ost.py`, `loops.py` | Where each track really starts in the MP3; each music command's loop length from MAME's own waveform. |
| `play.lua` | An unattended game: a coin, start, fire, the stick swept, the .mra's cheats (infinite lives, invincibility) poked from frame 1,200. Logs the commands (C), the sound CPU's answers (R) and the main CPU's reads of them (r). 25 minutes of game time. |
| `replylog.lua`, `sndlog.lua`, `frames.lua` | The attract mode's commands and answers; MAME's pictures for the bench (docs/04). |

The owner's ROM set is good for `rtypeleo` in MAME 0.264 (`-verifyroms`). Nothing MAME wrote is in this repository.

## The commands

256 commands surveyed: **10 music, 2 short jingles, 98 effects, 146 silent**.

| Command | Plays | The owner's track (docs/02) | Match score | When the game sends it (play.lua) |
|---|---|---|---|---|
| 0x08 | 9 s, once | 02 Start Demo | 0.88 | the coin / start |
| 0x01 | loop | 03 Paradise Planet (Area 1) | 0.92 | Area 1 |
| 0x02 | loop | 04 Red-Hot Desert (Area 2) | 0.90 | Area 2 |
| 0x03 | loop | 05 Tropical Forest (Area 3) | 0.91 | Area 3 |
| 0x04 | loop | 06 Floating Continent (Area 4) | 0.88 | Area 4 |
| 0x09 | loop | 07 Inside Of Ruins (Stage 5) | 0.88 | Area 5 |
| 0x0A | loop | 08 Core Of The Planet (Final Area) | 0.88 | the final area |
| 0x05 | loop | 09 Boss | 0.81 | each boss (6 times) |
| 0x0B | ~2 min, once | 10 Ending | 0.96 | the ending |
| 0x06 | 2 s jingle | the first 2 s of 11 | 0.86 | game over |
| 0x0C | loop | 11 Game Over / Name Entry (from +3 s) | 0.80 | the name entry |
| 0x07 | 2 s jingle | not on the soundtrack | - | not sent in this run |
| 0x20 | (silence) | stop | - | between scenes (8 times) |
| 0x21 | (silence) | - | - | 13 times in play (a fade or stop of effects: to find out) |

The game plays the whole soundtrack in order in one run: 0x08, then 0x01 / 0x05, 0x02 / 0x05, 0x03 / 0x05,
0x04 / 0x05, 0x09 / 0x05, 0x0A / 0x05, 0x0B, 0x06, 0x0C, with 0x20 between.

**Effects: 0x28, 0x2F, 0x40-0x9F** (98 sound, 0.15-2.15 s each); the most frequent in play are 0x60 (2,131 times in
25 minutes), 0x4A, 0x7F, 0x7C, 0x9D, 0x5C. The 32X plays them (M5: recorded from MAME one by one, as Mega Man X's).

## The answers: the sound CPU talks back

The main CPU reads an answer (I/O port 0x08, interrupt IR3) from the sound CPU: **0x00 once when the sound CPU
starts, then 0x00 and 0x13 in turn, one to each 0x20** (play.lua: 8 of 8). The core on the cart has no sound CPU, so
it gives these answers itself (`fpga/sim/stubs.sv`'s `sound`). Gun Force II gets no answer in 25 minutes.

## The loops (MAME's waveform against itself)

| Command | Loop | First repeat begins |
|---|---|---|
| 0x01 | 119.96 s | 4.0 s in |
| 0x02 | 119.96 s | 2.9 s in |
| 0x09 | 119.96 s | 15.8 s in |
| 0x0A | 119.96 s | 1.8 s in |
| 0x05 | 125.86 s | (not found within 60 s) |
| 0x0C | 125.86 s | 0.3 s in |
| 0x03, 0x04 | 30 s and 15 s phrases repeat; the whole loop not settled | |
| 0x0B | does not loop | |

MD+'s "repeated" command restarts the whole file, intro included. Cutting each track at its intro + one loop (no
fade) makes the restart land on the loop's start for the tracks whose intro is a few seconds; how it sounds is M5's
to judge. The cuts of docs/02 stay until then. Measured, not heard: Claude cannot listen.
