# 46 - V23: the ship never turns white (2 Dec 2026)

The owner, 2 Dec 19:50, with V22 + core 0x0209 (31 s of Area 1): "SHIP TURNS WHITE AND START OF LEVEL AND STAYS WHITE.
REMOVE THE USE OF THE GRAPHIC ENTIRELY IF POSSIBLE".

## 1. What the white is (MAME 0.264, `rtypeleo`)

While the ship cannot be hit, the game makes it blink: one frame in its own colours, the next all white. On the
arcade's 60 frames a second the eye sees a flicker. The 32X shows **one frame in two** (docs/36: one frame parity),
so on the console the ship is white for the whole time it cannot be hit.

- The player's object is at CPU RAM 0xE27F0 (bp). Word bp+7Ah (0xE286A) is the invulnerable time. It is set when a
  ship enters (0x5A frames, or 0x12C) and counted down once a frame by state 0BCDh (`dec word [bp+7Ah]` at 0BFCh).
  At 0 the state becomes 0C0Fh, which clears bit 15 of [bp+0Ch] (0xE27FD bit 7: cannot be hit).
- Each frame in that state calls 1393h. It flips bit 2 of [bp+77h], then calls either 13AAh (the ship's palette,
  from [2Ah] / [28h]) or 13BBh (palette 1ABh, the white one).
- **The menu's INVULNERABLE** (MiSTer's `.mra` cheat: 0xE286A = 0x60 and 0xE27FD = 0x80 every picture) holds the
  ship in that state for good. So with it on, the ship blinks for the whole game in MAME and is white for the
  whole game on the console. This is the owner's video.

Measured in MAME (palette 21 entry 6, the ship's body, frames 1430-1700 of a game):

| | INVULNERABLE on | no cheat (time from 0x31) |
|---|---|---|
| the ROM as it is | d6cece / ffffff every other frame, to the end | every other frame until the time reaches 0 (frame 1479), then d6cece |
| **V23's ROM** | **d6cece in all 270** | **d6cece in all 270**, the time counted down the same (0x31, 0x30...) |

## 2. The change: two bytes of the CPU ROM, made by the file tool

`tools/m92_cart.sh` changes its copy of the game's ROM (the owner's ROM set is never changed, and nothing of it is in
this repository):

- CPU 0x13A7: `0x12` -> `0x01`. At 13A6h, `call 13BBh` (white) becomes `call 13AAh` (the ship's own palette). The
  blink's frame counter, the invulnerable time and the cannot-be-hit flag all go on as before. Only the white
  palette is never used.
- CPU 0x7F001: `0x00` -> `0x11`. This byte is padding in ROM H0 (0x76000-0x7FFEF is all zeros). The boot's ROM test
  sums each ROM chip. With only the first change it shows `ROM TEST NG / ROM H0 CHECK NG` (seen in MAME). With
  both changes the sum is the same, and MAME boots to the title and plays.

The tool checks the bytes are the ones expected first (R-Type Leo (World)), and stops otherwise.
`NOFLASH=0` builds the ROM as it is.

## 3. Kit `sd_v23_core0209`

`R-Type_Leo_32X_MD+FX_V23.32X` (md5 `836a3e76...`) is V22's file with the V23 program (the version text only: V23)
and the two bytes, at file 0x8009D2 (chip 1) and 0x13F800 (chip 0). The core is unchanged (0x0209, rbf
`7b555b36...`), and so are the tracks and the .cue (renamed for the .32X). The ROM areas of the file equal a fresh
`m92_cart.sh` build of the same ROM set.
