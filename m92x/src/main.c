/* main.c - R-Type Leo MD-FX / Gun Force II CD-FX: the 32X program of the M92 cart (docs/07). MIT (the CD32X BootCamp's
 * hello/ is its start, by way of Mega Man X CD32X's mmx32x).
 *
 * The game runs in the cart's FPGA (fpga/: MiSTer's M92 core with the cart's memories around it, docs/04-06): the V33,
 * GA21 / GA22 / GA23, at the arcade's own speed. It writes each finished picture (320 x 224, lines 8-231 of its 240) as
 * the 32X VDP's run-length words - the line table, the runs, its palette of at most 255 colours (more: a fixed 3-3-2
 * palette) - into one of three buffers in the cart's SRAM (fpga/rtl/m92_writer.sv). This program:
 *   1. finds the core's window (bank 26 in window 6 - the 68000 put it there, wrote the board byte, the DIP switches
 *      and the key 'M92K' before it let the SH2s run) and checks its ID (0x4D39, "M9"): without the core's mega-pro.rbf
 *      beside the .32X the window is the EverDrive's plain memory and the screen says so;
 *   2. starts the core (a read of + 0x40080);
 *   3. from then on: each new picture locked, its runs copied into the frame buffer not shown, shown at the next blank
 *      with its palette; the pad to the core's inputs at each blank; the game's sound commands (the core's sound log) to
 *      MD+'s tracks.
 * ALL OF IT RUNS FROM SDRAM (mars_ram.ld): once the core runs both PSRAM chips are its own.
 * STATUS (on in this build: M92_STATUS): a line at the picture's foot - P pictures shown a second, S the core's frames
 * a second, C the last copy's time / the second's slowest in ms, W the last picture's run words (thousands; B: the
 * picture packed, 8 bits a pixel - the core's choice past 35,840 runs), L pictures
 * missed, X pictures cut by the core (the last good one shown), F pictures in the fixed palette, D the pixels its writer
 * lost (since its start), K or P the copy (plain cache lines / each primed: Mode + X switches it), M+ MD+ is there.
 * A photograph of it is the console's report. Mode held a second turns it off or on. */
#include <stdint.h>
#include "32x.h"
#include "font8x8.h"

#ifndef M92_GAME
#define M92_GAME 1
#endif
#if M92_GAME == 2
#define M92_TITLE "GUNFORCE2 32X FX"
#else
#define M92_TITLE "R-TYPE LEO MD-FX"
#endif
#ifndef M92_VER
#define M92_VER "V01"
#endif
#ifndef M92_STATUS
#define M92_STATUS 1
#endif

volatile uint32_t gTicks = 0;
volatile unsigned mars_pwdt_ovf_count = 0;
volatile unsigned mars_swdt_ovf_count = 0;

/* ---- the core's window: bank 26 in window 6 (fpga/rtl/m92_window.sv) */
#define WIN         0x22300000u                                     /* past the cache */
#define WIN_C       0x02300000u                                     /* through it */
#define M_R(off)    (*(volatile uint16_t *)(WIN + (off)))
#define R_FRONT_FRAME 0x40000u
#define R_FRONT     0x40002u
#define R_FRAMES    0x40004u
#define R_SND_WP    0x40006u
#define R_ID        0x40008u
#define R_LOST      0x4000Au
#define R_VER       0x4000Cu
#define R_STATE     0x4000Eu                                        /* bit 0 the core runs, bit 1 armed */
#define R_START     0x40080u
#define R_LOCK(b)   (0x40100u + ((uint32_t)(b) << 1))
#define R_SLOG(i)   (0x4E000u + ((uint32_t)(i) << 1))               /* {frame bits 7-0, the command} */
#define R_PAD(b)    (0x60000u + ((uint32_t)(b) << 1))
#define M92_ID      0x4D39
/* the locked picture (word offsets x 2): the palette at + 0, the info at + 0x200 (the run words n, the colours, the
   frame, the flags: bit 0 cut, bit 1 the fixed palette), the frame buffer's image (0x100 + n words) at + 0x400 */
#define P_PAL       0x000u
#define P_N         0x200u
#define P_NCOL      0x202u
#define P_FLAGS     0x206u
#define P_IMG       0x400u
#define RUN_CAP     40960u

