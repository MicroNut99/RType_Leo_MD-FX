# 40 - the steals are glitches: 180,000 a second, 3 clocks or less; core 0x0208 ignores them (2 Dec 2026)

The owner, 2 Dec 12:32: V18 + core 0x0207 (seed 2) on the console, 5 min 31 s of the attract with both status lines.

## 1. What the console counted (`ocr2.py`: the second status line, every half second)

| | in play (desert, jungle...) | title, area cards |
|---|---|---|
| `A` steals of chip 0 / chip 1, a second | 100,000-170,000 / 23,000-40,000 | 22,000-60,000 / 4,600-13,000 |
| `Y` of them 3 clocks or less | 117,000-208,000 | 27,000-73,000 |
| `L K N` the last longer one | **0x03F7FE, chip 0, 13 clocks** - all run long | the same |

Nearly every steal is **3 clocks (75 ns) or less**; a real cart read is longer (the one recorded: the 68000 reading the MD+
command register, 13 clocks). They are pulses of map_m92.sv's `sys0` / `sys1` - krikzz's decode of the cart bus (`rom0.oe`,
`rom1.oe`) and the window's own (`ours`) are separate logic on the same changing bus, and for a few nanoseconds at an edge
they disagree. They follow the 32X's reads of the window (fewer on still screens, where it copies less); four in five fall on chip 0. The bench, with clean signals, had none.

Each one was a steal to m92_psram.sv: no job started on that chip while it stood, a word being read was dropped, the pins
were given to the mapper for a clock or two. One costs little; 180,000 a second, gathered where the 32X reads the window,
make tile rows wait past their 96 clocks - the console only, and at the same points of the game each time the attract
runs (the 32X's reads come at the same points).

## 2. Core 0x0208

- `m92_psram.sv`: a steal counts once it has been seen **4 samples running** (`M92_STEAL_MIN`, 1 = core 0x0207's). Shorter
  ones are ignored; a real one reaches the pins 3 clocks (75 ns) later than before - the mapper's reads are the 68000's and
  the SH2's, hundreds of nanoseconds long, and the only ones that need the PSRAM's data now are the cart effects
  (banks 9-14, 4 % of the sends, docs/08).
- `map_m92.sv`: the MD+ registers (cart 0x03F7F0-0x03F7FF) are never a steal - krikzz's `mdp.sv` answers them, not the
  PSRAM.
- `m92_stealrec.sv` still counts what reaches the core before the filter (A, Y, L, K, N on V18's second line).

## 3. The bench with the glitches (`tb_cart` `TB_GLITCH=60`: at each edge of a console access's CE, a 6 % chance of a
1-3 clock steal, 4 in 5 on chip 0 - 190,700 a second, the console's count), attract from power-on, 2,000 frames

| core logic | the longest tile row wait | waits of 63+ clocks | rows MiSTer's GA23 would draw late (48+) |
|---|---|---|---|
| 0x0207 (`M92_STEAL_MIN=1`) | **182 clocks** | 1,202 | 18,897 |
| **0x0208** | **40 clocks** | 0 | 0 |

Core 0x0208's waits with the glitches are those of a bench without them (docs/38: 40 clocks).

Kit: `fpga\core0208` (`build_m92_core0208r.bat`, version 0x0208 = 520, three seeds), `sd_v18_core0208` (V18 unchanged; its
`mega-pro.rbf` after the build).

### Core 0x0208 built (2 Dec 13:00-13:45): three seeds, 14,715-14,772 logic elements (96 %)

| seed | setup slack | SRAM address out max / min | WE (fall) max / min | write: before WE / after WE | read of 50 ns |
|---|---|---|---|---|---|
| 1 | +1.56 | 11.4 / 5.1 | 9.7 / 7.8 | 8.9 / 7.9 ns | 29.0 ns |
| 2 | **-2.72 (fails)** | 14.5 / 7.8 | 14.7 / 12.1 | 10.1 / 5.6 ns | 33.7 ns |
| **3** | **+3.34** | 11.2 / 5.4 | 9.7 / 8.3 | **9.6 / 8.2 ns** | **28.6 ns** |

Seed 3 in kit **`sd_v18_core0208`** (rbf `5cb76af8...`, CORE 0208, program V18 `ba7dec1c...`): the most slack, the widest
write margins, the shortest read.
