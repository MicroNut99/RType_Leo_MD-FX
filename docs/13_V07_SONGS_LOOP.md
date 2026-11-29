# 13 - V07: the songs loop from their loop point (28 Nov 2026)

The owner, of "needs the MegaSD manual" for the loops: "WTF?" - rightly: no new MD+ command is needed. MD+'s repeat
(0x12tt) plays a whole file again; so each looping song is given as two files, its intro played once (0x11) and one
loop repeated (0x12), the program switching from the one to the other when the intro ends.

## Where each song loops (`tools/music/mdp_loops.py`, run on the owner's PC: the tracks are his)

The tracks come from the soundtrack's MP3, not MAME: their loops are found in the files themselves. At 11 kHz: a 10 s
probe at 25 s against the rest of the file gives candidate lags; each is scored over everything the file has twice
(so a repeated phrase loses to the song's whole loop); the shortest lag within 0.03 of the best score is the loop;
then to the sample at 44.1 kHz (cross-correlation). An MP3's two passes agree ~0.92-0.98, not 1 (a fixed threshold
of 0.97, the first try, found nothing). Kept: a whole-file score of 0.85 or more.

| Game | Track (command) | Loop | Score | MAME (docs/03) |
|---|---|---|---|---|
| R-Type Leo | 03 Area 1 (0x01) | 119.966 s | 0.87 | 119.96 s |
| | 04 Area 2 (0x02) | 179.956 s | 0.91 | 119.96 s (the soundtrack's take differs) |
| | 08 Final Area (0x0A) | 59.985 s | 0.91 | 119.96 s (two 60 s halves alike) |
| | 11 Name Entry (0x0C) | 31.467 s | 0.94 | 125.86 s |
| | 05, 06, 07, 09 | - | 0.63-0.81 | not kept: no clean second pass in the file |
| Gun Force II | 04 Mission 1 (0x02) | 104.310 s | 0.96 | |
| | 06 Mission 2-2 (0x04) | 157.443 s | 0.98 | |
| | 07 Mission 4-2 (0x0D) | 42.651 s | 0.98 | |
| | 08 Boss (0x0E) | 59.979 s | 0.97 | |
| | 03, 05 | - | none / 0.30 | not kept (03 is 17 s long) |

## The files (`tools/music/mdp_split.py`)

Each kept song: `TrackNNi.wav` = its first 25 s (1,102,500 samples - the score was taken from 25 s on, so the music is
known to repeat from there; the intro needs no exact point), `TrackNNl.wav` = one loop from 25 s, its last 10 ms
blended into the 10 ms before 25 s (the two MP3 passes differ slightly: no click at the join). Appended to the `.cue`
as new tracks (R-Type Leo 12-19, Gun Force II 11-18); the originals keep their numbers.

## The program

`mus_tab` has the intro and loop tracks: the command plays the intro once and sets `loop_at` = now + 1,498 blanks (25 s
at 59.92); `mus_step` sends the loop, repeated, when it comes. The menu's pause (MD+ stopped, then resumed) moves
`loop_at` on by its length; 0x20, RESTART and the next song clear it. ares (MD+ logged): the intro (track 12) at 16 s,
the menu from 28 to 33 s, the loop (track 13, repeated) at 46 s.

For the console to judge: the hand-over at 25 s (MD+'s start of the loop track against the intro's end: a short gap
or overlap), the loop's join.

## The kits (`sd_v07`)

`R-Type_Leo_32X_MD+FX_V07.32X` (md5 `84f2765e...`), `Gunforce2_32X_MD+FX_V07.32X` (`28d69b14...`), the `.cue` (19 / 18
tracks) and tracks with the new i / l files, fit 10b's `mega-pro.rbf`, `README_V07.txt`.
