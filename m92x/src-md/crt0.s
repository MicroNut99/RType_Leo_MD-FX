| SEGA 32X support code for the 68000
| by Chilly Willy (MIT). R-Type Leo MD-FX / Gun Force II (m92x/src-md, from Mega Man X CD32X's copy): the cart build -
| the M92 core's board byte, DIP switches and key, MD+ for the music; no Sega CD, no mouse, no save RAM (the cart's
| SRAM is the core's).

        .text

| 0x880800 - entry point for reset/cold-start

        .global _start
_start:

| Clear Work RAM
        moveq   #0,d0
        move.w  #0x3FFF,d1
        suba.l  a1,a1
1:
        move.l  d0,-(a1)
        dbra    d1,1b

| Copy initialized variables from ROM to Work RAM
        lea     __text_end,a0
        move.w  #__data_size,d0
        lsr.w   #1,d0
        subq.w  #1,d0
2:
        move.w  (a0)+,(a1)+
        dbra    d0,2b

        lea     __stack,sp              /* set stack pointer to top of Work RAM */

        bsr     init_hardware           /* initialize the console hardware */

        jsr     main                    /* call program main() */
3:
        stop    #0x2700
        bra.b   3b

        .align  64

| 0x880840 - 68000 General exception handler

        move.l  d0,-(sp)
        move.l  4(sp),d0            /* jump table return address */
        sub.w   #0x206,d0           /* 0 = BusError, 6 = AddrError, etc */

        /* handle exception here */

        move.l  (sp)+,d0
        addq.l  #4,sp               /* pop jump table return address */
        rte

        .align  64

| 0x880880 - 68000 Level 4 interrupt handler - HBlank IRQ

        rte

        .align  64

| 0x8808C0 - 68000 Level 6 interrupt handler - VBlank IRQ

        move.l  d0,-(sp)
        move.l  vblank,d0
        beq.b   1f
        move.l  a0,-(sp)
        movea.l d0,a0
        jmp     (a0)
1:
        move.l  (sp)+,d0
        rte


| Initialize the MD side to a known state for the game

init_hardware:
        lea     0xC00004,a0
        move.w  #0x8104,(a0)            /* display off, vblank disabled */
        move.w  (a0),d0                 /* read VDP Status reg */

| init joyports
        move.b  #0x40,0xA10009
        move.b  #0x40,0xA1000B
        move.b  #0x40,0xA10003
        move.b  #0x40,0xA10005

| init MD VDP
        move.w  #0x8004,(a0) /* reg. 0 - Disable HBL INT */
        move.w  #0x8164,(a0) /* reg. 1 - Enable display, DMA + 28 VCell size; no VBL INT (docs/14: the loop polls) */
        move.w  #0x8230,(a0) /* reg. 2 - Plane A =$30*$400=$C000 */
        move.w  #0x832C,(a0) /* reg. 3 - Window  =$2C*$400=$B000 */
        move.w  #0x8407,(a0) /* reg. 4 - Plane B =$7*$2000=$E000 */
        move.w  #0x855E,(a0) /* reg. 5 - sprite table begins at $BC00=$5E*$200 */
        move.w  #0x8600,(a0) /* reg. 6 - not used */
        move.w  #0x8700,(a0) /* reg. 7 - Background Color number*/
        move.w  #0x8800,(a0) /* reg. 8 - not used */
        move.w  #0x8900,(a0) /* reg. 9 - not used */
        move.w  #0x8A01,(a0) /* reg 10 - HInterrupt timing */
        move.w  #0x8B00,(a0) /* reg 11 - $0000abcd a=extr.int b=vscr cd=hscr */
        move.w  #0x8C81,(a0) /* reg 12 - hcell mode + shadow/highight + interlaced mode (40 cell, no shadow, no interlace)*/
        move.w  #0x8D2E,(a0) /* reg 13 - HScroll Table = $B800 */
        move.w  #0x8E00,(a0) /* reg 14 - not used */
        move.w  #0x8F02,(a0) /* reg 15 - auto increment data */
        move.w  #0x9011,(a0) /* reg 16 - scrl screen v&h size (64x64) */
        move.w  #0x9100,(a0) /* reg 17 - window hpos */
        move.w  #0x92FF,(a0) /* reg 18 - window vpos */

        move.w  #0,0xA15128         /* controller 1 */
        move.w  #0,0xA1512A         /* controller 2 */
| allow the 68k to access the FM chip
        move.w  #0x0100,0xA11100    /* Z80 assert bus request */
        move.w  #0x0100,0xA11200    /* Z80 deassert reset */

| wait on Mars side
        move.b  #0,0xA15107             /* clear RV - allow SH2 to access ROM */
0:
        cmp.l   #0x4D5F4F4B,0xA15120    /* M_OK */
        bne.b   0b                      /* wait for master ok */
1:
        cmp.l   #0x535F4F4B,0xA15124    /* S_OK */
        bne.b   1b                      /* wait for slave ok */

| (docs/14) no interrupts, ever: with RV = 0 the 32X sends every 68000 interrupt through the cart's jump table
| (0x880200) and handler (0x8808C0) - bank 0, PSRAM the core owns once it runs. On the console (V07, both games) the
| 68000 crashed during the menu and reset the 32X over and over: the loop below reads the pads by the VDP's blank flag
        move.w  #0x2700,sr
        rts


| void write_byte(void *dst, unsigned char val)
        .global write_byte
write_byte:
        movea.l 4(sp),a0
        move.l  8(sp),d0
        move.b  d0,(a0)
        rts

| void write_word(void *dst, unsigned short val)
        .global write_word
write_word:
        movea.l 4(sp),a0
        move.l  8(sp),d0
        move.w  d0,(a0)
        rts

| void write_long(void *dst, unsigned int val)
        .global write_long
write_long:
        movea.l 4(sp),a0
        move.l  8(sp),d0
        move.l  d0,(a0)
        rts

| unsigned char read_byte(void *src)
        .global read_byte
read_byte:
        movea.l 4(sp),a0
        move.b  (a0),d0
        rts

| unsigned short read_word(void *src)
        .global read_word
read_word:
        movea.l 4(sp),a0
        move.w  (a0),d0
        rts

| unsigned int read_long(void *src)
        .global read_long
read_long:
        movea.l 4(sp),a0
        move.l  (a0),d0
        rts


        .data

| Put remaining code in data section to lower bus contention for the rom.

        .global do_main
do_main:
| The M92 core (fpga/, docs/06): window 6 = bank 26, the core's window (the SH2's 0x22300000); its load port's words
| 0 (the board: M92_BOARD, MiSTer's .mra byte - R-Type Leo 0x00, Gun Force II 0x06) and 1 (the DIP switches, 0 = the
| game's defaults), then its key 'M92K' (word 0xFF), while RV = 1 shows the cart at 0x000000-0x3FFFFF. The master SH2
| reads the core's ID and starts it (main.c). From the start both PSRAM chips are the core's: this loop runs in the
| 68000's RAM (.data) and reads the cart only for the interrupts' jump table (the mapper is given the chip: m92_psram.sv).
        move.w  sr,-(sp)
        move.w  #0x2700,sr
        move.b  #1,0xA15107         /* set RV */
        move.w  #0x8000,0xA130F0    /* (as Mega Man X's: P on, W off) */
        move.b  #26,0xA130FD        /* window 6 = bank 26 */
| (docs/08) the sound effects' file at banks 9-14 (cart 0x480000: past PSRAM chip 0's ROMs) in windows 1-5 and 7 - the
| SH2's 0x02080000-0x022FFFFF and 0x02380000-0x023FFFFF (sfx.c fx_addr)
        move.b  #9,0xA130F3
        move.b  #10,0xA130F5
        move.b  #11,0xA130F7
        move.b  #12,0xA130F9
        move.b  #13,0xA130FB
        move.b  #14,0xA130FF
        move.w  #0,0x341000         /* word 0, the board */
        move.w  #M92_BOARD,0x341002
        move.w  #0,0x341004         /* word 1, the DIP switches (bits 23-16, 15-0) */
        move.w  #0,0x341006
        move.w  #0,0x341008         /* word 2 (fit 9, docs/09): the picture's first line of 240 - R-Type Leo's score is */
        move.w  #M92_TOP,0x34100A   /* on its last lines (16), Gun Force II's on its first (8) */
        move.w  #0x4D39,0x3413FC    /* word 0xFF, the key 'M92K' */
        move.w  #0x324B,0x3413FE
