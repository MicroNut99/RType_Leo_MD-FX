# 17 - V11: the wrong colours - the palette read word by word, past the cache, until it agrees (29 Nov 2026)

The owner's V09 videos (01-10-38 ... 01-18-06), the status line read frame by frame at the bad pictures (01-14-22,
2.8-4.4 s, every frame): `P32 S61 C24/25 W28 L27 X4 F116 P M+ E11` on every frame, the bad ones and their neighbours
alike - no picture cut, no fixed palette, the same copy time. So not the swap's timing (docs/15's guess, V09): the
colours read are wrong. Mega Man X CD32X found the same on the console (its docs/12): the window answers a line's first
word from the old line when its fetch is late (here the core's own RAM is in the same SRAM, so its fetches wait more),
and one palette word wrong recolours the whole picture - the shapes right, the colours another picture's or a band.

V11 (both games):
- **The palette** is read past the cache, word by word, then read again until two passes agree (at most 6 more).
- **The line table** (the picture's first 224 words) is read again past the cache after the copy; a word that differs
  and reads the same twice replaces the copied one.
- `Z` on the status line: pictures that needed either (since the start; not shown while 0). A video of the status line
  says how often it happened.
- With V10's stage select (docs/16).

ares (console timing): R-Type Leo in Area 1 `P32 S61 C16/16 W25`, Gun Force II Mission 1 `P30 B35`, colours right, no
trap, no `Z` (ares's window is never late). Kits: `sd_v11` in both game folders (R-Type `825e0c31...`, Gun Force II
`57c6395d...`), fit 10b's `mega-pro.rbf`.
