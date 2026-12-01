# 34 - core 0x0200: the SRAM with margin on every pin (30 Nov 2026)

The owner, 30 Nov 2026: "YOU NEED TO TAKE OVER THIS PROJECT. REJECT THE PREVIOUS AI'S LOGIC AND USE YOUR OWN FROM THE
GROUND UP. IT PROBABLY NEEDS A NEW CORE WITH A BRAND NEW PERSPECTIVE."

## 1. What was wrong, read from the hardware

The cart core keeps the M92's three big RAMs (the V33's work RAM, GA23's video RAM, GA21's sprite / palette buffer) in
the EverDrive PRO's asynchronous SRAM (10 ns, 512 KB). Every core from fit 4 to fit 19 (`m92_sram.sv`) gave it **one
access a 40 MHz clock**:

- **A read** was taken 25 ns after its address left a flip-flop. The fits' own pin reports (`io.txt`, docs/21-30) put
  the address at the pins 9-13 ns after the edge, the chip needs 10 ns, the data 5-9 ns of setup back in the FPGA:
  **24-32 ns needed, 25 ns given.** Fit 10b (28.1 ns) and fit 19r seed 1 (28.9 ns) worked on the console by the slow
  model's margin; fit 11 (32.3 ns) and fit 17 seed 3 (28.9 ns) failed the game's RAM test.
- **A write** held WE (and, through krikzz's `top.sv`, CE and the byte enables: the same signals) low for a whole clock,
  with the address changing on the same edges. The chip writes for as long as WE is low: as the address moves, the
  word can land at the addresses the pins pass through. Fits 12 and 13 narrowed the pulse inside the clock (8.65 and
  11.65 ns of overlap); fit 17 put a clock between two writes. All failed the RAM test.

Nothing here was constrained (`m92.sdc` has only the clock groups; krikzz's `top.sv` drives the pins through
combinational logic): each build's routing decided whether the RAM held. That is why the same logic worked with one seed
and failed with another, and why every change to the write path "broke" the RAM test - each change moved the routing.

**The bench never saw it**: `tb_cart`'s SRAM answered a word a clock and wrote whatever WE touched, cleanly.

## 2. The bench's SRAM is now the console's chip

`tb_cart.cpp` (`TB_SRAM_IDEAL=1`: the old model):
- a read's word is there only once its address has stood a whole clock before the edge that takes it (garbage, 0xDEAD,
  otherwise);
- a write counts only if WE is low with the same address in the clock before and after it, and OE off; any other WE is
  counted ("sram write violations") and writes the word at both addresses, as the pins would.

**Fit 19's logic with this model, R-Type Leo from power-on:** (section 4)

## 3. The new SRAM controller, `fpga/rtl/m92_sram2.sv`

- **A read: 2 clocks on the pins (50 ns)** - ~28 ns needed: ~22 ns to spare whatever the routing.
- **A write: 3 clocks** - the address and the data out with the chip deselected; WE (with CE and the byte enables)
  low for the whole second clock; off in the third; the address and the data change only after that. ~20 ns of
  address before WE falls, ~18 ns after it rises, a 25 ns pulse less the enables' skew (~4 ns, docs/22).
- **The chip's OE is its own signal** (`sram_oe`: `map_m92.sv` used `sr_we_n` for it, so OE could not be off without
  WE on) - off for the write's three clocks so the FPGA drives the data with the chip deselected.
- **No port has a deadline it can miss.** GA23 reads its video RAM every pixel (6 clocks, from `ce_pix`): it has a fixed
  place, ph 1-2 (a write ph 1-3); the data is there at the end of ph 2 and GA23 takes it at the end of ph 5. The other
  ports start an access only if it ends by ph 0: two reads or one write a pixel. **The CPU and GA21 are held** - the CPU
  through MiSTer's own ROM wait (`cpu_rom_ready`, with its catch-up of the clocks lost), GA21's copy through its clock
  enable - until their word is there. The picture writer (its FIFO) and the console's window reads wait their turn.
- The CPU's and the buffer's writes go into a one-word buffer each (the CPU goes on); a read waits for it to drain.
- The demand is small (fit 19's bench, 600 frames of the attract mode: the CPU ~2,000 accesses a frame, the buffer ~3,200,
  the writer at most 35,840 words a picture): the pixel's room for others is ~13 million reads or ~6.7 million writes
  a second.

Version **0x0201** (R-Type Leo, board 0x00) / **0x0202** (Gun Force II, board 0x06): the boot screen's CORE line.

## 4. Measured (the bench, MiSTer's core `68a4683` as the reference, every frame's picture hashed)

(filled in below)
