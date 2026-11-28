# 02 - The music, as MD+ tracks (28 Nov 2026)

The owner put the soundtrack in the work folder: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\music\`
(one MP3 of 28:47, 44.1 kHz stereo, ~122 kb/s, plus `tracklist.txt`, ten start times). `tools/split_md.sh` cut it into
one WAV a track and wrote the `.cue` MD+ reads, in `music\mdplus\` (never in this repository: `.gitignore`).

| Track | From - to | Length | Name (the tracklist's) |
|---|---|---|---|
| 01 | - | - | data (150 blank sectors: a CD's track 1, so the numbers are a disc's) |
| 02 | 00:00-00:08 | 8 s | Start Demo |
| 03 | 00:08-04:10 | 242 s | Paradise Planet (Area 1) |
| 04 | 04:10-08:10 | 240 s | Red-Hot Desert (Area 2) |
| 05 | 08:10-12:40 | 270 s | Tropical Forest (Area 3) |
| 06 | 12:40-15:10 | 150 s | Floating Continent (Area 4) |
| 07 | 15:10-19:10 | 240 s | Inside Of Ruins (Stage 5) |
| 08 | 19:10-23:09 | 239 s | Core Of The Planet (Final Area) |
| 09 | 23:09-25:17 | 128 s | Boss |
| 10 | 25:17-26:37 | 80 s | Ending |
| 11 | 26:37-end | 130 s | Game Over / Name Entry |

`music\mdplus\RTYPELEO.cue` + `Track01.bin` + `Track02.wav`-`Track11.wav` (299 MB). The format is ares's MD+ model's
and the console's (README-CD32X.md of ares_android, "MD+"): FILE ... WAVE, TRACK nn AUDIO, INDEX 01. On the SD card the
`.cue` takes the ROM's name (`<rom>.32X` + `<rom>.cue`) when there is a ROM.

**Not known yet:**
- The cuts are to the second (the tracklist's precision): a track can start or end up to a second off its tune. A
  looping track's loop point is not in the file; MD+'s repeat (`0x12tt`) restarts the whole WAV. Measured when the
  game plays them (M5), trimmed then if needed.
- Which of the game's sound-board commands is which track: M0 (the commands recorded from MAME) gives that table.
- The volume against the 32X's effects: M5.
