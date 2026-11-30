# 22 - fit 13: fit 12 failed the RAM test every time; the write pulse measured, made wider (29 Nov 2026)

Fit 12 with V13's program on the console (the owner, 16:08, two videos, 2,133 frames, three starts): each start stops at
`WORK RAM BYTE CHECK NG / WORK RAM WORD CHECK NG / ROM TEST OK`. Its reads were faster than fit 10b's (docs/21): the
writes, then - the gate was the only thing added.

`report_timing` on fit 12 as built (`we2.tcl`, the slow model, times after the 40 MHz edge): the gate's flip-flops reach
SRM_WEn in 11.1-11.3 ns - WE low from 18.0 to 30.3 ns (the fast model: 16.3 to 28.6). So the pulse was where docs/21 put
it, inside the address (10.4-30.9 ns). But krikzz's `mem_ctrl` / `top.sv` make CE (= OE or WE), WE and the byte enables
from the same gated signals, and the datasheet report has them at their pins 3.85 ns apart (CE 8.0-8.6 ns after the gate,
the byte enables 9.0-9.4, WE 11.3-11.8): **the chip saw all three low for 12.5 - 3.85 = 8.65 ns.** Until fit 11 a write
was the whole 25 ns. (The chip's own minimum is not known here: 8.65 ns failed, 25 ns worked.)

Fit 13 (version 0x0106): the gate from 2.5 to 17.5 ns (the PLL's second output 2.5 ns late, 60 % high) - CE low
10.5-25.5, WE low 14.35-29.55: all three for 11.15 ns, the address (10.4-30.9) around them; the gate rises 2.5 ns after
the enables' own flip-flops change (a gate rising with them could let a sliver of the last write through). `m92.sdc`:
CE out of the pin constraints (it is the gate's now), the FCI_SCK paths cut from them. The fit's bat writes the gate's
paths to each pin (`fpga/fit5/io.tcl`). Kit: `...\RType_Leo_MD-FX\fpga\fit13\build_m92_fit13.bat`.

## Fit 13 built (the owner's Quartus, 29 Nov 16:20): its pins (`m92_fit13.io.txt`, the slow model)

15,041 logic elements (98 %); rbf md5 `b49ce1a1...`.

| | Fit 10b | Fit 12 | Fit 13 |
|---|---|---|---|
| SRM_A clock to pin, slowest / fastest | 11.34 / 5.77 | 10.38 / 5.94 | 9.11 / 5.39 ns |
| SRM_D setup | 6.74 | 5.53 | 5.00 ns |
| A read (25 ns allowed) | 28.1 | 25.9 | **24.1 ns** |
| WE low | the whole clock, with the address's edge | 18.0-30.3 | 11.7-12.2 to 26.4-26.8 ns |
| CE low / the byte enables low | | 14.5-27.3 / 15.4-28.1 | 12.4-13.0 to 27.0-27.6 / 10.0-10.4 to 24.6-25.0 |
| CE, WE and the byte enables all low | 25 ns | 8.65 ns | **11.65 ns** (12.95 to 24.6) |
| The address stands | | 10.4-30.9 | 9.1-30.4 ns: 2.6 ns before WE falls, 3.6 ns after it rises |

The summary's -4.3 ns on the 40 MHz clock is the address pins against the 8.5 ns asked (the constraint's reference
includes the PLL's clock path, so it asked for more than meant; the pins as built are the table's). The enables' own
flip-flops reach the WE pin up to 12.03 ns after the edge, the gate opens it from 11.74: 0.3 ns together in the slow
model (2.4 ns apart in the fast one); the byte enables are closed by then (10.05 against 10.0-10.2), so no three-way
overlap. Kits: `sd_v13_fit13` in both game folders (V13's program, fit 13's core).