| (Mega Man X CD32X docs/15) MD+ in the same RV = 1 window: 0xCD54 opens its registers, "RATE" if it is there
        move.w  #0xCD54,0x03F7FA
        move.w  0x03F7F6,d1
        swap    d1
        move.w  0x03F7F8,d1
| (docs/11, the owner: "All games can save") the save: bank 31, the EverDrive's battery RAM, which its OS keeps on the
| SD card as MEGA/gamedata/<the .32X's name>/bram.srm (the header's RA entry; the BootCamp's docs/14, Mega Man X
| docs/16). Its first 256 bytes on the odd lane into sav_buf here; the master SH2 reads them with command 0x0A.
        move.b  #31,0xA130FF        /* window 7 = bank 31 */
        lea     0x380001,a0
        lea     sav_buf,a1
        move.w  #255,d0
0:      move.b  (a0),(a1)+
        addq.l  #2,a0
        dbra    d0,0b
        move.b  #14,0xA130FF        /* window 7 = bank 14 again (the effects) */
        move.b  #0,0xA15107         /* clear RV */
        move.w  (sp)+,sr
        move.w  #0,0xA1512C         /* COMM12: 0x4D50 ("MP") = MD+ plays the music (the SH2s' sign) */
        cmpi.l  #0x52415445,d1      /* "RATE" */
        bne.b   1f
        move.w  #1,mdp_ok
        move.w  #0x4D50,0xA1512C
