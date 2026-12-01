# 33 - Gun Force II on fit 19g seed 1: RAM NG; fit 20g takes fit 18Lg's whole placement (30 Nov 2026)

## The console (the owner, 17:53, 111 s, every half second looked at; the failure frame by frame)

- Boots, self test RAM OK / ROM OK, the pit, the title (no flat green: seed 2's was that build's), the attract demo's first
  two stages right.
- **81.5 s, the demo's third stage (the city at night): the background goes flat green**, the sprites still drawn; 85.5 s
  the picture falls apart (garbage); the game restarts itself and **its self test says RAM NG and OBJ BUFFER RAM LOW NG**,
  ROM OK. Then the pit and the title again.
- The status line: the saved high scores were put into the game at 22 s (V0H) - nothing went wrong then; nothing in the
  32X program changes at 81 s.

RAM NG is the game's work RAM in the cart's SRAM written wrong - the failure R-Type Leo showed on fits 11-13 and 17.
This build's SRAM write enable stays low 2.9 ns past the address's change: the most of any build that has run (fit 10b
1.6, fit 18Lg 1.5). Inferred, not proven: seed 2 (1.9 ns, its PSRAM 1 the slowest) lost its background at once.

## Fit 20g

Fit 19g's logic, every register placed where fit 18Lg has it (`fpga/fit20/regs_locs.tcl` on fit 18Lg's built project:
the Gun Force II core that ran clean on the console at 14:25, its SRAM 28.7 / 1.5 ns). The logic differs from fit 18Lg
only in `m92_psram.sv`'s choice of the next word, so the pins' paths can stay fit 18Lg's. Four seeds; a seed is taken
only if its SRAM and both PSRAM chips' pins are within fit 18Lg's.
`S:\KoboPort\sega-toolchain-12.1\sega\RType_Leo_MD-FX\fpga\fit20\build_m92_fit20g.bat` (version 0x0132).

## Fit 20g run 1 (18:07): no fit

Every register at fit 18Lg's place (5,694) leaves the fitter no room to pack: 1,088-1,090 LABs needed of 963, all four
seeds failed. Run 2 places only the memory side's registers (m92_sram 354, m92_psram 474, krikzz's pi_io 77 and sys_cfg 64:
969), the rest free.
