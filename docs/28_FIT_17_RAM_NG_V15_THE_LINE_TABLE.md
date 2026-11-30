# 28 - fit 17 fails R-Type Leo's RAM test; V15: the line table (29 Nov 2026)

## 1. Fit 17 on the console (the owner, 20:42-20:59, three videos)

- **R-Type Leo, two starts** (`2026-11-29_20-59-17`, `20-59-58`, every frame): the core starts (CORE 010A), the game's
  garbage screens, then its self test stops at **WORK RAM BYTE CHECK NG / WORK RAM WORD CHECK NG** (ROM TEST OK), both
  times. Fit 17 (fit 16 + a write never in the clock after a write, docs/26; seed 3) breaks the CPU's RAM on the console;
  the bench (`tb_cart`) passed it. Fits 11, 12, 13 and 17 - every core that changed the SRAM's writes or pins - failed
  this test on the console; fit 10b never has. **Rule from here: no core change to the SRAM's write path.**
- **Gun Force II** (`20-42-07`, 1,643 frames, all looked at): boots, self test, title, play as before (P29-30); the long
  lines still there: frame 1139 a light line across the whole width (picture line ~130), frame 1196 a yellow / black
  dashed line over the left two-thirds (line ~51), the smoke in 1196 blue-spotted. One frame each.
- The kits: `sd_v13_fit17` (and fits 12, 13) moved to each game's `_to_delete`; `sd_v13` (fit 10b) is the working one.
- `fpga/rtl`, `fpga/mapper` are fit 10b's sources again (`df020e6`). Fits 14-17 stay in git history (docs/23-27).

## 2. The long lines: a line table word, not the core's drawing

Each line is one picture line, wrong for one picture, from somewhere along it to the edge - in Gun Force II's packed
pictures (8 bits a pixel, 160 words a line) one wrong pixel word could only spoil 2 pixels, so a whole line means the
32X's **line table** (the picture's first 224 words: where each line starts) held a wrong word for that line: the line
is shown from another place in the frame buffer (1139: a sky line among the trees; 1196: a line through the planks).
The window's first read of a line can come back as an old word (docs/16-18: the palette, read three times since V12).
V11 checked the line table again only without the primer (`K`); the kits run primed (`P`), so it was never checked.

The bench (`tb_cart`, `TB_CONSOLE`, instrumented this round: clocks from each picture read's start until the window
holds the word) has every one of 29.6 million (Gun Force II) and 23.0 million (R-Type Leo) picture reads ready at once:
the stale word is the console's bus timing, which the bench does not model. Not proven - inferred from the pictures.

## 3. V15 (program only, fit 10b's core)

- **Packed pictures: the line table is fixed** (line y = 0x100 + 160 y): written by the program after the copy, never
  taken from the window. Gun Force II's long lines (all its play pictures are packed) cannot come from it any more.
- **Run-length pictures: the line table read again past the cache** (two reads a word, `M_P`), primed or not; a word
  that differs is put right and counted in Z.
- Tried and not kept: each run-length line's runs summed (320 pixels) and a wrong line read again - 22 ms more a picture
  in ares (R-Type Leo P30 -> P20). A wrong run word inside a line can still shift the rest of that line in R-Type Leo.
- ares (`everdrive` timing, fit 10's recordings): R-Type Leo C 22 ms (21 before), P30; Gun Force II C 31 ms, P30; Z 0, no
  traps. Kits **`sd_v15`** in both game folders: V15 + fit 10b's `mega-pro.rbf` (36ab15c1...), the music as V13's.