#define FB          ((volatile uint16_t *)&MARS_FRAMEBUFFER)
#define STRIDE8     160                                             /* (the messages: 8 bits a pixel, 320 a line) */
#define LINE0       0x100

void m92_copy_blkp(const void *src, volatile void *dst, int n);
void m92_copy_blk(const void *src, volatile void *dst, int n);
void m92_purge(void);
/* a word of the window's picture read twice past the cache: the first read makes the window fetch its line */
static inline uint16_t M_P(uint32_t off) { (void)*(volatile uint16_t *)(WIN + off); return *(volatile uint16_t *)(WIN + off); }

/* ---- the pad: the Genesis pad 1 (the 68000's blank writes it to COMM8) to the core's inputs: bits 0-3 right left down
   up, 4-9 buttons 1-6, 10 start 1, 11 coin 1 (MiSTer's p1_input, m92_window.sv). B = button 1 (shot), C = button 2,
   A = button 1 repeated (8 a second), Start = a coin then start 1, Mode = a coin */
#define IN_R 0x001
#define IN_L 0x002
#define IN_D 0x004
#define IN_U 0x008
#define IN_B1 0x010
#define IN_B2 0x020
#define IN_START 0x400
#define IN_COIN 0x800
static volatile int pad_on;
static volatile uint16_t pad_md, pad_in = 0xFFFF;
static int st_seq, mode_seq, st_prev, mode_prev;
static uint16_t m92_inputs(uint16_t p)
{
    if ((p & SEGA_CTRL_TYPE) == SEGA_CTRL_NONE || p == 0xFFFF) return 0;
    uint16_t b = 0;
    if (p & SEGA_CTRL_RIGHT) b |= IN_R;
    if (p & SEGA_CTRL_LEFT) b |= IN_L;
    if (p & SEGA_CTRL_DOWN) b |= IN_D;
    if (p & SEGA_CTRL_UP) b |= IN_U;
    if (p & SEGA_CTRL_B) b |= IN_B1;
    if (p & SEGA_CTRL_C) b |= IN_B2;
    if ((p & SEGA_CTRL_A) && (gTicks & 4)) b |= IN_B1;
    return b;
}
static void pad_send(void)                                          /* (each blank) */
{
    const uint16_t p = (uint16_t)MARS_SYS_COMM8;
    pad_md = p;
    uint16_t b = m92_inputs(p);
    const int there = (p & SEGA_CTRL_TYPE) != SEGA_CTRL_NONE && p != 0xFFFF;
    const int st = there && (p & SEGA_CTRL_START), md = there && (p & SEGA_CTRL_MODE) && (p & SEGA_CTRL_TYPE) == SEGA_CTRL_SIX;
    if (st && !st_prev && !st_seq) st_seq = 1;                      /* Start: a coin (6 blanks), 6 blanks, start (6) */
    if (md && !mode_prev && !mode_seq) mode_seq = 1;
    st_prev = st; mode_prev = md;
    if (st_seq) { if (st_seq <= 6) b |= IN_COIN; else if (st_seq > 12) b |= IN_START; if (++st_seq > 18) st_seq = 0; }
    if (mode_seq) { if (mode_seq <= 6) b |= IN_COIN; if (++mode_seq > 12) mode_seq = 0; }
    if (b != pad_in) { pad_in = b; (void)M_R(R_PAD(b)); }
}
void pri_vbi_handler(void)                                          /* the master's vertical blank */
{
    gTicks++;
    if (pad_on) pad_send();
}
/* the slave: nothing yet (the effects, M5, are its); it waits in SDRAM and never reads the cart */
void secondary(void) { for (;;) { } }
void sec_dma1_handler(void) { }

