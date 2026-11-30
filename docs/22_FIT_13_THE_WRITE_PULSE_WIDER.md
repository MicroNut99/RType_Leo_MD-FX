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
