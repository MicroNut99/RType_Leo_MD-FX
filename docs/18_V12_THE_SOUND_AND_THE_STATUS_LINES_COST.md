# 18 - V12: the clicking sound, and the pictures the status line cost (29 Nov 2026)

The owner, 29 Nov 03:21 (a video of Gun Force II V11, 02-49-09, and the six R-Type Leo V09 videos again): "screen looks
better but the audio is fucked up ... analyse these videos for glitches and for any other data that would help increase
fps. look at every damn frame".

## 1. The sound: the breadcrumbs lay inside the sound buffers

The video's sound: a click every 23.2 ms from the moment the program starts (a spike of ~340 of the capture's ~400 peak),
the same on the black screen, the title and in play. ares gives the same click (`--wav`: a jump every 1,107 samples of
48 kHz) for Gun Force II V09 and V11, none for R-Type Leo.

23.2 ms is two of the slave's PWM buffers (2 x 256 samples at 22,041 Hz). **The breadcrumbs of docs/14 (V08) are six
words at a fixed address, 0x0603A000; since V05's 192 KB preload the program's variables reach 0x0603B550** - in Gun
Force II's build `eng_buf` (the PWM buffers) starts at 0x06039FF4, so the crumbs are samples 3-8 of buffer 0, written
after each mix; in R-Type Leo's they are in `mix_s` (the mix's sums, 0x06039C84), written by the master at any moment:
wrong samples now and then, no steady click. `m92x.elf` in the repository's folder was an old build (the kit's is made
in a temporary folder): its addresses said nothing was wrong.

V12: the crumbs at 0x0603D000, and the linker script refuses a program that reaches them. ares, 25 s each: no jump.

## 2. The videos, every frame (`an.py`: each captured frame against its neighbours)

| Video | Frames | Wrong-colour frames (a frame unlike both neighbours, which are alike) |
|---|---|---|
| R-Type Leo V09, 01-10-38 ... 01-18-06 | 15,154 | 887 |
| Gun Force II V11, 02-49-09 | 1,741 | 1 (frame 686: the title's own fade) |

V11's palette read cured the colours in Gun Force II. Its `Z` rose by 2 with every picture, also on a still screen:
on the console a single read past the cache of a window line's first word is wrong on every picture (the old line's
word); a second read is right. V11's palette passes never agreed (7 passes a picture, the last one kept: up to 32
colours could still be the neighbour line's). **V12: each palette word read three times running - the second is kept,
the third checks it.** The line table's check only with COPY FAST (the primed copy reads each line's first word twice
already).

## 3. The frames a second

The status lines: Gun Force II `P20 S60 C30/30 B35` (in play 100 new pictures in 150 captured frames, held 3 blanks
each, steady); R-Type Leo `P24-32 C24/25 W28`. A 30 ms copy fits two blanks (33.3 ms) and a 24 ms copy always does: more
than 3 ms (Gun Force II) and 8 ms (R-Type Leo, some pictures) went somewhere else. **The status line itself**: its text
was made for every picture - for run pictures 2,560 pixels turned into runs whenever a figure changed (the effects'
count: many times a second in play), for 8-bit pictures a box and 40 letters drawn word by word. ares, the same replay:

| | V11 | V12 |
|---|---|---|
| R-Type Leo, Area 1 | P32, copy 16 ms | **P59**, 0 + 15 + 0 ms |
| R-Type Leo, the title | | P60, 0 + 8 + 0 |
| Gun Force II, Mission 1 | P30, copy 22 ms | P30, 0 + 21 + 0 |

V12:
- The status text is made once a second; 8-bit pictures get it from a drawn copy (1,280 words).
- 8-bit pictures: the lines under the status box are not copied (8 of 224, 17 with FULL).
- The palette: 3 reads a colour (V11: 7 passes).
- The line reads `C a+b+c`: the last second's mean milliseconds from the swap to the lock, of the copy, and from the copy
  to the swap's request (`L`, = S - P, is gone).

On the console the copies are 24 ms (R-Type Leo, runs) and ~29 ms (Gun Force II, 8 bits): two blanks a picture, 30 a
second, is what V12 should give in both; that is for the console to show.

## The kits (`sd_v12`)

`R-Type_Leo_32X_MD+FX_V12.32X` (md5 `7d7281c5...`), `Gunforce2_32X_MD+FX_V12.32X` (`c2d62b84...`), the tracks, fit 10b's
`mega-pro.rbf`. A new name: a new save.
