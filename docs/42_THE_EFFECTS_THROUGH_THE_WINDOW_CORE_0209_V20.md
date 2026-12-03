# 42 - the effects were noise: core 0x0208 starves the mapper's reads; core 0x0209 + V20 read them through the window (2 Dec 2026)

The owner, 2 Dec 15:13, V19 + core 0x0208, 3 min with DEMO SOUNDS on (saved): "THE VIDEO IS GREAT BUT THE SOUND IS MESSED
UP. THE TITLE'S AUDIO IS ALL SCRATCHED UP AND IT FOLLOWS IN GAME".

## 1. What the video holds

- The sound (`showspectrumpic`): on the title, bursts of flat noise up to the recording's 18 kHz edge (video 15.2-15.8 s,
  16.8-17.6 s, 21.2-23.3 s) where the effects should be; the same through the demos. The earlier console videos (V17,
  V18) had DEMO SOUNDS off: silent, nothing to compare.
- The second status line (`ocr2.py`): the last longer steal is now an effect - `L4F5692`, `L4B64A2`, `L54F082` ... (banks 9-10,
  the effects file at cart 0x480000), **6-7 clocks long** (`N6` / `N7`).

## 2. Why

An effect not copied to SDRAM (docs/08: 4 % of the sends in play, more on the title) is read by the master from the cart
through krikzz's mapper. The SH2's read holds CE and OE for 6-7 clocks of 40 MHz; the mapper's PSRAM read must be on the
chip's pins in time for the SH2 to take its word. Core 0x0208 gives the pins to the mapper only after 4 samples of the
steal (docs/40: the glitches) - 3 clocks later than before; what is left is shorter than the chip's 70 ns: the SH2 takes
a word that is not there. Every cart effect is noise.

## 3. Core 0x0209: the effects buffer in the window; V20 reads it

- `m92_psram.sv`: a fourth requester (channel 3): one word of chip 0 at its own byte address, read whenever chip 0 has
  nothing of the core's (`fx_req` / `fx_rdy`).
- `m92_window.sv`: a buffer of 512 words (block RAM) at bank 26 + 0x48000; a read of + 0x44000 + (lo << 1) sets the word
  address's bits 11-0, a read of + 0x46000 + (hi << 1) bits 21-12 and starts the fetch of 512 words; register 16
  (+ 0x40020) bit 0 busy. A fill that waited 4,096 clocks for a word (a core reset meanwhile) asks again.
- V20 (`sfx.c`, core 0x0209 on): `feed_one` takes a cart effect's bytes from the buffer (a new fill for each 1 KB, the busy bit
  seen set then clear), past the cache. **No read of the cart's PSRAM passes the mapper while the core runs** - the
  4-sample steal filter stays.

**The bench** (`tb_cart` `TB_FXBUF=<frame>`: from that frame, 20 fills of chip 0 at 0x480000 on, each against a pattern
written there; with `TB_GLITCH=60 TB_MAPSTEAL=1 TB_CONSOLE=1`): **all 20 fills right, 0 of 10,240 words wrong**; the tile
rows' longest wait 46 clocks (40 without fills; the shifter takes them at 96).

Kit `fpga\core0209` (`build_m92_core0209r.bat`, version 0x0209 = 521, three seeds), `sd_v20_core0209` (V20 + the tracks;
its `mega-pro.rbf` after the build).

### Core 0x0209 built (2 Dec 16:00-16:37): three seeds, 14,900-14,921 logic elements (97 %), memory bits 432,384 (84 %: +8,192, the buffer), all timing met

| seed | setup slack | SRAM address out max / min | WE (fall) max / min | write: before WE / after WE | read of 50 ns |
|---|---|---|---|---|---|
| **1** | **+2.65** | 13.5 / 6.2 | 11.0 / 9.6 | **8.6 / 7.7 ns** | **31.8 ns** |
| 2 | +2.48 | 14.9 / 6.5 | 13.4 / 11.7 | 9.3 / 5.6 ns | 33.9 ns |
| 3 | +3.22 | 13.2 / 5.2 | 12.9 / 10.5 | 9.8 / 4.8 ns | 30.6 ns |

Seed 1 in kit **`sd_v20_core0209`** (rbf `7b555b36...`, CORE 0209, program V20 `a8aac69a...`): the only seed with both write
margins over 7 ns (seed 3's 4.8 ns after WE is the narrowest of any core shipped since 0x0200).
