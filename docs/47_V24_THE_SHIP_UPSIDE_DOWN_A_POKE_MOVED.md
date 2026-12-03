# 47 - V24: the ship upside down and backwards - a poke written at the next poke's address (2 Dec 2026)

The owner, 2 Dec 20:03-20:09, with a video of the ending (V23) and a picture from the desert (V22): "THE SHIP IS UPSIDE
DOWN AND BACKWARDS", "WHITE, UPSIDE DOWN AND BACKWARDS", with a picture of how the ship should look.

## 1. What the console shows

The player's ship is turned 180 degrees: the canopy is at the back and the engine flame at the front. This was in
both clips. MAME's ending, with the same cheats poked every frame (INFINITE LIVES, INVULNERABLE, MAXIMUM POWER), has the
ship the right way round (`tools/m0/play.lua`, area 6: the ending at frame ~17,600).

## 2. Found in the bench

`tb_cart` with `TB_POKES="E229A=06,E286A=60,E27FD=80,E2855=38"` (new, docs/46-47):

| when the 32X pokes | the ship |
|---|---|
| at the frame's end (`TB_POKES` alone) | right way round, as MAME |
| at a line that moves each frame, as the 32X's blank falls on the console (`TB_POKE_LINE=1`) | **turned 180 degrees** (frame 1,900), as the console |

The poke port (fit 8, `m92_window.sv`):
- A read of + 0x50000 + (a << 1) sets `poke_a`.
- A read of + 0x4C000 + (v << 1) raises `poke_req`.
- `m92_cart_top.sv` sends the write to the SRAM writer's port at `poke_a` **as it stands when the writer takes it**.

The writer's port is shared with the picture. In the bench a write waited up to **103 clocks (2.6 us)**. A program's
next poke reads its address in less than that. **14 writes in 1,165 went to the next poke's word** (`TB_POKES`
reports them).

INVULNERABLE's first byte, 0x60 for the invulnerable time at 0xE286A (an even byte), then lands in the low byte of
the next poke's word, 0xE27FC: the ship's flags. Bits 5 and 6 of that word are the object's flip X and flip Y (the
game's code at 3C47h: `test dw,20h / neg`, `test dw,40h / neg`). 0x60 sets both, so the ship is drawn upside down
and backwards from then on.

At the frame's end the writer is idle and the write is taken at once. MAME pokes between frames, so neither shows it.

## 3. V24 (program only, core 0x0209)

After each poke, `poke()` reads a register 32 times (`R_PEEK_BUSY`). That is about 10 us or more, against the
bench's longest wait of 2.6 us. Only then does anything else reach the window. The high-score table's restore and
the stage select use the same `poke()`.

## 4. The bench with V24's wait (`TB_POKE_WAIT=32`, `TB_POKE_LINE=1`, the four pokes, frames 700-1,910)

| | writes moved to the next poke's word | the longest write wait | the ship, frames 1,900-1,903 |
|---|---|---|---|
| V23's pokes (no wait) | 49 of 2,431 | 91 clocks | turned 180 degrees in all four |
| **V24's (32 reads after each)** | **0 of 2,460** | 55 clocks | **the right way round in all four** |

(The bench's ROM is the image as it is, without docs/46's two bytes, so its ship still blinks white every other frame.)

## 5. Kit

`sd_v24_core0209`: `R-Type_Leo_32X_MD+FX_V24.32X` (md5 `4823a598...`; V23's ROMs and effects, the V24 program),
its .cue, the tracks, core 0x0209's `mega-pro.rbf` (`7b555b36...`).