/* ---- the messages: 8 bits a pixel (the 32X's packed mode), 320 x 224, colours 253-255 grey, yellow, white */
static uint16_t want_mode = MARS_VDP_MODE_256, cur_mode = MARS_VDP_MODE_256;
#define C_WHITE 255
#define C_YEL   254
#define C_GREY  253
static void flip(void)                                              /* show the other buffer at the next blank */
{
    const uint16_t cur = MARS_VDP_FBCTL & MARS_VDP_FS;
    MARS_VDP_FBCTL = (uint16_t)(cur ^ 1);
    while ((MARS_VDP_FBCTL & MARS_VDP_FS) == cur) { }
    if (want_mode != cur_mode) { MARS_VDP_DISPMODE = (uint16_t)(MARS_224_LINES | want_mode | 0x80); cur_mode = want_mode; }
}
static void cram_text(void)
{
    volatile uint16_t *cram = (volatile uint16_t *)&MARS_CRAM;
    while (!(MARS_VDP_FBCTL & MARS_VDP_PEN)) { }
    cram[0] = 0; cram[C_GREY] = 0x4210; cram[C_YEL] = 0x03FF; cram[C_WHITE] = 0x7FFF;
}
static void fb_setup(void)                                          /* the line table and black (the buffer not shown) */
{
    want_mode = MARS_VDP_MODE_256;
    for (int i = 0; i < 256; i++) FB[i] = (uint16_t)(LINE0 + (i < 224 ? i : 223) * STRIDE8);
    for (int i = LINE0; i < LINE0 + 224 * STRIDE8; i++) FB[i] = 0;
}
static void text(int x, int y, const char *s, int c)               /* (8 bits: two pixels a word) */
{
    for (; *s && x < 320; s++, x += 8) {
        int ch = (uint8_t)*s;
        if (ch < 32 || ch > 127) ch = '?';
        const unsigned char *g = font8x8[ch - 32];
        for (int r = 0; r < 8; r++) {
            volatile uint16_t *d = FB + LINE0 + (y + r) * STRIDE8 + (x >> 1);
            for (int b = 0; b < 8; b += 2) d[b >> 1] = (uint16_t)(((g[r] & (0x80 >> b)) ? c : 0) << 8 | ((g[r] & (0x40 >> b)) ? c : 0));
        }
    }
}
static void fb_box(int y0, int h)                                  /* (8 bits) lines y0.. black: the status line's room */
{
    for (int i = LINE0 + y0 * STRIDE8; i < LINE0 + (y0 + h) * STRIDE8; i++) FB[i] = 0;
}
static char *hexs(char *d, uint32_t v, int n) { for (int i = 0; i < n; i++) d[i] = "0123456789ABCDEF"[(v >> (4 * (n - 1 - i))) & 15]; d[n] = 0; return d + n; }
static char *decs(char *d, uint32_t v) { char t[12]; int n = 0; do { t[n++] = (char)('0' + v % 10); v /= 10; } while (v); while (n) *d++ = t[--n]; *d = 0; return d; }
static char *strs(char *d, const char *s) { while (*s) *d++ = *s++; *d = 0; return d; }
static void message(const char *a, const char *b, const char *c)   /* up to three lines, both buffers */
{
    for (int k = 0; k < 2; k++) {
        fb_setup();
        text(32, 80, M92_TITLE " " M92_VER, C_WHITE);
        if (a) text(32, 100, a, C_YEL);
        if (b) text(32, 112, b, C_WHITE);
        if (c) text(32, 124, c, C_WHITE);
        flip();
        cram_text();
    }
}

/* ---- the status line as runs (Mega Man X's rle_text at 320 wide): lines 216-223 pointed at runs of their own from
   word `at` (past the picture's): the text in colour c on colour 0 */
static uint16_t rt_w[8 * 330]; static int rt_n, rt_row[8]; static char rt_s[44]; static int rt_c = -1;
static void rle_text(const char *s, int at, int c)
{
    int same = c == rt_c && rt_n;                                   /* (made again only when the text changes) */
    for (int i = 0; same && i < 44; i++) { if (rt_s[i] != s[i]) same = 0; if (!s[i]) break; }
    if (!same) {
        int i = 0; for (; s[i] && i < 43; i++) rt_s[i] = s[i]; rt_s[i] = 0; rt_c = c;
        const int len = i < 39 ? i : 39;
        int n = 0;
        for (int r = 0; r < 8; r++) {
            rt_row[r] = n;
            int run_c = 0, run_n = 0;
            for (int x = 0; x < 320; x++) {
                int k = 0;
                if (x >= 4 && x < 4 + len * 8) {
                    int ch = (uint8_t)s[(x - 4) >> 3]; if (ch < 32 || ch > 127) ch = '?';
                    if (font8x8[ch - 32][r] & (0x80 >> ((x - 4) & 7))) k = c;
                }
                if (run_n && (k != run_c || run_n == 256)) { rt_w[n++] = (uint16_t)((run_n - 1) << 8 | run_c); run_n = 0; }
                if (!run_n) run_c = k;
                run_n++;
            }
            rt_w[n++] = (uint16_t)((run_n - 1) << 8 | run_c);
        }
        rt_n = n;
    }
    for (int r = 0; r < 8; r++) FB[216 + r] = (uint16_t)(at + rt_row[r]);
    for (int i = 0; i < rt_n; i++) FB[at + i] = rt_w[i];
}

