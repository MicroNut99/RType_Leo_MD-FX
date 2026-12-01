# 09 - V03: the list of what was missing, worked (28 Nov 2026)

The owner, 28 Nov 20:07 (fit 8 built: **14,841 logic elements (96 %), 51 of 56 M9K, timing met, +3.948 ns at 40 MHz**,
its `.rbf` in the `sd_v02` kit): "Continue working all the problems".

| Problem (V02) | What was found | V03 |
|---|---|---|
| Which 224 of the 240 lines | MAME's pictures in play (`tools/m0/frames.lua` + `play.lua`): **R-Type Leo's score, lives and "1P- / HI-" line are on lines 224-239 - V01/V02 cut them** | **fit 9**: the picture's first line is the load port's word 2 (0-16, 8 until written); the 68000 writes 16. Bench (`TB_TOP=16`, 1,200 frames with the pause, poke, peek, reset): 598 pictures read back, 0 wrong |
| More than 255 colours (the fixed palette) | MAME every 20 frames to 1,200 and through the play: only the boot's RAM test screen (950 colours) - the title and play stay under 255 | nothing to change: the fixed palette covers the RAM test and the 32 pictures after it |
| R-Type Leo's 0x21 | MAME: the song fades out over ~7 s (0x21 at frame 463: level 4,400 -> 380 at 800 -> 13 at 1,000); effects untouched | the 32X sends MD+'s volume (0x15vv) down in 16 steps over 7 s, full again at the next song. **0x15 is MegaSD's command; MD+ taking it is not proven** - if not, the song simply plays on until 0x20 as in V02 |
| 0x20 and the effects | MAME: 0x20 silences the effects too (0x9C at 9,700 -> 0) | 0x20 stops MD+ and every effect |
| The menu's music | MD+ was stopped and the song started again from its beginning | MD+'s 0x1400 (resume, Super Hang-On FX on the console): the song goes on where it stopped |
| More DIP switches | the `.mra`: bit 5 Allow Continue, bit 6 Demo Sounds | CONTINUE, DEMO SOUNDS in the menu (from the game's next start) |
| The 6-button pad | X, Y, Z did nothing | X = A (shot repeated), Y = B (shot), Z = C (button 2) |
| Speed | the copy is the cart bus: ~0.6 us a word; R-Type Leo's busy pictures take ~16 ms - a picture shown one blank, the next two: the motion jerks at 44-58 a second | **SMOOTH 30** in the menu: each picture held two blanks - an even 30 (ares: P30 steady, every time). Off by default |
| Saves | the SRAM is the core's; banks 28-31 are never used (CLAUDE.md rule 3) | still none - only with the owner's word on a bank |

Not changed (no way known yet): the copy's speed itself; GA22's dropped sprite columns on the busiest lines (0.13 % in
R-Type Leo; a cache needs M9K - 5 are left); effects at 11 kHz (3 MB of windows); music loops restarting with the intro
(MD+ repeats the whole file).

## Fit 9

`S:\...\RType_Leo_MD-FX\fpga\fit9\build_m92_fit9.bat` = fit 8 + the picture's first line (`m92_writer.sv` `top`,
`m92_window.sv` word 2, version 0x0102). V03 runs on fit 8 too, with R-Type Leo's score line cut as before.

## The kits (`sd_v03`)

`R-Type_Leo_32X_MD+FX_V03.32X` (md5 `e964c312...`), the `.cue` and tracks,
`README_V03.txt`, fit 8's `mega-pro.rbf` until fit 9 is built.
