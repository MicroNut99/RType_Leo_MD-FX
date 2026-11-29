# 14 - V08: the first console run, the crash when Start is held (29 Nov 2026)

The owner, 29 Nov 00:09 and 00:14: two videos of V07 on the console (fit 10b), "crashed when pressing and holding
start". Gone through at 1 picture a second and the crash at 5.

## What the console showed

- **Both games run.** Gun Force II: the RAM / ROM test, the attract (the city, the logo), the name entry, Mission 1 in
  play - P 20-37, S 60, copies of 29 ms (ares: 19-23), 8-bit pictures (B35), the music (M+) and effects (E). R-Type Leo:
  its RAM / ROM test, the title, INSERT COIN. Fit 10b's core is "CORE 0103".
- **Start held** (the menu): Gun Force II - the core pauses (the last picture stays ~1 s, the effects' count stops) and
  then "STARTING THE CORE": the program begins again, the menu never drawn. R-Type Leo - the menu opens at the title,
  stays 6 s, then the same. After that both start over and over ("STARTING THE CORE" / "THE CORE IS THERE"), with
  nothing pressed, and end on "STARTING THE CORE".

## Why (inferred: no console log)

"STARTING THE CORE" again is the master SH2 at its start, which here only a VRES interrupt does (`pri_vres_irq` ->
`pri_reset`): the console's reset line. krikzz's FPGA asserts it only for a mode change or the cart's button (`var.sv`;
save states are compiled out in `map_ssf`'s `topcfg.sv`), so the 68000 did - a RESET instruction executed in garbage, and
again and again, as a crashed 68000 would.

The 68000 had one way to run garbage: **its interrupts**. With RV = 0 the 32X sends each 68000 interrupt through the
cart's jump table (0x880200) and handler (0x8808C0) - bank 0, PSRAM chip 0, which the core owns once it runs; the
mapper takes the chip for each such read (docs/05). That worked through ~45 s of play; one wrong word is enough.

## The changes

- **The 68000 never runs with interrupts on** (SR 0x2700 from `init_hardware`, the VDP's vblank interrupt off): its loop
  reads the pads when the VDP's status shows the blank (VB, bit 3; `vb_poll`, `pads`). Once the core runs it reads the
  cart only inside its RV = 1 windows (MD+, the load port, bank 31). ares: **68000 cart reads 0 (+0 vectors)**; the
  menu, the pads, the options' save as before; no trap.
- **Breadcrumbs** that outlive a reset (SDRAM 0x0603A000, not cleared by crt0): the master's last step (`crumb()`:
  0x1000-0x1004 the menu, 0x20cc-0x22cc `md_rv` - 0x80 set when the slave did not stop or the 68000 did not answer -,
  0x30xx the main loop, 0x4000 the save), the 68000's (COMM14: 0x6800 idle, 0x68cc a command, 0x6850 MD+, 0x685C the
  save), the slave's (0x5100 / 0x5101 held / 0x5102 mixing), the blank of the master's last step. "STARTING THE CORE"
  shows the last run's: `LAST n M.... K.... S.... T....`.

## Not known

Whether this was the cause: the console says. If it starts again by itself, the LAST line says where.

## The kits (`sd_v08`)

`R-Type_Leo_32X_MD+FX_V08.32X`, `Gunforce2_32X_MD+FX_V08.32X`, the `.cue` and tracks, fit 10b's `mega-pro.rbf`,
`README_V08.txt`.
