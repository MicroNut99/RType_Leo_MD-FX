# 21 - fit 12: the SRAM's pins, measured (29 Nov 2026)

Fit 11 + V14 on the console (the owner, 14:45, two videos): "you didn't fix the glitching, you f... up the audio and
broke both games". R-Type Leo's first start: `WORK RAM WORD CHECK NG`, then a reset; its second start passed the test
and showed CREDIT 99. Gun Force II played, its sound wrong. Fit 11 had not touched the SRAM's logic.

## The pins as built (`report_datasheet`, `fpga/fit5/io.tcl`; the slow model, against the 40 MHz clock)

| | Fit 10b | Fit 11 |
|---|---|---|
| SRM_A: clock to pin, slowest / fastest | 11.34 / 5.77 ns | 13.48 / 6.53 ns |
| SRM_D in: setup | 6.74 ns | 8.83 ns |
| **A read: address out + 10 ns chip + data setup** (25 ns allowed) | **28.1 ns** | **32.3 ns** |
| SRM_WEn: clock to pin, slowest / fastest | 8.93 / 7.35 ns | 10.90 / 6.33 ns |
| The write enable falls before the address has settled by up to | 4.0 ns | 7.2 ns |
| ... and rises after the address has gone by up to | 3.2 ns | 4.4 ns |

No fit ever had a constraint on these pins (`clocks.sdc` has none; `m92.sdc` only the clock groups): the fitter put
them where it liked, differently each time. Fit 11 lost 4 ns on the read and failed the game's own RAM test; fit 10b
is over the 25 ns in the slow model and works at room temperature by the model's margin. The write enable, the address
and the data left flip-flops on the same edge through krikzz's `top.sv` (combinational to the pins): a write could
touch the word before or after its own. That is CPU RAM, video RAM, the sprite buffer and the picture's words - the
stray runs, the bad tiles, the levels that do not load are all in reach of it (inferred; the bench's SRAM is ideal).
docs/20's reading (the PSRAM's reads cut short) was not measured and is withdrawn; its PSRAM change is taken out again
(the mapper waited for its pins: the 32X's cart reads came late - the sound). Bank 26 stays all the window's.

## Fit 12 (version 0x0105)

- **The write pulse in the middle of the clock** (`map_m92.sv`): a gate high from 6.25 to 18.75 ns (two flip-flops on the
  PLL's second output, 40 MHz a quarter clock late) on the write enables; the address and the data stand around it
  for the whole clock. With fit 10b's delays: 2.3 ns of address setup, 3.2 ns of hold, a 12.5 ns pulse.
- **Constraints** (`m92.sdc`): the address, OE and CE out within 8.5 ns, the data in with 5.5 ns of setup (8.5 + 10 + 5.5
  = 24 ns). The build's bat writes the pins' timing beside the reports (`m92_fit12.io.txt`): no kit before it is read.
- `m92_psram.sv` as fit 10b's. Bench: 800 frames of play, 797 pictures 0 wrong, 33 million ROM answers 0 wrong.
- The kit: `S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit12\build_m92_fit12.bat`.

## Fit 12 built (the owner's Quartus, 29 Nov 15:07): its pins

15,082 logic elements (98 %); rbf md5 `0c9bc058...`. `m92_fit12.io.txt` (slow model):

| | Fit 10b | Fit 11 | Fit 12 |
|---|---|---|---|
| SRM_A clock to pin, slowest | 11.34 | 13.48 | 10.38 ns |
| SRM_D setup | 6.74 | 8.83 | 5.53 ns |
| A read (25 ns allowed) | 28.1 | 32.3 | **25.9 ns** |
| The write enable low | with the address's edge | the same | 17.6-18.1 ns to 29.8-30.3 ns after the clock; the address stands from 10.4 ns to 30.9 ns: 7 ns of setup, 0.6-2.6 ns of hold |

The 8.5 ns asked of the address was not reached (10.38). The summary's "timing not met" (-29 ns on the 40 MHz clock, -12 on
FCI_SCK) is the new pin constraints seen from the EverDrive's own MCU interface (`pi_io` on FCI_SCK to the SRAM's pins:
another clock, not in use while the core runs) - the 116 worst paths are all those; the core's own paths are not among them.
(The datasheet's rows for the gate's clock include its 6.25 ns: the enable's paths from `clk[1]` are 5.3 ns after the same
pins' paths from `clk[0]`, for every pin.)

**The kits to try: `sd_v13_fit12` in both game folders - V13's program unchanged (its sound was right), fit 12's core: one
thing changed.** For a later fit: the gate 2-3 ns earlier (the hold), the FCI_SCK paths cut from the pin constraints.