/* ---- the music (docs/03): the game's commands to its sound board, from the core's sound log, as the owner's tracks
   (docs/02) through MD+ - the 68000 sends them (crt0.s mdp_play: COMM0 0x03rr, rr = 1 repeated, COMM2 + 1 the track) */
struct mus { uint8_t cmd, track, rep; };
#if M92_GAME == 2
static const struct mus mus_tab[] = {                               /* Gun Force II (GunForce232x_CD-FX docs/03) */
    { 0x01, 3, 1 }, { 0x02, 4, 1 }, { 0x03, 5, 1 }, { 0x04, 6, 1 }, { 0x0D, 7, 1 }, { 0x0E, 8, 1 },
    { 0x10, 9, 0 }, { 0x0F, 10, 0 },
};
#else
static const struct mus mus_tab[] = {                               /* R-Type Leo (docs/03) */
    { 0x08, 2, 0 }, { 0x01, 3, 1 }, { 0x02, 4, 1 }, { 0x03, 5, 1 }, { 0x04, 6, 1 }, { 0x09, 7, 1 }, { 0x0A, 8, 1 },
    { 0x05, 9, 1 }, { 0x0B, 10, 0 }, { 0x06, 11, 0 }, { 0x0C, 11, 1 },
};
#endif
#define MUS_STOP 0x20
static int mdp_on;                                                  /* MD+ is there: the 68000's COMM12 at the start */
static uint16_t snd_rp, md_pend, md_arg, mus_last = 0xFFFF;
static uint32_t snd_n;
/* with MD+ the 68000 writes the cart's registers with RV = 1, and the EverDrive then answers an SH2's cart read with
   garbage (Mega Man X docs/15): the master waits here (in SDRAM, as all of this program) with its interrupts off - the
   blank's pad read is a cart read - and the slave never reads the cart */
static void __attribute__((noinline)) md_rv(uint16_t c, uint16_t a)
{
    uint32_t sr;
    __asm__ volatile("stc sr,%0" : "=r"(sr));
    __asm__ volatile("ldc %0,sr" : : "r"(0xF0));
    MARS_SYS_COMM2 = (short)a; MARS_SYS_COMM0 = (short)c;
    for (uint32_t n = 0; MARS_SYS_COMM0 && n < 4000000u; n++) { }
    __asm__ volatile("ldc %0,sr" : : "r"(sr));
}
static void md_send(uint16_t c, uint16_t a) { md_pend = c; md_arg = a; }
static void mus_step(void)
{
    if (md_pend && !MARS_SYS_COMM0) { const uint16_t c = md_pend; md_pend = 0; if (mdp_on) md_rv(c, md_arg); }
    const uint16_t wp = M_R(R_SND_WP) & 0x1FF;
    for (int k = 0; k < 512 && snd_rp != wp && !md_pend; k++) {
        const uint8_t cmd = (uint8_t)M_R(R_SLOG(snd_rp)); snd_rp = (snd_rp + 1) & 0x1FF; snd_n++;
        if (cmd == MUS_STOP) { md_send(0x0400, 0); mus_last = cmd; continue; }
        for (unsigned i = 0; i < sizeof mus_tab / sizeof mus_tab[0]; i++)
            if (mus_tab[i].cmd == cmd) { md_send((uint16_t)(0x0300 | mus_tab[i].rep), (uint16_t)(mus_tab[i].track - 1)); mus_last = cmd; }
    }
}

#define WDT_W   (*(volatile uint16_t *)0xFFFFFE80)                 /* the watchdog as a stopwatch: 356 us a count */
#define WDT_N   (*(volatile uint8_t *)0xFFFFFE81)

/* the core made no new picture for 2 s: a page of its registers, once a second, until one comes (a photograph of it is
   the console's report). FRAMES counting = the core runs but its writer publishes nothing; still = the core stands */
