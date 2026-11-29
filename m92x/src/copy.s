! copy.s - R-Type Leo MD-FX / Gun Force II (m92x/, from Mega Man X CD32X's copy.s, MIT): the core's picture from the
! cart's window into the 32X frame buffer. In SDRAM (.data): the window's words come through the cache, the code must not.
!
! void m92_copy_blkp(const void *src, volatile void *dst, int n)
!   src  the window's picture through the cache (0x02300000 + ...: bank 26 in window 6). A miss fills a 16-byte cache
!        line with four long reads - the eight words of one of the window's lines (fpga/rtl/m92_window.sv: two 8-word
!        lines, filled from the word asked for, the next one read ahead).
!        Each line is "primed" first (Mega Man X docs/12): a word read past the cache (+ 0x20000000) makes the window
!        fetch the line if it does not hold it; the fill then finds it there. ~0.4 us a line.
!   dst  the frame buffer (0x24000000 + ...)
!   n    16-byte lines to copy
! void m92_copy_blk(...): the same without the primer (STATUS's K / P switch: an A/B on the console).
! void m92_purge(void): the whole cache purged (CCR = CP | CE) - the window's last picture may still be in it.

        .section .data
        .align  2
        .global _m92_copy_blkp
_m92_copy_blkp:
        mov.l   uc_off,r0
1:
        mov.w   @(r0,r4),r1             ! the primer
        mov.l   @r4+,r1
        mov.l   @r4+,r2
        mov.l   @r4+,r3
        mov.l   @r4+,r7
        mov.l   r1,@r5
        mov.l   r2,@(4,r5)
        mov.l   r3,@(8,r5)
        mov.l   r7,@(12,r5)
        dt      r6
        bf.s    1b
        add     #16,r5
        rts
        nop

        .align  2
        .global _m92_copy_blk
_m92_copy_blk:
1:
        mov.l   @r4+,r0
        mov.l   @r4+,r1
        mov.l   @r4+,r2
        mov.l   @r4+,r7
        mov.l   r0,@r5
        mov.l   r1,@(4,r5)
        mov.l   r2,@(8,r5)
        mov.l   r7,@(12,r5)
        dt      r6
        bf.s    1b
        add     #16,r5
        rts
        nop

        .align  2
        .global _m92_purge
_m92_purge:
        mov.l   ccr_a,r1
        mov     #0x11,r0
        mov.b   r0,@r1
        rts
        nop

        .align  2
uc_off: .long   0x20000000              ! (the cache-through alias of the same address)
ccr_a:  .long   0xFFFFFE92
