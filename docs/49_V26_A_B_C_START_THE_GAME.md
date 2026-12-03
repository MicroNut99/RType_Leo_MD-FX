# 49 - V26: A, B or C start the game; START only adds coins (2 Dec 2026)

The owner, 2 Dec 23:22: "Make A B or C start the game. Start is ok for adding coins and going into the options menu.
Start cannot be used to also START the game."

This was his first point of docs/48 ("A B AND C, NO LONGER START THE GAME. START INPUTS A COIN"). V25 answered it
wrongly: it kept START's coin-then-start sequence.

## The buttons (V26)

| button | does |
|---|---|
| START, tapped | a coin, and nothing else |
| START, held half a second | the options menu (as before) |
| A, B or C (X, Y, Z too), pressed while the game holds a credit | that player's start (6 blanks of the arcade's START input), and still fires as before |
| MODE (6-button pad) | a coin (as before) |

The credit count is the CPU's RAM at 0xE003D. In MAME it is 0 on the title, 1-3 after one to three coins, and one less
once a game starts. It is read through the poke port only when A, B or C is newly pressed. With no credit, the buttons
only fire.

With credits left, a press during play sends player 1's start again. In MAME a player 1 start in play does nothing: three
coins, a game started, start pressed three more times in play, and the credits stay at 2 (`cr.lua`).

## Kit

`sd_v26_core0209`: `R-Type_Leo_32X_MD+FX_V26.32X` (md5 `54ef1d3b...`; V25's ROMs and effects, the V26 program), its
.cue, the tracks, core 0x0209's `mega-pro.rbf`.
