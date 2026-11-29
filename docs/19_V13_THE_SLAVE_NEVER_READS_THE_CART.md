# 19 - V13: the short horizontal lines - the slave no longer reads the cart (29 Nov 2026)

The owner, 29 Nov 12:51 (V12 on the console: Gun Force II 12-48-07 and 12-49-44, R-Type Leo 12-51-34): "can you not see
the horizontal lines. They've been there every time now" - "Same problem in R-Type. LOOK AT EVERY FRAME".

## What the frames show (Gun Force II, the still title, each frame against the median of its neighbours)

- Short dark dashes, one picture line high, at the picture's left and right ends, 1-3 lines 2 apart, in about one
  frame in two; from frame to frame they move ~100 video lines down the screen. Also in V11's video (02-49-09).
- A wrong stretch is 16 pixels = one 16-byte cache line of the 8-bit picture, and holds the 16 pixels before it
  (`blk 1 got` = `blk 0 want`, `blk 19 got` = `blk 18 want`): one line of the master's copy answered with the window's
  line before - the stale read of Mega Man X's docs/12.
- They are there while an effect sounds (the title's first 2.3 s: 30 of 70 frames) and not after (0 of 90 with the
  sound over); R-Type Leo's title (9 s, still, silent): 0 of 213.

So: the slave's reads of an effect from the cart (every 11.6 ms, a PWM buffer's worth) come between the master's reads
of the window; the window's fetch is late and the master's cache line is the old one. The lines move with the beat of
the two. R-Type Leo's video is its silent demo; in it no such line was found (`tools/m0/video_lines.py` on the still
screens; the play checked by eye on enlarged frames) - the game with sound has the same cause.

## V13

**The slave never reads the cart.** An effect that is not in SDRAM is fed by the master, between two copies
(`sfx_feed`, the main loop; 1,024 samples at its start in `sfx_play`), into a ring of 2,048 samples a voice, which the
slave plays past the cache; a voice not fed yet waits. The preload 192 -> 176 KB for the rings' 12 KB.

ares (console timing, 25 s each, V12 against V13): the sound's level the same second for second, no jump, no trap.

Also in the videos: Gun Force II P29-30 in play (V11: P20), R-Type Leo P29-30 in play, P60 on its title; no click.

## The kits (`sd_v13`)

`R-Type_Leo_32X_MD+FX_V13.32X`, `Gunforce2_32X_MD+FX_V13.32X`, the tracks, fit 10b's `mega-pro.rbf`.
