# 48 - V25: START starts the game again; STAGE and RESTART gone from the menu (2 Dec 2026)

The owner, 2 Dec 21:53, with a video of V24 (1 min 43 s):
1. "BUTTONS NO LONGER START THE GAME. A B AND C, NO LONGER START THE GAME. START INPUTS A COIN."
2. "REMOVE LEVEL SELECT"
3. "REMOVE RESTART"

## 1. START put in coins but no game began

In the video the menu has INFINITE LIVES, INVULNERABLE, MAXIMUM POWER and AUTOFIRE on. Each tap of START adds a
credit (CREDIT 1 to 6) and the title stays on PUSH START BUTTON.

Reproduced in MAME. A coin at frame 1,000 and start at 1,100, with the cheats' bytes poked every frame from 300 (on the
title screen):

| poked on the title screen | the game starts |
|---|---|
| nothing | yes |
| all four (INFINITE LIVES, INVULNERABLE x2, MAXIMUM POWER) | **no** (title, CREDIT 1) |
| INFINITE LIVES alone (0xE229A = 6) | **no** |
| INVULNERABLE's two bytes, MAXIMUM POWER's byte | yes |

The cheats are MiSTer's `.mra` bytes, meant for a game in play. On the title screen, INFINITE LIVES' byte stops the
game from starting.

Before V24, a poke was sometimes written at the next poke's address (docs/47), so this byte did not always land. With
V24 every poke lands.

**V25:** the cheats are poked only while the game is in play. The game's state byte is 0xE229D. Its values, seen in
MAME (`stl.lua`):

| value | state |
|---|---|
| 0 | title and attract |
| 9 | the ship's launch |
| 1 | in play (it stays 1 through deaths) |
| 8, 0x0B, 3 | an area's end |

`cheats_poke()` reads that byte each blank (`peek`) and pokes only when it is 1.

MAME with that rule (all four cheats from frame 300):
- At frame 1,400 the game has started (state 9, the launch).
- At frame 2,000 it is in play (state 1) with lives 6 and the invulnerable time 0x60.

## 2. The menu

STAGE and RESTART are removed. The menu is now:

RESUME, LIVES, DIFFICULTY, CONTINUE, DEMO SOUNDS, INFINITE LIVES, INVULNERABLE, MAXIMUM POWER, AUTOFIRE, 2 PLAYERS,
SMOOTH 30, COPY, SCREEN DIAGS, CREDITS.

## 3. Kit

`sd_v25_core0209`: `R-Type_Leo_32X_MD+FX_V25.32X` (md5 `152198cc...`; V24's ROMs and effects, the V25 program), its
.cue, the tracks, core 0x0209's `mega-pro.rbf` (`7b555b36...`).
