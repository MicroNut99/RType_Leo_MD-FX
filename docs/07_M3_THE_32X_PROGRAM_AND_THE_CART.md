# 07 - M3: the 32X program, the cart file, the ares model (28 Nov 2026)

The core of docs/06 does nothing until a program on the 32X writes its key and starts it. This round writes that
program, the tool that makes the cart's file, and a model of the core in ares to run them against.

## The program (`m92x/`, both games: `M92_GAME=1` R-Type Leo, `2` Gun Force II)

Mega Man X CD32X's `mmx32x` (the BootCamp's hello/, Chilly Willy's crt0s, MIT), cut down to the cart and changed to
this core's window.

| Part | What it does |
|---|---|
| `src-md/crt0.s` (68000) | RV = 1; window 6 = bank 26; the load port: word 0 the board byte (R-Type Leo 0x00, Gun Force II 0x06, MiSTer's `.mra`), word 1 the DIP switches (0: the game's defaults), word 0xFF the key `'M92K'`; MD+ looked for ("RATE"); RV = 0; the SH2s let run. Its loop and its blank handler (the pads into COMM8) run from its RAM; it reads the cart only for the interrupts' jump table (the mapper is given the chip: docs/06). It takes the master's music commands (0x03rr play track COMM2 + 1, rr = 1 repeated; 0x04 stop; 0x06 pause) and sends them to MD+. No Sega CD, no mouse, no save RAM (the header's `RA` is gone: the cart's SRAM is the core's). |
| `src/main.c` (master SH2) | Checks the core's ID (0x4D39), starts it (+ 0x40080). Then: waits for a new front picture, locks it, reads the front again (a picture published between the two: again - Mega Man X docs/14), copies the palette and the `0x100 + n` words of the frame buffer's image through the cache (`copy.s`: 16-byte lines, each primed by an uncached read first - Mega Man X docs/12), flips at the blank in the 32X's run-length mode and writes the colours. Pictures the core flagged cut are not shown (the last good one stays). The pad at each blank to + 0x60000 + (inputs << 1). The sound log to MD+. |
| `src/main.c` (slave SH2) | Nothing yet (the effects are M5's); it never reads the cart. |
| `mars_ram.ld` | The toolchain's `mars.ld` with every file's code and constants but `crt0.o`'s in SDRAM: once the core runs, an SH2 that fetched its code from the cart would take a PSRAM chip from the core at each cache miss. The whole SH2 program is 9 KB. |
| `src/copy.s` | The copy, primed (`P` on the status line) or plain (`K`; Mode + X switches): an A/B for the console. |

The pad: B = button 1 (shot), C = button 2, A = button 1 repeated (8 a second), the stick; **Start = a coin, then start
1** (6 blanks each); Mode = a coin. The music (docs/03): R-Type Leo's 0x08 0x01-0x05 0x09-0x0C to tracks 2-11, Gun Force
II's 0x01-0x04 0x0D 0x0E 0x10 0x0F to tracks 3-10, 0x20 stop.

**STATUS** (on in V01; Mode held a second turns it off): a line at the picture's foot - `P` pictures shown a second, `S`
the core's frames a second, `C` the last copy / the second's slowest in ms, `W` the picture's run words (thousands), `L`
pictures missed, `X` pictures the core cut, `F` pictures in the fixed palette, `D` pixels the writer lost, `P`/`K` the
copy, `M+` MD+ is there. **The core gives no picture for 2 s: a page of its registers and the sound log** (a photograph
of it is the console's report). No core (the plain EverDrive, no `mega-pro.rbf`): "NO M92 CORE IN THE CART".

## The cart's file (`tools/m92_cart.sh <1|2> <game.sdr> <out>`)

`RTYPELEO_FX_V01.32X` / `GUNFORCE2_FX_V01.32X`, 11.5 MB (banks 0-22): bank 0 the program; banks 2-8 PSRAM chip 0 from
0x100000 (the core's even words), banks 16-22 chip 1 (its odd words) - `m92_psram.sv`'s packing: the CPU's ROM, the
sprites, the tiles, 3.5 MB a chip. Each word's two bytes swapped (the EverDrive's PSRAM gives a word's even byte as its
high half, Gate of Thunder docs/33). Banks 23-31 are not in the file. The `.sdr` is `fpga/sim/mra2sdr.py`'s, from the
owner's ROM set. `MUSIC_CUE=` writes `<name>.cue` beside it (MD+ looks for the ROM's own name).

## ares: the core as a replay (ares_android, local branch `m92`, `m92fx/m92fx_board.h`)

Not the M92 itself: **the core's own RTL's pictures, played back.** The bench (`fpga/sim tb_cart`, `TB_DUMP=<file>`)
writes each picture as the writer publishes it - its buffer's words from the SRAM model - and each sound command, with
the core's clock. ares's EverDrive PRO with a `mega-pro.rbf.ares` saying `m92` answers bank 26 as `m92_window.sv`
does: the load port, the key, the start, the registers, the lock, the three buffers (the writer's choice of buffer,
the buffer being written known), the sound log; the pictures published at the recording's times from the start. The
pad is counted and goes nowhere (the recording plays itself). Traps: an SH2 or 68000 read of the cart's ROM once the
core runs (the 68000's jump table counted apart), a write to it, a read of the buffer the writer is writing.

`M92_REPLAY=<file> M92_TRACE=1 ares-headless --machine 32x --ramcart-type everdrive --game RTYPELEO_FX_V01.32X` with
`mega-pro.rbf` and `mega-pro.rbf.ares` (`m92`) beside the game.

## Results (ares, `ARES_32X_TIMING=console`)

**R-Type Leo** (`RTYPELEO_FX_V01.32X`, the core's RTL recording of 30 s: the RAM / ROM test, the title, a coin, the
start, Area 1 - 1,799 pictures, 124 sound commands; `TB_PLAY=1`):

| | |
|---|---|
| the boot | "THE CORE IS THERE", the key, the start; the game's RAM / ROM test through the 32X at **P59 S59, copy 1 ms** |
| the title, Area 1 | every picture right as far as seen (screenshots: the title, READY, AREA 1, play with the Bydo ships) |
| Area 1 in play (22,197 run words on average, 26,954 at most) | **copy 15-17 ms; 44-58 pictures a second of the core's 60** (primed copy 44-49, plain 58) |
| MD+ (`ARES_MDPLUS=1`) | 0x20 stop (`1300`), 0x08 the start demo track 2 once (`1102`), 0x01 Area 1 track 3 repeated (`1203`) |
| the traps | **no SH2 read of the cart's ROM** once the core ran; the 68000's jump table and blank stub ~12 reads a frame (expected: the mapper is given the chip); no buffer read while the writer wrote it |

The copy is the limit: the cart bus, ~0.6 us a word in ares with the cache lines primed. A busy Area 1 picture
takes about a frame, so the 32X shows most of the core's pictures, not all. The console is slower than ares (Mega Man
X: ~1.2 x): expect 30-45 there in play, 60 in plain scenes. The status line says.

**Gun Force II** (`GUNFORCE2_FX_V01.32X`, the recording of frames 1,500-2,500: the title, Mission 1): see below - every
picture packed, **copy 23 ms, 30 pictures a second**, the title and Mission 1 right, no SH2 read of the cart's ROM.

Fixed: the model's time (`nowUs()` lost the time between two cart accesses more than 100 lines apart - the program
waits for its blank without one: S read 49-53); now the frames and the line.

## The writer's packed mode (Gun Force II, `m92_writer.sv`)

Gun Force II on the bench (2,500 frames, `TB_CONSOLE=1`): every picture right, but **687 of 1,988 cut** - its pictures
have 38,000-47,000 runs (the forest, the crater, the title), past the writer's room of 40,960. When a picture's runs
were 35,840 or more (or past the room), the writer makes the next ones in the 32X's **packed mode**: 8 bits a pixel,
160 words a line, 35,840 words whatever the picture - smaller than such runs. It keeps counting the runs and goes
back to runs once a picture's fall under 30,000. Info word 0 is then 35,840, flag bit 2 set; the program shows it in
the VDP's packed mode (STATUS `B` instead of `W`). The same bench after the change: **2,110 pictures checked, 0 wrong,
4 cut, 1,184 packed**; the game read for read the same. R-Type Leo's pictures stay runs (31,815 at most in 30 s).

## Fit 7 (the kit `S:\...\RType_Leo_MD-FX\fpga\fit7\`, `build_m92_fit7.bat`)

**Fit 6 cannot run this program**: it was built before docs/06's last change (the mapper given a PSRAM chip when the
68000 or an SH2 reads the cart's ROM - the 68000's interrupts read their jump table there). Fit 7 = fit 6 + that + the
packed mode. Its `m92_fit7_mega-pro.rbf`, renamed `mega-pro.rbf`, goes beside the `.32X`.

**Built 28 Nov 19:19 (the owner's Quartus 25.1): 15,007 logic elements (97 %), 45 of 56 M9K; timing met - the core's
40 MHz +3.959 ns, krikzz's 50 MHz +9.508 ns, hold +0.350 ns at worst.** `mega-pro.rbf` md5 `fde4e30b...`, in both kits.

## The kits (`S:\...\RType_Leo_MD-FX\sd_v01\`, `S:\...\GunForce2\sd_v01\`)

`RTYPELEO_FX_V01.32X` (md5 `4ee7b649...`) / `GUNFORCE2_FX_V01.32X` (`9f478289...`), the `.cue` of docs/02 under the
ROM's name with its tracks, `README_V01.txt` (the pad, the status line, what to send back), fit 7's `mega-pro.rbf`.
Ready for the console.

## Not known (the console's)

- Everything above is ares: **a green ares run is never a console pass.** The model answers at once; the window on the
  cart fills its 8-word lines from the SRAM between the core's accesses (the bench: 0 wrong at 600 ns a read).
- The console's copy time (Mega Man X: the console's cart reads ~1.2 x ares's).
- MD+ with a multi-file `.cue` of WAVE tracks (Mega Man X used BINARY tracks; Cannonball one file).
