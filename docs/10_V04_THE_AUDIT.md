# 10 - V04: the audit (28 Nov 2026)

The owner, 28 Nov 20:31: fit 9 built - **14,890 logic elements (97 %), 51 of 56 M9K, timing met (no negative slack;
hold +0.125 ns at worst)**, `mega-pro.rbf` md5 `a7b1a316...` - and "audit both projects for errors and any improvements".
Both games are one program (`m92x/`), one core (`fpga/`), one set of tools: read through, each finding fixed or listed.

## Errors found and fixed (V04)

| # | Where | The error | Fix |
|---|---|---|---|
| 1 | `sfx.c` | A voice's place and length were 16.16 fixed point: **an effect longer than 65,535 samples (5.9 s) wrapped** - Gun Force II's whole-length 0x31 / 0x42 / 0x4E / 0x70 / 0x71 (11-20 s, V03) would have ended or jumped early | 20.12 (95 s) |
| 2 | `main.c` menu | RESTART resumed MD+'s old song (the pause's second half) under the game starting again | RESTART stops the song, clears the queue and the fade |
| 3 | `main.c` | The cheats and the stage select were poked once a picture (30-60 a second, never while a picture was cut): the stage byte can be read by the game inside that gap - MiSTer pokes at every frame, and MAME was checked that way | poked at every blank, from the blank's handler |
| 4 | `main.c` pad | Mode was a coin AND "held a second: STATUS", "Mode + X: the copy" - every use of the two also put a coin in, and X is a fire button since V03 | Mode is a coin only; STATUS and COPY (SAFE / FAST) are the menu's |
| 5 | `crt0.s` header | ROM end 0x5FFFFF in a file of 0xB80000 bytes | 0xB7FFFF |
| 6 | `Makefile` | the 68000's part was not built again when the game changed (the board byte, the first line) - only `m92_cart.sh`'s fresh copy hid it | always built again |
| 7 | the kits' README | "fit 7" in its first lines, Mode's old uses | corrected |

## Checked, right

- The poke / peek address: the CPU's RAM is the SRAM's words 0-0x7FFF at `cpu_mem_addr[15:1]`, the even address the low
  byte (`m92.sv` as patched) - as `main.c` computes them.
- The window's decodes against the program's offsets (lock, pause / run / reset, poke, peek, pad 1 / 2, load port words
  0-2 and 0xFF); the 68000's command numbers against `main.c`'s; the effects' file against `sfx.c` (the loop's start,
  the 0x280000 rule, the preload's size); the cart file's packing against `m92_psram.sv` and the bench's chip model.
- RV = 1 is only ever up inside `md_rv` (the master's interrupts off, the slave held): MD+, the DIP switches.
- Nothing of the game in either repository (`git ls-files`): no ROM, recording, picture or effect.

## Known, not errors - for the console to judge

1. MD+ with WAVE tracks; its volume command 0x15 (the 0x21 fade); its 0x14 resume with this `.cue`.
2. The window's lines on the real cart at the SH2's read speed (COPY SAFE primes each line).
3. The status line's white is colour 255: a picture using all 255 colours has one of them white while STATUS is on.
4. While the 68000 has RV = 1 (a few times a song change) the slave's mixing stops: a short hold of the effects.
5. A 0x20 between two effects cuts both (as the arcade); the arcade's own voice rules are not modelled.

## Improvements to weigh (not done)

- **Looping songs without their intro**: MegaSD has "play with a loop offset" (0x1A); if MD+ takes it, each song could
  loop at MAME's measured loop point (docs/03). Needs the console to say MD+ knows the command.
- **Saves** (high scores, the options): one bank, if the owner allows one (rule 3).
- **The sprite columns GA22 drops** on the busiest lines: a small cache in the 5 free M9K.
- **Effects at 22 kHz for R-Type Leo** (its file is 0.6 MB of 3): better treble, twice the cart reads for the rare ones.
- **The ares model**: still a local branch (`tools/ares_m92.patch`); pushing it is the owner's call.

## The kits (`sd_v04`)

`R-Type_Leo_32X_MD+FX_V04.32X` (md5 `98c4449b...`), `Gunforce2_32X_MD+FX_V04.32X` (`d31026e6...`), fit 9's `mega-pro.rbf`,
the `.cue` and tracks, `README_V04.txt`. ares: the menu (17 rows fit), RESTART (MD+ `1300`, the core reset), the looped
hum on and off as V03. **Nothing has run on the console yet.**
