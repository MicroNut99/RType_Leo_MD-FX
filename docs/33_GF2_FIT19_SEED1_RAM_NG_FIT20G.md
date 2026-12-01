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

## Fit 20g run 2 (18:12-18:20): fits, none shipped

969 memory-side registers at fit 18Lg's places; all four seeds fit (98 %). The pins (slow model):

| Build | SRAM read | WE past the address | PSRAM 0 A / OE | PSRAM 1 A / OE |
|---|---|---|---|---|
| fit 18Lg (clean on the console) | 28.7 | 1.5 | 19.1 / 16.9 | 16.6 / 14.6 |
| fit 10b | 28.1 | 1.6 | 15.3 / 14.5 | 16.3 / 13.5 |
| 20g seed 1 | 33.5 | 0.4 | 17.4 / 16.9 | 16.4 / 16.4 |
| 20g seed 2 | 30.2 | 0.8 | 19.3 / 15.5 | 18.1 / 15.5 |
| 20g seed 3 | 29.4 | 0.5 | 22.0 / 15.0 | 22.7 / 21.0 |
| 20g seed 4 | 33.0 | 1.6 | 16.0 / 15.6 | 16.6 / 13.0 |

The registers' places do not hold the pins' timing: the paths go through krikzz's top.sv (combinational muxes to the pins),
which the fitter routes anew each time.

**Corrected (docs/30 section 6 was wrong):** the PSRAM pins cannot explain the flat green. A PSRAM word has 7 clocks (175
ns); the slowest address above (22.7 ns) + a 70 ns chip + setup is about 100 ns. The SRAM read is the tight one: the
address is registered at one edge and the data taken at the next (25 ns), and the slow model's 28-33 ns is only safe because
the console is far from the model's 85 degree corner. What has run clean on Gun Force II: SRAM read 28.7 / WE 1.5 (fit
18Lg), 29.1 / 2.2 (fit 17 seed 3). What failed: 29.9 / 1.9 (fit 19g seed 2, green at once), 29.4 / 2.9 (fit 19g seed 1, RAM
NG). The rule from here: **SRAM read at most 29.1 ns and WE at most 2.1 ns**; PSRAM not a criterion. Seeds 5-12:
`fpga\fit20\build_m92_fit20g_more.bat`.

## Fit 20g seeds 5-12 (18:50-19:10): none meets the rule

| Seed | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 |
|---|---|---|---|---|---|---|---|---|
| SRAM read | 32.7 | 32.2 | 30.4 | 30.4 | 32.7 | **28.5** | 31.5 | 32.0 |
| WE past the address | 0.4 | 0.9 | **0.2** | 0.4 | 2.3 | 2.6 | 0.7 | 0.4 |

Twelve seeds, none with read <= 29.1 and WE <= 2.1 together. The pins' timing is set by the routing through krikzz's
top.sv, which no register placement holds; more seeds are a lottery. Nothing shipped. The closest on each figure: seed 10
(the read; WE 2.6, near fit 19g seed 1's 2.9 that gave RAM NG) and seed 7 (WE 0.2; read 30.4, past fit 19g seed 2's 29.9
that lost its background).
