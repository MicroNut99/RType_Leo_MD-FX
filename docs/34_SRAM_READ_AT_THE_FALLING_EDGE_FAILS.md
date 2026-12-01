# 34 - the SRAM's read taken later: fails in the bench, not built (30 Nov 2026)

The owner chose (19:15) the third way of docs/33: make the SRAM read independent of each build's routing.

## Tried: `M92_RD_NEG` (`m92_sram.sv`)

The read's data taken at the falling edge after the next rising edge (37.5 ns instead of 25), the ports' q changed
there; the pins and the writes unchanged.

## Measured (`tb_cart`, Gun Force II from power-on, 1,500 frames, `TB_CONSOLE=1`)

- The frames part from fit 19g's at frame 272.
- The console's window: **1,440 of 1,498 pictures wrong** (fit 19g: 0).

## Why

The SRAM takes one access a clock: at the rising edge after a read's address, the next access's address is already on the
pins. By the falling edge the chip shows the next address's word. A read's word is on the pins only from its address
plus the chip's 10 ns until the next address arrives (about 6-8 ns after that edge): taking it later than ~4 ns after the
edge takes the wrong word. A falling edge is 12.5 ns: far too late. The only capture that would help is a clock a few
nanoseconds behind clk_sys - a second output of the PLL, which is krikzz's (map_ssf's pll_inst), or the whole access held
two clocks (the CPU takes its data two clocks after its address: docs/24) - neither is in reach without the owner's word.

Not built; the macro stays off (`M92_RD_NEG` undefined = fit 10b's read). The fit 21g bat was never sent.

## The owner's choice (19:40): the A/B test

Two kits, the same V15 program, fit 20g's logic (CORE 0132), two builds that each meet one of the two limits:

| Kit | Seed | SRAM read | WE past the address | rbf |
|---|---|---|---|---|
| `GunForce2\sd_v15_fit20g_read` | 10 | 28.5 | 2.6 | 942d69d0 |
| `GunForce2\sd_v15_fit20g_write` | 7 | 30.4 | 0.2 | 7289e14c |

Which one keeps the game whole through the attract demo (fit 19g seed 1 went green at 81 s: the third stage) and passes the
self test after says which limit Gun Force II needs.
