# 15 - V09: the wrong colours in play (29 Nov 2026)

The owner, 29 Nov 01:05: two videos of V07 Gun Force II on the console (172 s and 229 s: the menu, the attract, Mission
1 to its boss, TARGET 1 DESTROYED, the assessment, the menu again) - "analyse every frame and fix".

## What the videos show

- **The menu works** (V07): every option set, "SAVED: OPTIONS, HIGH SCORES", RESTART (the game from its start), the
  menu again after the assessment. Mission 1 played through to the assessment (the cheats on); P 20, S 60, copies of
  29 ms (8-bit pictures, B35); the assessment P 30 (runs, W 22, copies 18-21 ms).
- **The fault: one video frame in three in play shows the picture in another picture's colours** (the shapes right, the
  colours scrambled), sometimes with its top lines right. Frame by frame (82-84 s, every frame): frames 2, 5, 8, 11,
  14 ... - every 6 fields, i.e. one picture in two at P 20 (a picture 3 fields). Throughout both videos' play; not on
  the menu or the assessment (still colours).

## Why

`flip()` asked the 32X to swap the frame buffers, waited for the swap (FS read back), then for the blank's interrupt
(`gTicks`), and the caller then wrote the new picture's colours into CRAM. A swap asked for during the picture happens at
the next blank's start, with that blank's interrupt: the colours go in that blank. **A swap asked for during a blank
happens in that blank, whose interrupt has already come**: the wait then lasted a whole field and the new picture was
shown for one field with the old picture's colours (with an 8-bit picture each picture has its own 255 colours). Where a
copy ends against the blanks decides it: here one picture in two. ares takes the swap at the next blank either way, so
it never showed.

## The change

`flip()` waits for the blank to end (VBLK 0) before it asks for the swap: the swap is then always at the next blank's
start, the colours written in that blank. A copy that ends in a blank waits for the next one (at most a field, ~8 % of
pictures). ares: Gun Force II P 30 as before, R-Type Leo's title P 60, no trap.

## The kits (`sd_v09`)

V09 = V08 (the 68000 never takes an interrupt, breadcrumbs) + this. `R-Type_Leo_32X_MD+FX_V09.32X` (md5 `f7f14d56...`),
`Gunforce2_32X_MD+FX_V09.32X` (`6c86322b...`), the `.cue` and tracks, fit 10b's `mega-pro.rbf`, `README_V09.txt`.
