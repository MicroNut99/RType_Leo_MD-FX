# 45 - V22's audio against MAME; what each part of the console and the cart does (2 Dec 2026)

The owner, 2 Dec 18:55, V22 + core 0x0209, 3 min 30 s with DEMO SOUNDS on: "THIS SHOULD BE DAMN CLOSE. CHECK THE AUDIO AND
MAKE SURE. GIVE ME A LIST OF WHAT THE DIFFERENT PARTS OF THE GENESIS 32X MEDPRO FPGA SYSTEM ARE DOING FOR THE GAME".

## 1. The audio (docs/43's method: MAME's 260 s from power-on, its commands with their times)

- The menu was opened and closed without a RESTART, so the attract ran on: **the console = MAME + 9.64 s** (9.88 s at the
  end), every screen in its place.
- **Sound where MAME is silent: none** but 0.3 s at the menu's RESUME (the game held while MAME ran on). docs/43's bursts
  over BEST PILOTS are gone (V21's sound log reads).
- **MAME silent where the console sounds: none** (the 0.3 s after the RESUME).
- The game's commands that make an audible rise in MAME's sound (3 dB or more): 376 in the console's span; **333 rise on the
  console too**. The 43 others all fall in the demos' busiest moments (shots 0x5c / 0x5d / 0x7c every 0.1-0.2 s, 0x88
  explosions): every one of those effects is in the file (98 effects, the ten checked by number), and the spectrograms
  show them - masked by the mix, not missing. MAME's sound driver cuts an effect when another takes its channel; the 32X's
  six voices let them run on, so the console's mix is fuller and a new shot stands out less.
- Still: 8-17 dB less treble above 3-5 kHz (docs/43), the console 12.6 dB quieter in the capture.

## 2. Who does what

| part | what it does for the game |
|---|---|
| **The cart's FPGA** (MED Pro, Cyclone IV, `mega-pro.rbf` = core 0x0209) | **The arcade board itself**, MiSTer's M92 core at 40 MHz: the NEC V33 running R-Type Leo's code, GA21 / GA22 (sprites), GA23 (the three tile layers), the palette, the inputs and DIP switches. The sound CPU is not there: a stub logs each sound command (512 in a ring) and answers the game's handshake 0.5 ms later. `m92_writer` turns each finished frame into the 32X's run-length lines + palette in the SRAM; `m92_window` is bank 26 for the 32X (the picture, registers, sound log, the effects buffer, the poke port, the pads); `m92_psram` shares the two PSRAM chips between tile rows, sprites, the CPU and the effects buffer, and ignores the bus glitches shorter than 4 clocks. krikzz's mapper (`map_ssf`) runs unchanged beside it: the cart bus, the bank registers, MD+, the save RAM. |
| **PSRAM chip 0 + chip 1** (8 MB each) | The game's ROMs (V33 program, tiles, sprites) split word by word across both chips; chip 0 also holds the 68000 / 32X program (bank 0) and the effects file (banks 9-14, 1.27 MB). |
| **SRAM** (512 KB) | The arcade board's RAMs: the V33's work RAM, the video RAM, the sprite buffer; and the three picture buffers the 32X copies. |
| **Battery RAM** (bank 31) | The save: options, cheats, high scores (256 bytes) - `bram.srm` on the SD card. |
| **The EverDrive's MCU + SD card** | Loads the `.32X` and `mega-pro.rbf`; MD+: plays the music tracks (`Track03.wav`...) from the SD card as CD audio, on the 68000's word. |
| **Genesis 68000** | Boot: the ID checks, the board byte, DIP switches and key into the window, then runs from its own RAM only: the pads once a blank (by the VDP's blank flag) to the 32X, the MD+ commands (play, stop, volume, loops), the save record into battery RAM. No game logic. |
| **Genesis VDP** | Only its blank flag (the 68000's clock); nothing drawn - the 32X's picture is the whole screen. |
| **Genesis Z80, YM2612, PSG** | Unused (the Z80 held). |
| **32X master SH2** | Each new picture: locks it, copies its runs from the window into the frame buffer not shown, the palette (each word read three times), shows it at the next blank (30 pictures a second, one frame parity). The pad into the core. The sound log: music commands to the 68000 (MD+), effects to the slave; cart effects fetched through the core's effects buffer into rings. The menu, options, cheats (pokes, after the RAM test), high scores, save, screen diags. All from SDRAM. |
| **32X slave SH2** | The sound effects: six voices of 8-bit 22,050 Hz samples (from SDRAM or the master's rings), mixed and sent by DMA to the PWM, 22,041 a second. Never touches the cart. |
| **32X VDP** | Shows the frame buffer: 320 x 224, run-length lines, 255 colours a picture. |
| **32X PWM** | The effects' sound, mixed with the Genesis's audio (MD+'s music) at the output. |
| **32X SDRAM** (256 KB) | The SH2s' program, the most frequent effects (196 KB), the effect rings, the sound buffers. |