static void stall_page(uint32_t ticks, uint16_t last)
{
    char b[48], *p;
    for (int k = 0; k < 2; k++) {
        fb_setup();
        p = strs(b, M92_VER " NO NEW PICTURE "); p = decs(p, ticks / 60); strs(p, "S");
        text(8, 8, b, C_YEL);
        p = strs(b, "FRONT "); p = hexs(p, M_R(R_FRONT_FRAME), 4); p = strs(p, " / "); p = hexs(p, M_R(R_FRONT), 4);
        p = strs(p, " LAST "); hexs(p, last, 4);
        text(8, 24, b, C_WHITE);
        p = strs(b, "FRAMES "); p = hexs(p, M_R(R_FRAMES), 4); p = strs(p, " STATE "); p = hexs(p, M_R(R_STATE), 4);
        p = strs(p, " LOST "); hexs(p, M_R(R_LOST), 4);
        text(8, 36, b, C_WHITE);
        p = strs(b, "ID "); p = hexs(p, M_R(R_ID), 4); p = strs(p, " VER "); p = hexs(p, M_R(R_VER), 4);
        p = strs(p, " PAD "); p = hexs(p, pad_in, 4); p = strs(p, " MD "); hexs(p, pad_md, 4);
        text(8, 48, b, C_WHITE);
        p = strs(b, "SND "); p = hexs(p, M_R(R_SND_WP), 4); p = strs(p, " N "); p = decs(p, snd_n);
        p = strs(p, " LAST "); p = hexs(p, mus_last, 2); p = strs(p, " COMM0 "); hexs(p, (uint16_t)MARS_SYS_COMM0, 4);
        text(8, 60, b, C_WHITE);
        text(8, 78, "SOUND LOG (FRAME COMMAND):", C_YEL);
        {
            const uint16_t wp = M_R(R_SND_WP) & 0x1FF;
            for (int r = 0; r < 8; r++) {
                p = b;
                for (int c = 0; c < 6; c++) {
                    const uint16_t e = M_R(R_SLOG((wp - 48 + r * 6 + c) & 0x1FF));
                    p = hexs(p, e >> 8, 2); p = strs(p, "."); p = hexs(p, e & 0xFF, 2);
                    if (c < 5) p = strs(p, " ");
                }
                text(8, 90 + r * 10, b, C_WHITE);
            }
        }
        text(8, 190, "A PHOTO OF THIS PAGE, PLEASE", C_YEL);
        flip();
        cram_text();
    }
}

static uint16_t pal[256] __attribute__((aligned(16)));