1:
        move.w  0xA15100,d0
        or.w    #0x8000,d0
        move.w  d0,0xA15100         /* set FM - allow SH2 access to MARS hw */
        move.l  #0,0xA15120         /* let Master SH2 run */

main_loop:
        move.w  #0x6800,0xA1512E    /* (docs/14) COMM14: the 68000's crumb - 0x6800 idle, 0x68cc a command */
main_poll:
        bsr     vb_poll
        move.w  0xA15120,d0         /* get COMM0 */
        bne.b   handle_req
        bra.b   main_poll

| (docs/14) the pads once a blank, by the VDP's status (VB, bit 3), not by its interrupt
vb_poll:
        move.w  0xC00004,d1
        btst    #3,d1
        beq.b   1f
        tst.b   vb_in
        bne.b   2f
        move.b  #1,vb_in
        bra     pads
1:      move.b  #0,vb_in
2:      rts

| process request from Master SH2: 0x03rr play track COMM2 + 1 (rr = 1: repeated), 0x04 stop, 0x06 pause / resume,
| 0x08 the DIP switches = COMM2, 0x09 an MD+ command, 0x0A / 0x0B / 0x0C the save (docs/11)
handle_req:
        move.w  d0,d1
        lsr.w   #8,d1
        ori.w   #0x6800,d1
        move.w  d1,0xA1512E         /* (docs/14) the crumb: the command */
        cmpi.w  #0x0A00,d0          /* (docs/11: before the ranges below, which end in "unknown" above them) */
        beq     sav_get
        cmpi.w  #0x0B00,d0
        beq     sav_put
        cmpi.w  #0x0C00,d0
        beq     sav_commit
        cmpi.w  #0x03FF,d0
        bhi.b   0f
        cmpi.w  #0x0300,d0
        bhs     mdp_play
0:
        cmpi.w  #0x04FF,d0
        bhi.b   1f
        cmpi.w  #0x0400,d0
        bhs     mdp_stop
1:
        cmpi.w  #0x06FF,d0
        bhi.b   2f
        cmpi.w  #0x0600,d0
        bhs     mdp_pause
2:
        cmpi.w  #0x08FF,d0
        bhi.b   3f
        cmpi.w  #0x0800,d0
        bhs     dip_write
        cmpi.w  #0x09FF,d0
        bhi.b   3f
        cmpi.w  #0x0900,d0
        bhs     mdp_raw
3:
        move.w  #0,0xA15120         /* done (unknown, or no MD+) */
        bra     main_loop

| (docs/08) COMM2 = the DIP switches (the menu's LIVES, DIFFICULTY): the load port's word 1, with RV = 1 for a moment
| (the master waits in SDRAM with its interrupts off, the slave held: main.c md_rv)
dip_write:
        move.w  sr,-(sp)
        move.w  #0x2700,sr
        move.w  0xA15122,d1
        move.b  #1,0xA15107         /* set RV */
        move.w  #0,0x341004
        move.w  d1,0x341006
        move.b  #0,0xA15107         /* clear RV */
        move.w  (sp)+,sr
        move.w  #0,0xA15120
        bra     main_loop

| (docs/11) the save. 0x0A: COMM2 = an index (0-255) -> COMM2 = sav_buf's byte. 0x0B: COMM2 = index << 8 | the byte ->
| into sav_buf. 0x0C: sav_buf -> bank 31's first 256 odd bytes, with RV = 1 and W = 1 for a moment (the master in
| SDRAM with its interrupts off, the slave held: main.c md_rv - the slave reads effects through window 7).
sav_get:
        moveq   #0,d1
        move.b  0xA15123,d1
        lea     sav_buf,a0
        moveq   #0,d0
        move.b  0(a0,d1.w),d0
        move.w  d0,0xA15122
        move.w  #0,0xA15120
        bra     main_loop

