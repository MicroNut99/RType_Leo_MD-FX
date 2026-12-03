# 43 - the console's audio against MAME's; V21 reads the sound log until two reads agree (2 Dec 2026)

The owner, 2 Dec 17:17, V20 + core 0x0209 (seed 1), 4 min 14 s with DEMO SOUNDS on: "THE TITLE AUDIO STILL ISN'T CORRECT. CHECK
THE REST OF THE AUDIO AGAINST THE REAL THING PLEASE".

## 1. The reference

MAME 0.264, `rtypeleo` (the owner's set), the default DIP switches (Demo Sounds on), 260 s from power-on: `-wavwrite` at
48 kHz, a snapshot a second, and every sound command the main CPU writes (port 0x00, with its time: `cmdlog.lua`) and every
I/O write (`iolog.lua`) - the work folder's `mame/ref/`. The console's sound: the video's track, mono 48 kHz.

Aligned on the sound itself (16 bands, 100-5,500 Hz, 20 ms; each 3 s of the console searched over all of MAME's): from the
RESTART on, **the console is MAME + 47.60 s, drifting 0.17 % slower** (47.88 s at the end) - every demo, title and
high-score screen lands where MAME's does. The console is 12.5 dB quieter (the capture's level).

## 2. What matches

- The title: the two chimes (command 0x6d, 63.93 s and 65.68 s in MAME) and the whoosh (0x56, 70.00 s) at the same times,
  the same lengths and envelopes (both cart effects, through core 0x0209's buffer).
- The demos: the same events at the same times (shots 0x5c / 0x5e / 0x7f, 0x7c ...) with the music under them.

## 3. What does not

1. **Effects where MAME has none.** After the first demo MAME goes silent at 52.75 s and stays silent over the BEST PILOTS
   screen until the title's chimes (no command between 52.12 s and 63.87 s). The console plays four bursts of the demo's
   shot sounds there (100.94, 102.50, 103.30, 103.88 s = MAME 53.3-56.2 s), as the names are typed. With no command from
   the game, they can only be old commands played again: `mus_step` read the log's write pointer (register 3,
   + 0x40006) once, and the console's window read can give a stale word (docs/16: the palette's stale first read). A wrong
   pointer ahead of the 32X's own replays up to 511 old commands at once - and the commands after it are skipped until the
   pointer comes round (the onsets MAME has and the console lacks, 14 in 3 min).
2. **Less treble.** Level-matched on 100-3,200 Hz, the console is 8-17 dB below MAME above 3.2-5.5 kHz in every effect
   (title chimes -13 dB at 3.2-5.5 kHz, -17 dB at 5.5-12 kHz; the demo's mix -8 / -17 / -19). The effects file is MAME's
   own samples at 22,050 Hz (`M9FX`, 98 effects, 1,268,042 bytes, 196,536 in SDRAM); the loss is after them - the 32X's PWM
   and its output's filter, the same for the MD+ music. Not changed in V21 (a treble boost in the effects file would be a
   choice: it raises their 8-bit hiss with them).

## 4. V21 (program only; core 0x0209)

`mus_step`: the write pointer read until two reads agree (four tries); a pointer more than 64 ahead not believed (the game
sends a few a picture) - three in a row and the 32X takes the log as it stands, replaying nothing; each entry read until
two reads agree.

Kit `sd_v21_core0209` (V21 + core 0x0209 seed 1, `mega-pro.rbf` `7b555b36...`, the file `40ef51aa...`).