int main(void)
{
    char b[64], *p;
    mdp_on = (uint16_t)MARS_SYS_COMM12 == 0x4D50;
    MARS_VDP_DISPMODE = MARS_224_LINES | MARS_VDP_MODE_256 | 0x80;  /* (PRI: the 32X in front of the Genesis' planes) */
    cram_text();
    message("STARTING THE CORE", 0, 0);
    uint16_t id = 0;
    for (int n = 0; n < 1000 && (id = M_R(R_ID)) != M92_ID; n++) { }
    if (id != M92_ID) {
        p = strs(b, "THE CORE'S ID: "); hexs(p, id, 4);
        message("NO M92 CORE IN THE CART", "PUT ITS MEGA-PRO.RBF BY THE .32X", b);
        while (1) { }
    }
    p = strs(b, "CORE "); p = hexs(p, M_R(R_VER), 4); p = strs(p, mdp_on ? "  MD+ MUSIC" : "  NO MD+: NO MUSIC");
    message("THE CORE IS THERE", b, "START: A COIN AND START");
    snd_rp = M_R(R_SND_WP) & 0x1FF;
    (void)M_R(R_START);
    pad_on = 1;

    int status = M92_STATUS, primed = 1, mode_was = 0, x_was = 0;
    uint16_t last = M_R(R_FRONT_FRAME);
    uint32_t t_sec = gTicks, shown = 0, shown_s = 0, frames_s0 = M_R(R_FRAMES), fps_core = 0, mode_at = 0;
    uint32_t copy_now = 0, copy_show = 0, copy_max = 0, copy_max_s = 0, late = 0, late_at = 0, late_show = 0;
    uint32_t cut = 0, fixed = 0, words = 0, packed_n = 0;
    while (1) {
        uint16_t ff, fr;
        uint32_t t_wait = gTicks, t_page = 0;
        for (;;) {
            mus_step();
            ff = M_R(R_FRONT_FRAME); fr = M_R(R_FRONT);
            if (fr != 3 && ff != last) break;
            if (gTicks - t_wait >= 120 && (!t_page || gTicks - t_page >= 60)) { stall_page(gTicks - t_wait, last); t_page = gTicks; }
        }
        (void)M_R(R_LOCK(fr));
        /* a picture published between the read of the front and the lock taking: the writer chose its next buffer with
           the old lock - it may be this one (Mega Man X docs/14). Again. */
        if (M_R(R_FRONT_FRAME) != ff) { late++; continue; }
        if ((uint16_t)(ff - last) > 1) late += (uint16_t)(ff - last) - 1;
        last = ff;
        WDT_W = 0x5A00; WDT_W = 0xA53F;                             /* (count from 0, clock / 8192) */
        m92_purge();
        const uint16_t n = M_P(P_N), flags = M_P(P_FLAGS);
        int ncol = M_P(P_NCOL);
        if ((flags & 1) || n > RUN_CAP) { cut++; continue; }        /* (cut by the core: the last good one stays) */
        if (flags & 2) { fixed++; ncol = 255; }
        const int packed = (flags & 4) != 0;                       /* (docs/07: 8 bits a pixel, 160 words a line) */
        if (packed) packed_n++;
        if (ncol > 255) ncol = 255;
        const int n16 = (0x100 + n + 7) >> 3;
        if (primed) { m92_copy_blkp((const void *)(WIN_C + P_PAL), pal, 32); m92_copy_blkp((const void *)(WIN_C + P_IMG), FB, n16); }
        else { m92_copy_blk((const void *)(WIN_C + P_PAL), pal, 32); m92_copy_blk((const void *)(WIN_C + P_IMG), FB, n16); }
        copy_now = WDT_N;
        if (copy_now > copy_max_s) copy_max_s = copy_now;
        words = n;
        shown++;
        want_mode = packed ? MARS_VDP_MODE_256 : MARS_VDP_MODE_RLE;
        {   /* Mode held a second: STATUS off or on; Mode + X: the copy primed or not */
            const uint16_t pm = pad_md;
            const int there = (pm & SEGA_CTRL_TYPE) == SEGA_CTRL_SIX && pm != 0xFFFF;
            const int mode = there && (pm & SEGA_CTRL_MODE), x = there && (pm & SEGA_CTRL_X);
            if (mode && !mode_was) mode_at = gTicks;
            if (mode && mode_at && gTicks - mode_at >= 60 && !x) { status ^= 1; mode_at = 0; }
            if (mode && x && !x_was) { primed ^= 1; mode_at = 0; }
            mode_was = mode; x_was = x;
        }
        if (gTicks - t_sec >= 60) {
            const uint16_t fr_now = M_R(R_FRAMES);
            fps_core = (uint16_t)(fr_now - frames_s0); frames_s0 = fr_now;
            shown_s = shown; shown = 0; copy_max = copy_max_s; copy_max_s = 0; copy_show = copy_now;
            late_show = late - late_at; late_at = late;
            t_sec += 60;
        }
        if (status) {
            p = strs(b, "P"); p = decs(p, shown_s); p = strs(p, " S"); p = decs(p, fps_core);
            p = strs(p, " C"); p = decs(p, copy_show * 356 / 1000); p = strs(p, "/"); p = decs(p, copy_max * 356 / 1000);
            p = strs(p, packed ? " B" : " W"); p = decs(p, words / 1000); p = strs(p, " L"); p = decs(p, late_show);
            p = strs(p, " X"); p = decs(p, cut); p = strs(p, " F"); p = decs(p, fixed);
            p = strs(p, " D"); p = decs(p, M_R(R_LOST) & 0xFF);
            p = strs(p, primed ? " P" : " K");
            if (mdp_on) p = strs(p, " M+");
            if (packed) { fb_box(216, 8); text(4, 216, b, 255); } else rle_text(b, n16 << 3, 255);
        }
        flip();
        {   /* the new picture's colours in its first blank (0 black; 255 white for the status line unless used) */
            volatile uint16_t *cram = (volatile uint16_t *)&MARS_CRAM;
            while (!(MARS_VDP_FBCTL & MARS_VDP_PEN)) { }
            cram[0] = 0;
            for (int i = 1; i <= ncol; i++) cram[i] = pal[i];
            if (status && ncol < 255) cram[255] = 0x7FFF;
        }
    }
    return 0;
}
