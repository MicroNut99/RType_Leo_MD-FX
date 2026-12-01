# 32 - Gun Force II's own memory layout: built, measured, it does not work (30 Nov 2026)

The owner, 17:09: "can you build a new core from the ground up just for Gunforce?" - then "YES" to a memory layer of
Gun Force II's own (the M92 hardware itself is MiSTer's and draws the game right in the bench: docs/30).

## The idea

`fpga/rtl/m92_psram_gf.sv` (`M92_GF_MEM`): instead of every ROM spread over both PSRAM chips, chip 1 holds the tiles alone
and chip 0 the CPU ROM and the sprites - so a tile row could never wait behind the CPU (the dashes, docs/30).

## Measured (`tb_cart`, Gun Force II from power-on, 1,500 frames, `TB_GFMEM=1 TB_CONSOLE=1`)

| | fit 19 (shared chips + the tile-row rule) | own layout |
|---|---|---|
| GA23 tile rows late (layer 0 / 1 / 2) | 0 / 0 / 0 | 0 / 2,749,964 / 13,749,820 |
| a tile row's wait, the longest | 36 clocks | 76 clocks (the limit is 48) |
| sprite fetch, the longest | - | 62 clocks, 0 dropped |

A tile row is two 16-bit words. In one chip they are read one after the other (8 clocks each, 16 a row); GA23 asks for its
three layers' rows back to back and each must be in within 48 clocks: the third layer's row comes at 40-63. In both
chips at once (the shared layout) a row is 8 clocks. **The tiles need both chips; the separation cannot work at 40 MHz
with these chips.** The shared layout with fit 19's rule (a CPU read never ahead of a pending tile row) is the design that
keeps every row in time: 0 late in the bench, every frame equal to MiSTer's core (docs/30 section 5).

Not shipped; the file stays as the record (`M92_GF_MEM` off). Gun Force II's next step is unchanged: fit 19g seed 1
(`GunForce2\sd_v15_fit19g`, rbf 072620a4) on the console.