sav_put:
        moveq   #0,d1
        move.b  0xA15122,d1
        lea     sav_buf,a0
        move.b  0xA15123,0(a0,d1.w)
        move.w  #0,0xA15120
        bra     main_loop

sav_commit:
        move.w  #0x685C,0xA1512E
        move.w  sr,-(sp)
        move.w  #0x2700,sr
        move.b  #1,0xA15107         /* set RV */
        move.w  #0xA000,0xA130F0    /* P + W: the cart takes writes (window 0 = bank 0, as at the start) */
        move.b  #31,0xA130FF        /* window 7 = bank 31 */
        lea     0x380001,a0
        lea     sav_buf,a1
        move.w  #255,d0
0:      move.b  (a1)+,(a0)
        addq.l  #2,a0
        dbra    d0,0b
        move.b  #14,0xA130FF        /* window 7 = bank 14 again */
        move.w  #0x8000,0xA130F0    /* W off */
        move.b  #0,0xA15107         /* clear RV */
        move.w  (sp)+,sr
        move.w  #0,0xA15120
        bra     main_loop

| ---------------------------------------------------------------------------------------------- MD+ (Mega Man X docs/15)
| The Mega EverDrive PRO's MD+ (krikzz's mapper/lib_base/mdp.sv, in map_ssf - this core keeps it unchanged): cart
| 0x03F7FA = 0xCD54 opens its registers, 0x03F7FE takes a command (0x11tt track tt once, 0x12tt repeated, 0x1300 stop;
| it reads 0xFFFF while the EverDrive works on one), 0x03F7F6 / 0x03F7F8 read "RA" "TE". The tracks are the .cue's beside
| the .32X on the SD card. The cart's words are seen at 0x000000 only with RV = 1: the master SH2 waits in SDRAM
| meanwhile with its interrupts off (main.c md_rv) - with RV = 1 the EverDrive answers an SH2's cart read with garbage.
mdp_send:
        move.w  #0x6850,0xA1512E
        move.w  sr,-(sp)
        move.l  d2,-(sp)
        move.w  #30,d2
0:
        move.w  #0x2700,sr
        move.b  #1,0xA15107             /* set RV */
        move.w  0x03F7FE,d0             /* 0xFFFF: the EverDrive is still on the last one */
        move.b  #0,0xA15107             /* clear RV */
        move.w  4(sp),sr                /* (ints as they were, between the looks) */
        tst.w   d0
        beq.b   1f
        moveq   #20,d0
2:      dbra    d0,2b
        dbra    d2,0b
1:
        move.w  #0x2700,sr
        move.b  #1,0xA15107             /* set RV */
        move.w  #0xCD54,0x03F7FA
        move.w  d1,0x03F7FE
        move.b  #0,0xA15107             /* clear RV */
        move.l  (sp)+,d2
        move.w  (sp)+,sr
        rts

mdp_play:                               /* d0.b = the repeat flag, COMM2 + 1 = the track */
        tst.w   mdp_ok
        beq.b   9f
        move.w  0xA15122,d1
        addq.w  #1,d1
        andi.w  #0x00FF,d1
        tst.b   d0
        beq.b   0f
        ori.w   #0x1200,d1              /* repeated */
        bra.b   1f
0:      ori.w   #0x1100,d1              /* once */
1:      move.w  d1,mdp_last
        move.w  #0,mdp_paused
        bsr     mdp_send
9:      move.w  #0,0xA15120             /* done */
        bra     main_loop

mdp_stop:
        tst.w   mdp_ok
        beq.b   9f
        move.w  #0x1300,d1
        move.w  #0,mdp_last
        move.w  #0,mdp_paused
        bsr     mdp_send
9:      move.w  #0,0xA15120
        bra     main_loop

