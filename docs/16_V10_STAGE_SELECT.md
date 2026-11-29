# 16 - V10: the menu's STAGE starts the game there (29 Nov 2026)

The owner, 29 Nov 01:17 (a 4.5 s video of V09's menu): "Options level select does not work. Start and A buttons only
change the selection" - and "It stopped loading levels on stage 4"; six more videos of V09 R-Type Leo (01:10-01:18).

## The stage select

V09: A / START on STAGE stepped the area like RIGHT; the choice took effect only at the next game the player started
(the stage cheat waits for the stage byte at Area 1), so in a running game nothing happened. **V10: LEFT / RIGHT choose
the area; A / START on STAGE resets the core and, once the game takes a coin, sends a coin and start for player 1 - the
new game begins in the chosen area.** The frames from the reset to the first coin that counts, measured in MAME
(`tools/m0/lsel.lua`, coins at 200-900 frames after the reset): R-Type Leo 450 (400 lost), Gun Force II 750 (600
lost); the program waits 600 / 900 core frames. ares (`M92_REPLAY`, the menu, DOWN x5, RIGHT x3, A): the core reset, the
coin and start sent at 10.8 s; no trap. The menu's title now carries the version.

## The videos

- 01-10-38 / 01-13-10 / 01-14-22 / 01-15-29: Area 1 to Area 2's boss, the menu (cheats on, LIVES 5), Area 2. P 20-30.
  The wrong-colour pictures (docs/15) are still there in Area 1 and Area 2 (one picture in several, whole screen):
  V09's flip() change did not cure them on the console. V10 adds `Z` to the status line: the pictures whose colour
  write ended after the swap's blank (shown when not 0).
- 01-16-49 / 01-18-06: Area 3 to its boss; **after the boss the screen stays black with one red dot and one blue line
  (56 s to the video's end, 15 s+), P60 S60: the core runs, Area 4 never starts.** MAME with the same cheats (infinite
  lives, invulnerable, maximum power poked every frame) starts in Area 3 and goes on to Area 4 (stage byte 3 at frame
  11,626, 4 at 22,201): not the cheats in MAME. Open: the core on the console at that point.

## The kit

`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\sd_v10\` - `R-Type_Leo_32X_MD+FX_V10.32X` (md5 `44d9cc05...`), its
`.cue`, the tracks, fit 10b's `mega-pro.rbf`. A new name: a new save.
