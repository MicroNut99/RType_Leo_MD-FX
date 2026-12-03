# 50 - V27: A, B and C start the game after the demo too (2 Dec 2026)

The owner, 2 Dec 23:41: "THE A, B AND C BUTTONS STOP WORKING AFTER THE FIRST DEMO PLAYS."

## Why

V26 sent a start for A, B or C only when the game's credit count (0xE003D) was above 0. It read that count through the
poke port's peek. The peek read register 8 (the word) and register 9 (busy) once each.

A single window read on the console can give the previous read's value:
- docs/16: the palette is read three times a word for this reason.
- docs/43: the sound log's pointer.

The peek's word then reads as the busy register's 0. From the first demo on, the cheats' state peek runs every blank
(docs/48). That is most likely why the credits read 0 from then on, and no start was sent. This is not measured on the
console.

## V27

- **A, B or C send a start on every new press, with no read of anything.** In MAME:
  - a start with no credit does nothing (frame 1,300);
  - a start in the attract demo with a credit begins a game (state 1 -> 9, the credit used; `dmst.lua`);
  - a start in play does nothing (docs/49, `cr.lua`).
- **`peek()` reads both registers twice (`M_P`)**, and the word again until two reads agree.
- **The cheats are poked only in a game a player started.** The attract demo is state 1 too, but it never passes the
  ship's launch (state 9). `cheats_poke()` notes 9 and forgets at 0. Before this, the demo was played with the cheats on.

## Kit

`sd_v27_core0209`: `R-Type_Leo_32X_MD+FX_V27.32X` (md5 `c23dc5ea...`; V26's ROMs and effects, the V27 program), its
.cue, the tracks, core 0x0209's `mega-pro.rbf`.