mdp_pause:                              /* the menu: stop; again: the song from its start */
        tst.w   mdp_ok
        beq.b   2f
        tst.w   mdp_paused
        bne.b   1f
        move.w  #1,mdp_paused
        move.w  #0x1300,d1
        bsr     mdp_send
        bra.b   2f
1:      move.w  #0,mdp_paused
        tst.w   mdp_last
        beq.b   2f                              /* (nothing was playing) */
        move.w  #0x1400,d1                      /* (docs/09) resume where it stopped (MD+'s 0x1400, Super Hang-On FX) */
        bsr     mdp_send
2:      move.w  #0,0xA15120
        bra     main_loop

| (docs/09) 0x09: COMM2 = an MD+ command as it is (the fade's volume steps 0x15vv)
mdp_raw:
        tst.w   mdp_ok
        beq.b   9f
        move.w  0xA15122,d1
        bsr     mdp_send
9:      move.w  #0,0xA15120
        bra     main_loop

pads:                               /* (docs/14: called from vb_poll; was the blank interrupt's handler) */
        movem.l d0-d2/a0,-(sp)

        /* read controllers */
        move.w  0xA15128,d0
        andi.w  #0xF000,d0
        cmpi.w  #0xF000,d0
        beq.b   0f                  /* no pad in port 1 (or mouse) */
        lea     0xA10003,a0
        bsr.b   get_pad
        move.w  d2,0xA15128         /* controller 1 current value */
0:
        move.w  0xA1512A,d0
        andi.w  #0xF000,d0
        cmpi.w  #0xF000,d0
        beq.b   1f                  /* no pad in port 2 (or mouse) */
        lea     0xA10005,a0
        bsr.b   get_pad
        move.w  d2,0xA1512A         /* controller 2 current value */
1:

2:
        movem.l (sp)+,d0-d2/a0
        rts

| get current pad value
| entry: a0 = pad control port
| exit:  d2 = pad value (0 0 0 1 M X Y Z S A C B R L D U) or (0 0 0 0 0 0 0 0 S A C B R L D U)
get_pad:
        bsr.b   get_input       /* - 0 s a 0 0 d u - 1 c b r l d u */
        move.w  d0,d1
        andi.w  #0x0C00,d0
        bne.b   no_pad
        bsr.b   get_input       /* - 0 s a 0 0 d u - 1 c b r l d u */
        bsr.b   get_input       /* - 0 s a 0 0 0 0 - 1 c b m x y z */
        move.w  d0,d2
        bsr.b   get_input       /* - 0 s a 1 1 1 1 - 1 c b r l d u */
        andi.w  #0x0F00,d0      /* 0 0 0 0 1 1 1 1 0 0 0 0 0 0 0 0 */
        cmpi.w  #0x0F00,d0
        beq.b   common          /* six button pad */
        move.w  #0x010F,d2      /* three button pad */
common:
        lsl.b   #4,d2           /* - 0 s a 0 0 0 0 m x y z 0 0 0 0 */
        lsl.w   #4,d2           /* 0 0 0 0 m x y z 0 0 0 0 0 0 0 0 */
        andi.w  #0x303F,d1      /* 0 0 s a 0 0 0 0 0 0 c b r l d u */
        move.b  d1,d2           /* 0 0 0 0 m x y z 0 0 c b r l d u */
        lsr.w   #6,d1           /* 0 0 0 0 0 0 0 0 s a 0 0 0 0 0 0 */
        or.w    d1,d2           /* 0 0 0 0 m x y z s a c b r l d u */
        eori.w  #0x1FFF,d2      /* 0 0 0 1 M X Y Z S A C B R L D U */
        rts

no_pad:
        move.w  #0xF000,d2
        rts

| read single phase from controller
get_input:
        move.b  #0x00,(a0)
        nop
        nop
        move.b  (a0),d0
        move.b  #0x40,(a0)
        lsl.w   #8,d0
        move.b  (a0),d0
        rts

| Global variables for 68000

        .align  4

vblank:
        dc.l    0

| (Mega Man X CD32X docs/15) MD+: 1 when the EverDrive answered "RATE"; the last play command; paused
        .global mdp_ok
mdp_ok:
        dc.w    0
mdp_last:
        dc.w    0
mdp_paused:
        dc.w    0
vb_in:
        dc.w    0
| (docs/11) bank 31's first 256 odd bytes: the save record (main.c)
        .global sav_buf
sav_buf:
        .space  256

        .align  4
