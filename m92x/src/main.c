/* main.c - R-Type Leo MD-FX: the 32X program of the M92 cart (docs/07). MIT (the CD32X BootCamp's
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
 * STATUS (off by default since V22: M92_STATUS, the menu's SCREEN DIAGS): a line at the picture's foot - P pictures shown a second, S the core's frames
 * a second, C the last copy's time / the second's slowest in ms, W the last picture's run words (thousands; B: the
 * picture packed, 8 bits a pixel - the core's choice past 35,840 runs), L pictures
 * missed, X pictures cut by the core (the last good one shown), F pictures in the fixed palette, D the pixels its writer
 * lost (since its start), K or P the copy (plain cache lines / each primed: the menu's COPY), M+ MD+ is there, E effects
 * started. A photograph of it is the console's report. The menu's STATUS turns it off or on. */
#include <stdint.h>
#include "32x.h"
#include "font8x8.h"

#define M92_TITLE "R-Type Leo 32X MD+FX"
#ifndef M92_VER
#define M92_VER "V01"
#endif
#ifndef M92_STATUS
#define M92_STATUS 0
#endif

volatile uint32_t gTicks = 0;
/* (docs/14) breadcrumbs that outlive a reset: SDRAM past the program's end (0x06038A70) and below the master's stack,
   not cleared by crt0 (it clears .bss only). [0] 'CRMB', [1] starts seen, [2] the master's last step, [3] the 68000's
   (COMM14, copied each blank), [4] the slave's, [5] the blank of the master's last step. The next start shows them. */
#define CRUMB ((volatile uint32_t *)0x2603D000)
static inline void crumb(uint32_t v) { CRUMB[2] = v; CRUMB[5] = gTicks; }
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
#define R_DG(k)     (0x40014u + 2u * (k))                              /* (fit 10, docs/12) GA22: columns drawn, from the cache, lines short */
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

/* ---- the pads: Genesis pad 1 (the 68000's blank writes it to COMM8) and pad 2 (COMM10) to the core's inputs: bits 0-3
   right left down up, 4-9 buttons 1-6, 10 start, 11 coin (MiSTer's p1_input / p2_input, m92_window.sv). B = button 1
   (shot), C = button 2, A = button 1 repeated (8 a second; AUTOFIRE: B too). A tap of Start = a coin (sent when Start is
   let go); Start held half a second (pad 1) = the menu (docs/08); Mode = a coin. (V26, docs/49, the owner: "Make A B or
   C start the game. Start is ok for adding coins and going into the options menu. Start cannot be used to also START the
   game.") A, B or C pressed = that player's start as well (V27: always; the game takes it only with a credit, outside play). Pad 2 is player 2 (fit 8
   on, 2 PLAYERS in the menu). */
#define IN_R 0x001
#define IN_L 0x002
#define IN_D 0x004
#define IN_U 0x008
#define IN_B1 0x010
#define IN_B2 0x020
#define IN_START 0x400
#define IN_COIN 0x800
#define R_PAD2(b)   (0x70000u + ((uint32_t)(b) << 1))
static volatile int pad_on, menu_req, menu_open, autofire, two_players;
static volatile uint16_t pad_md, pad_md2, pad_in[2] = { 0xFFFF, 0xFFFF };
static int st_seq[2], st_hold[2], mode_seq[2], mode_prev[2], go_seq[2], abc_prev[2];
static int fit8;

static uint16_t m92_inputs(uint16_t p)
{
    if ((p & SEGA_CTRL_TYPE) == SEGA_CTRL_NONE || p == 0xFFFF) return 0;
    uint16_t b = 0;
    if (p & SEGA_CTRL_RIGHT) b |= IN_R;
    if (p & SEGA_CTRL_LEFT) b |= IN_L;
    if (p & SEGA_CTRL_DOWN) b |= IN_D;
    if (p & SEGA_CTRL_UP) b |= IN_U;
    if ((p & (SEGA_CTRL_B | SEGA_CTRL_Y)) && (!autofire || (gTicks & 4))) b |= IN_B1;   /* (docs/09: X Y Z as A B C) */
    if (p & (SEGA_CTRL_C | SEGA_CTRL_Z)) b |= IN_B2;
    if ((p & (SEGA_CTRL_A | SEGA_CTRL_X)) && (gTicks & 4)) b |= IN_B1;
    return b;
}
static void pad_one(int k, uint16_t p)
{
    uint16_t b = m92_inputs(p);
    const int there = (p & SEGA_CTRL_TYPE) != SEGA_CTRL_NONE && p != 0xFFFF;
    const int st = there && (p & SEGA_CTRL_START), md = there && (p & SEGA_CTRL_MODE) && (p & SEGA_CTRL_TYPE) == SEGA_CTRL_SIX;
    if (st) { if (st_hold[k] < 1000) st_hold[k]++; if (k == 0 && st_hold[k] == 30) menu_req = 1; }
    else { if (st_hold[k] > 0 && (st_hold[k] < 30 || k) && !st_seq[k]) st_seq[k] = 1; st_hold[k] = 0; }
    if (md && !mode_prev[k] && !mode_seq[k]) mode_seq[k] = 1;
    mode_prev[k] = md;
    const int abc = there && (p & (SEGA_CTRL_A | SEGA_CTRL_B | SEGA_CTRL_C | SEGA_CTRL_X | SEGA_CTRL_Y | SEGA_CTRL_Z));
    if (abc && !abc_prev[k] && !go_seq[k]) go_seq[k] = 1;
    /* (V27, docs/50) every new press of A / B / C is a start, with no read of the credits (V26 read them through the poke
       port: after the first demo they read 0 on the console). MAME: a start with no credit does nothing, a start in play
       does nothing (cr.lua), a start in the attract demo with a credit begins a game. */
    abc_prev[k] = abc;
    if (st_seq[k]) { if (st_seq[k] <= 6) b |= IN_COIN; if (++st_seq[k] > 12) st_seq[k] = 0; }
    if (go_seq[k]) { if (go_seq[k] <= 6) b |= IN_START; if (++go_seq[k] > 12) go_seq[k] = 0; }
    if (mode_seq[k]) { if (mode_seq[k] <= 6) b |= IN_COIN; if (++mode_seq[k] > 12) mode_seq[k] = 0; }
    if (b != pad_in[k]) { pad_in[k] = b; (void)M_R(k ? R_PAD2(b) : R_PAD(b)); }
}
static void pad_send(void)                                          /* (each blank) */
{
    pad_md = (uint16_t)MARS_SYS_COMM8; pad_md2 = (uint16_t)MARS_SYS_COMM10;
    if (menu_open) return;                                          /* (the menu reads pad_md; the core is paused) */
    pad_one(0, pad_md);
    if (fit8) pad_one(1, two_players ? pad_md2 : 0xF000);
}
static void cheats_poke(void);
void pri_vbi_handler(void)                                          /* the master's vertical blank */
{
    gTicks++;
    CRUMB[3] = (uint16_t)MARS_SYS_COMM14;
    if (pad_on) pad_send();
    if (pad_on && !menu_open) cheats_poke();                        /* (docs/10: at every blank, as MiSTer's every frame) */
}
/* the effects (sfx.c, docs/08): the slave mixes them; the master starts them from the sound log */
int sfx_init(void); void sfx_play(int cmd); void sfx_stop_all(void); int sfx_has(int cmd); void sfx_feed(void);
extern int sfx_count, sfx_pre_n; extern uint32_t sfx_started, sfx_cart;
extern volatile uint32_t sfx_hold, sfx_held;
#define UNCV(p) ((volatile uint32_t *)((uint32_t)(p) | 0x20000000u))

/* ---- the messages: 8 bits a pixel (the 32X's packed mode), 320 x 224, colours 253-255 grey, yellow, white */
static uint16_t want_mode = MARS_VDP_MODE_256, cur_mode = MARS_VDP_MODE_256;
#define C_WHITE 255
#define C_YEL   254
#define C_GREY  253
static int primed = 1;                                              /* (the menu's COPY: each cache line primed, or plain) */
static int smooth;                                                  /* (docs/09, the menu's SMOOTH: 0 off, 1 each picture 2 blanks,
                                                                       2 AUTO - docs/12: 2 blanks only while the copies are too long for 1) */
static int smooth_auto;                                             /* (AUTO's choice for this second) */
static uint32_t flip_t, held[3];                                    /* (docs/12) pictures held 1, 2, 3+ blanks this second */
static uint32_t t_dg, t_rle, dg_sum, rle_sum, dg_show_ms, rle_show_ms, rt_made, rt_made_s;   /* (docs/36) the post's parts, the status runs made again */
static uint32_t zlate, t_pre, t_post, pre_max, post_max, pre_show, post_show, copy_tot, copy_avg;                                              /* (docs/17) pictures whose palette or line table read back different */
static void flip(void)                                              /* show the other buffer at the next blank */
{
    /* SMOOTH: a copy of about a frame shows some pictures one blank and some two - the motion jerks; held to two blanks
       each, it is an even 30 a second */
    if (smooth == 1 || (smooth == 2 && smooth_auto)) while (gTicks - flip_t < 1) { }
    const uint32_t f0 = flip_t;
    /* (docs/15) the swap asked for during the picture, never in a blank: a swap asked for in a blank takes effect in that
       blank, whose interrupt has already come, so the wait below lasted a whole field and the new picture was shown
       one field in the old colours (V07's videos). Asked
       for during the picture, it happens at the next blank's start with that blank's interrupt: the colours are
       written in the same blank */
    const uint16_t cur = MARS_VDP_FBCTL & MARS_VDP_FS;
    while (MARS_VDP_FBCTL & MARS_VDP_VBLK) { }
    const uint32_t t0 = gTicks;
    MARS_VDP_FBCTL = (uint16_t)(cur ^ 1);
    while ((MARS_VDP_FBCTL & MARS_VDP_FS) == cur) { }
    while (gTicks == t0) { }                                        /* (the blank's interrupt: the buffer's first tick) */
    flip_t = gTicks;
    { const uint32_t d = flip_t - f0; held[d <= 1 ? 0 : d == 2 ? 1 : 2]++; }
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
static uint16_t rt_ws[2][8 * 330]; static int rt_ns[2], rt_rows[2][8]; static char rt_ss[2][44]; static int rt_cs[2] = { -1, -1 };
static const uint8_t bit8[8] = { 0x80, 0x40, 0x20, 0x10, 0x08, 0x04, 0x02, 0x01 };
static int rle_text(int k, int y, const char *s, int at, int c)    /* (docs/12: line k of two, at lines y..y+7; its words) */
{
    uint16_t *rt_w = rt_ws[k]; int *rt_row = rt_rows[k]; char *rt_s = rt_ss[k];
    int rt_n = rt_ns[k], rt_c = rt_cs[k];
    int same = c == rt_c && rt_n;                                   /* (made again only when the text changes) */
    for (int i = 0; same && i < 44; i++) { if (rt_s[i] != s[i]) same = 0; if (!s[i]) break; }
    if (!same) {
        int i = 0; for (; s[i] && i < 43; i++) rt_s[i] = s[i]; rt_s[i] = 0;
        const int len = i < 39 ? i : 39;
        int n = 0;
        for (int r = 0; r < 8; r++) {
            rt_row[r] = n;
            int run_c = 0, run_n = 0;
            for (int x = 0; x < 320; x++) {
                int k = 0;
                if (x >= 4 && x < 4 + len * 8) {
                    int ch = (uint8_t)s[(x - 4) >> 3]; if (ch < 32 || ch > 127) ch = '?';
                    if (font8x8[ch - 32][r] & bit8[(x - 4) & 7]) k = c;   /* (docs/36: a table, not a shift - the SH2 has none by a variable) */
                }
                if (run_n && (k != run_c || run_n == 256)) { rt_w[n++] = (uint16_t)((run_n - 1) << 8 | run_c); run_n = 0; }
                if (!run_n) run_c = k;
                run_n++;
            }
            rt_w[n++] = (uint16_t)((run_n - 1) << 8 | run_c);
        }
        rt_n = n; rt_ns[k] = n; rt_cs[k] = c; rt_made++;
    }
    for (int r = 0; r < 8; r++) FB[y + r] = (uint16_t)(at + rt_row[r]);
    for (int i = 0; i < rt_n; i++) FB[at + i] = rt_w[i];
    return rt_n;
}

/* ---- the music (docs/03): the game's commands to its sound board, from the core's sound log, as the owner's tracks
   (docs/02) through MD+ - the 68000 sends them (crt0.s mdp_play: COMM0 0x03rr, rr = 1 repeated, COMM2 + 1 the track) */
/* (docs/13) intro, loop: a song MD+ would repeat from its start, cut in two by tools/music/mdp_split.py - its first 25 s
   (TrackNNi.wav) played once, then its loop (TrackNNl.wav) repeated from the moment the intro ends; 0: the whole track
   repeated as before (no clean second pass in the file to cut a loop from: mdp_loops.py) */
struct mus { uint8_t cmd, track, rep, intro, loop; };
#define INTRO_TICKS 1498                                            /* (25 s at 59.92 blanks a second: 1,102,500 samples) */
static const struct mus mus_tab[] = {                               /* R-Type Leo (docs/03) */
    { 0x08, 2, 0, 0, 0 }, { 0x01, 3, 1, 12, 13 }, { 0x02, 4, 1, 14, 15 }, { 0x03, 5, 1, 0, 0 }, { 0x04, 6, 1, 0, 0 },
    { 0x09, 7, 1, 0, 0 }, { 0x0A, 8, 1, 16, 17 }, { 0x05, 9, 1, 0, 0 }, { 0x0B, 10, 0, 0, 0 }, { 0x0C, 11, 1, 18, 19 },
};                                                                  /* (0x06, the game over jingle: an effect, docs/08) */
static uint32_t loop_at; static uint8_t loop_tr;                    /* (docs/13) when the loop track takes over, which */
#define MUS_STOP 0x20
#define MUS_FADE 0x21                                               /* (docs/09: R-Type Leo's fade-out, ~7 s in MAME) */
static uint32_t fade_at; static int fade_vol = 255;
static int mdp_on;                                                  /* MD+ is there: the 68000's COMM12 at the start */
static uint16_t snd_rp, mus_last = 0xFFFF;
static uint16_t mq_c[8], mq_a[8]; static int mq_r, mq_w;            /* (the 68000's commands, queued: one at a time) */
static uint32_t snd_n;
/* with MD+ the 68000 writes the cart's registers with RV = 1, and the EverDrive then answers an SH2's cart read with
   garbage (Mega Man X docs/15): the master waits here (in SDRAM, as all of this program) with its interrupts off - the
   blank's pad read is a cart read - and the slave never reads the cart */
static void __attribute__((noinline)) md_rv(uint16_t c, uint16_t a)
{
    uint32_t sr;
    __asm__ volatile("stc sr,%0" : "=r"(sr));
    __asm__ volatile("ldc %0,sr" : : "r"(0xF0));
    crumb(0x2000u | (c >> 8));
    *UNCV(&sfx_hold) = 1;                                           /* (the slave reads effects from the cart: held) */
    for (uint32_t n = 0; sfx_count && !*UNCV(&sfx_held) && n < 4000000u; n++) { }
    crumb(0x2100u | (c >> 8) | (*UNCV(&sfx_held) ? 0 : 0x80));        /* (0x80: the slave did not stop) */
    MARS_SYS_COMM2 = (short)a; MARS_SYS_COMM0 = (short)c;
    for (uint32_t n = 0; MARS_SYS_COMM0 && n < 4000000u; n++) { }
    crumb(0x2200u | (c >> 8) | (MARS_SYS_COMM0 ? 0x80 : 0));          /* (0x80: the 68000 did not answer) */
    *UNCV(&sfx_hold) = 0;
    __asm__ volatile("ldc %0,sr" : : "r"(sr));
}
static void md_send(uint16_t c, uint16_t a) { if (((mq_w + 1) & 7) == mq_r) return; mq_c[mq_w] = c; mq_a[mq_w] = a; mq_w = (mq_w + 1) & 7; }
static uint32_t snd_far, snd_resync;                                /* (V21) pointers not believed; resyncs */
static void mus_step(void)
{
    if (mq_r != mq_w && !MARS_SYS_COMM0) { const uint16_t c = mq_c[mq_r], a = mq_a[mq_r]; mq_r = (mq_r + 1) & 7; if (mdp_on) md_rv(c, a); }
    if (loop_at && (int32_t)(gTicks - loop_at) >= 0) { md_send(0x0301, (uint16_t)(loop_tr - 1)); loop_at = 0; }   /* (docs/13) */
    /* (docs/09) 0x21, R-Type Leo's fade: MD+'s volume (0x15vv, as MegaSD's - not proven on the console) down in 16 steps
       over ~7 s, as MAME fades the song; the next song at full volume again */
    if (fade_at && gTicks - fade_at >= 26) {
        fade_vol -= 16; if (fade_vol <= 0) { fade_vol = 0; fade_at = 0; } else fade_at = gTicks | 1;
        md_send(0x0900, (uint16_t)(0x1500 | fade_vol));
    }
    /* (V21, docs/43) the log's write pointer and its entries read until two reads agree: the console's window read can
       give a stale word (docs/16). One wrong pointer replayed up to 511 old commands at once - on the console, bursts of
       the demo's effects over the silent high-score screen (MAME: no command there) and the commands after it skipped.
       The game sends a few commands a picture: a pointer more than 64 ahead is not believed; three such in a row: the
       log is taken as it stands, nothing replayed */
    uint16_t wp = M_R(R_SND_WP) & 0x1FF;
    for (int t = 0; t < 4; t++) { const uint16_t w2 = M_R(R_SND_WP) & 0x1FF; if (w2 == wp) break; wp = w2; }
    if (((wp - snd_rp) & 0x1FF) > 64) {
        if (++snd_far < 3) return;
        snd_rp = wp; snd_far = 0; snd_resync++; return;
    }
    snd_far = 0;
    for (int k = 0; k < 512 && snd_rp != wp && ((mq_w - mq_r) & 7) < 5; k++) {
        uint8_t cmd = (uint8_t)M_R(R_SLOG(snd_rp));
        for (int t = 0; t < 4; t++) { const uint8_t c2 = (uint8_t)M_R(R_SLOG(snd_rp)); if (c2 == cmd) break; cmd = c2; }
        snd_rp = (snd_rp + 1) & 0x1FF; snd_n++;
        if (cmd == MUS_STOP) { md_send(0x0400, 0); sfx_stop_all(); mus_last = cmd; fade_at = 0; loop_at = 0; continue; }   /* (docs/09: 0x20 stops the effects too, MAME) */
        if (cmd == MUS_FADE) { if (mdp_on) fade_at = gTicks | 1; continue; }
        int music = 0;
        for (unsigned i = 0; i < sizeof mus_tab / sizeof mus_tab[0]; i++)
            if (mus_tab[i].cmd == cmd) {
                if (fade_vol != 255 || fade_at) { fade_at = 0; fade_vol = 255; md_send(0x0900, 0x15FF); }
                if (mus_tab[i].intro) {                             /* (docs/13) the intro once, the loop when it ends */
                    md_send(0x0300, (uint16_t)(mus_tab[i].intro - 1)); loop_tr = mus_tab[i].loop; loop_at = (gTicks + INTRO_TICKS) | 1;
                } else { md_send((uint16_t)(0x0300 | mus_tab[i].rep), (uint16_t)(mus_tab[i].track - 1)); loop_at = 0; }
                mus_last = cmd; music = 1;
            }
        if (!music && sfx_has(cmd)) sfx_play(cmd);
    }
}

static void mus_pause(void)                                         /* (the menu: MD+ pauses; again: resumes, 0x1400 - docs/09) */
{
    if (!mdp_on) return;
    while (MARS_SYS_COMM0) { }
    md_rv(0x0600, 0);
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
        p = strs(p, " PAD "); p = hexs(p, pad_in[0], 4); p = strs(p, " MD "); hexs(p, pad_md, 4);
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

/* ---- the menu (docs/08; Mega Man X CD32X's, the owner's "options menu like Metal Slug's"): Start held half a second.
   The core is paused (fit 8: MiSTer's pause - its CPU stops at the next blank), the music and the effects stop.
   LIVES and DIFFICULTY are the board's DIP switches (MiSTer's .mra): the 68000 writes them into the load port (its
   command 0x08); the game reads them when it starts - RESTART (fit 8: the core reset) starts it again. INFINITE LIVES,
   INVULNERABLE and the rest are MiSTer's .mra cheats, poked into the CPU's RAM through the window (fit 8) at every
   picture while on. Without fit 8 (an older mega-pro.rbf) the menu has LIVES, DIFFICULTY, AUTOFIRE, STATUS, CREDITS. */
#define R_PAUSE     0x40180u
#define R_RUN       0x40182u
#define R_RESET     0x40184u
#define R_POKE_A(a) (0x50000u + ((uint32_t)(a) << 1))
#define R_POKE_V(v) (0x4C000u + ((uint32_t)(v) << 1))
static void poke(uint32_t addr, uint8_t v)                          /* a byte of the CPU's RAM (0xE0000-0xEFFFF) */
{
    const uint32_t w = (addr - 0xE0000u) >> 1;
    (void)M_R(R_POKE_A(w & 0x7FFF));
    (void)M_R(R_POKE_V(((addr & 1) ? 0x200u : 0x100u) | v));
    /* (V24, docs/46) the write waits for the SRAM's writer port, and the window writes it at the poke address standing
       then: the next poke's address read before that moved this byte there - INVULNERABLE's 0x60 (E286A) went into the
       ship's flags (E27FC: bits 5-6 = flip X / Y) and the ship was drawn upside down and backwards. The bench's longest
       wait: 103 clocks (2.6 us); 32 reads of a register here (~10 us or more) before anything else reaches the window. */
    for (int n = 0; n < 32; n++) (void)M_R(0x40012u);
}
#define R_PEEK      0x40010u                                        /* (fit 8) register 8: the word at the poke's address */
#define R_PEEK_BUSY 0x40012u
static int peek(uint32_t addr)                                      /* a byte of the CPU's RAM, or -1 */
{
    const uint32_t w = (addr - 0xE0000u) >> 1;
    (void)M_R(R_POKE_A(w & 0x7FFF));
    /* (V27, docs/50) every read here twice and the word read until two agree: a single window read on the console can
       give the previous read's value (docs/16, docs/43) - the peek's word then read as the busy register's 0 */
    for (int n = 0; n < 64; n++) if (!(M_P(R_PEEK_BUSY) & 1)) {
        uint16_t v = M_P(R_PEEK);
        for (int t = 0; t < 4; t++) { const uint16_t v2 = M_P(R_PEEK); if (v2 == v) break; v = v2; }
        return (addr & 1) ? v >> 8 : v & 0xFF;
    }
    return -1;
}
/* the stage select (docs/09; the owner: "add level loading to the options"): as MiSTer's "Starting Stage" cheats
   (type 11: at every frame, the byte written when it reads the first stage's value) - the game starts there; once that
   stage is cleared the byte moves on and the cheat no longer matches. R-Type Leo's byte (0xE21D7, 0 = Area 1) found in
   MAME (tools/m0/stage.lua: the RAM at each area), checked in MAME: the game starts at the chosen one (its music). */
#define STAGE_ADDR 0xE21D7u
#define GAME_STATE 0xE229Du
#define GAME_IN_PLAY 1
#define STAGE_FIRST 0
#define N_STAGE 6
static const char *const stage_name[N_STAGE] = { "AREA 1", "AREA 2", "AREA 3", "AREA 4", "AREA 5", "FINAL AREA" };
static int opt_stage;
/* (docs/16) A / START on STAGE: the core reset and, once the game takes a coin, a coin and start sent for player 1 - the
   new game starts in the chosen stage at once, not at the next game the player starts. The core's frames from the reset
   to the first coin that counts, measured in MAME (tools/m0/lsel.lua): 450 (400 lost); 150 more for safety. */
#define AUTO_START_FR 600
static int auto_go;
static uint16_t auto_f0;
struct pk { uint32_t a; uint8_t v; };
struct cheat { const char *name; struct pk p1[3], p2[3]; };       /* (MiSTer's .mra cheats: a byte each, every picture) */
static const char *const lives_name[4] = { "3", "2", "4", "5" };  /* (R-Type Leo (World).mra: DIP bits 0-1) */
static const struct cheat cheats[] = {
    { "INFINITE LIVES", { { 0xE229A, 0x06 } }, { { 0xE229B, 0x06 } } },
    { "INVULNERABLE",   { { 0xE286A, 0x60 }, { 0xE27FD, 0x80 } }, { { 0xE28EA, 0x60 }, { 0xE287D, 0x80 } } },
    { "MAXIMUM POWER",  { { 0xE2855, 0x38 } }, { { 0xE28D5, 0x38 } } },
};
#define N_CHEAT ((int)(sizeof cheats / sizeof cheats[0]))
static const char *const diff_name[4] = { "NORMAL", "EASY", "HARD", "VERY EASY" };
static int status = M92_STATUS, opt_lives, opt_diff, opt_nocont, opt_demo, cheat_on[N_CHEAT], credits_page;
static uint16_t dip_sent;
static int hs_state;                                                /* (below: 1 once the game's table is there) */
static void cheats_poke(void)                                       /* (every blank: pri_vbi_handler) */
{
    /* (V19, docs/41) not before the game has done its RAM test: hs_state is 1 once the high-score table has been seen
       not ready since the core's start or reset and then ready. Saved cheats were poked from the first blank - into the
       RAM the game was testing: WORK RAM BYTE / WORD CHECK NG, the game stopped (and a RESTART with them on the same) */
    if (!fit8 || hs_state == 0) return;
    /* (V25, docs/48) only while a game is in play (0xE229D, the game's state: 1 in play; 9 the ship's launch, 8 / 0x0B / 3
       an area's end, 0 the title and the attract mode - MAME). INFINITE LIVES' 6 at 0xE229A on the title screen stops
       the game from starting: a coin counts, START does nothing (MAME, the poke alone). */
    /* (V27, docs/50) and only in a game a player started: the attract demo is in play too (state 1) but never passes the
       ship's launch (9) - MAME */
    static int real_game;
    const int st = peek(GAME_STATE);
    if (st == 9) real_game = 1; else if (st == 0) real_game = 0;
    if (st != GAME_IN_PLAY || !real_game) return;
    if (opt_stage && peek(STAGE_ADDR) == STAGE_FIRST) poke(STAGE_ADDR, (uint8_t)(STAGE_FIRST + opt_stage));
    for (int c = 0; c < N_CHEAT; c++) if (cheat_on[c])
        for (int k = 0; k < 3; k++) {
            if (cheats[c].p1[k].a) poke(cheats[c].p1[k].a, cheats[c].p1[k].v);
            if (two_players && cheats[c].p2[k].a) poke(cheats[c].p2[k].a, cheats[c].p2[k].v);
        }
}
static uint16_t dip_word(void) { return (uint16_t)(opt_lives | opt_diff << 2 | opt_nocont << 5 | opt_demo << 6); }   /* (the .mra's bits) */
/* ---- the save (docs/11; the owner: "All games can save"): bank 31, the EverDrive's battery RAM, kept on its SD card as
   MEGA/gamedata/<the .32X's name>/bram.srm (the header's RA entry; the BootCamp's docs/14, Mega Man X docs/16). The
   68000 copies its first 256 odd bytes into its RAM at the start (crt0.s sav_buf); the master reads them (0x0A), sends
   them back (0x0B) and has them written (0x0C, through md_rv). The record: "M9S" + the game, version 1, flags (bit 0:
   the high scores in it), the options at 6-15, the high-score bytes at 16, the sum of bytes 0-253 at 254 and its
   complement at 255 - anything else reads as no save.
   The high scores as MAME's hiscore plugin keeps them (plugins/hiscore/hiscore.dat): the game's own table in the CPU's
   RAM, put back once the game has written its defaults (each part's first and last bytes as the file says) and read
   every half second after; a change is saved once it has stood 3 s. R-Type Leo's entry also names four bytes of video
   RAM (0xDC148-0xDC154, the HUD's HI digits): measured in MAME, the HUD draws them from 0xE2256 when it appears (frame
   ~1,400; the table is ready at ~500), so the poke port's CPU RAM is enough. The table is put back only after it has
   been seen not ready since the core's start or reset (the RAM test), never from what the SRAM held before. */
struct hse { uint32_t a; uint16_t n; uint8_t s, e; };
static const struct hse hs_tab[] = { { 0xE221E, 0x38, 0x40, 0x20 }, { 0xE2256, 3, 0x40, 0x01 } };
#define HS_N 59
#define N_HSE ((int)(sizeof hs_tab / sizeof hs_tab[0]))
#define SAV_OPT 6
#define SAV_HS 16
static uint8_t sav[256];
static int sav_ok, sav_n, hs_state, hs_seen_not, hs_dirty, hs_put;
static uint32_t hs_t, hs_dirty_t;
static uint8_t hs_cur[HS_N], hs_last[HS_N];
static uint16_t md_cmd(uint16_t c, uint16_t a)                      /* a 68000 command that does not touch the cart */
{
    for (uint32_t n = 0; MARS_SYS_COMM0 && n < 4000000u; n++) { }
    MARS_SYS_COMM2 = (short)a; MARS_SYS_COMM0 = (short)c;
    for (uint32_t n = 0; MARS_SYS_COMM0 && n < 4000000u; n++) { }
    return (uint16_t)MARS_SYS_COMM2;
}
static inline uint32_t ints_off(void) { uint32_t sr; __asm__ volatile("stc sr,%0" : "=r"(sr)); __asm__ volatile("ldc %0,sr" : : "r"(sr | 0xF0)); return sr; }
static inline void ints_on(uint32_t sr) { __asm__ volatile("ldc %0,sr" : : "r"(sr)); }
static int peek_m(uint32_t a) { const uint32_t sr = ints_off(); const int v = peek(a); ints_on(sr); return v; }   /* (the blank's cheats use the same port) */
static void poke_m(uint32_t a, uint8_t v) { const uint32_t sr = ints_off(); poke(a, v); ints_on(sr); }
static uint8_t sav_sum(void) { uint8_t x = 0; for (int i = 0; i < 254; i++) x = (uint8_t)(x + sav[i]); return x; }
static void sav_opts_get(uint8_t *o)
{
    o[0] = (uint8_t)opt_lives; o[1] = (uint8_t)opt_diff; o[2] = (uint8_t)opt_nocont; o[3] = (uint8_t)opt_demo;
    o[4] = (uint8_t)autofire; o[5] = (uint8_t)two_players; o[6] = (uint8_t)smooth; o[7] = (uint8_t)primed; o[8] = (uint8_t)status;
    o[9] = 0; for (int c = 0; c < N_CHEAT; c++) if (cheat_on[c]) o[9] |= (uint8_t)(1 << c);
}
static void sav_load(void)                                          /* (at the start: the options before the game's start) */
{
    for (int i = 0; i < 256; i++) sav[i] = (uint8_t)md_cmd(0x0A00, (uint16_t)i);
    sav_ok = sav[0] == 'M' && sav[1] == '9' && sav[2] == 'S' && sav[3] == '1' && sav[4] == 1
          && sav[254] == sav_sum() && sav[255] == (uint8_t)~sav_sum();
    if (!sav_ok) { for (int i = 0; i < 256; i++) sav[i] = 0; return; }
    const uint8_t *o = sav + SAV_OPT;
    opt_lives = o[0] & 3; opt_diff = o[1] & 3; opt_nocont = o[2] & 1; opt_demo = o[3] & 1;
    autofire = o[4] & 1; two_players = fit8 && (o[5] & 1); smooth = o[6] <= 2 ? o[6] : 0; primed = o[7] & 1; status = o[8] <= 2 ? o[8] : 0;
    for (int c = 0; c < N_CHEAT; c++) cheat_on[c] = fit8 && ((o[9] >> c) & 1);
}
static void sav_write(void)                                         /* (the options now, the table when it is the game's) */
{
    sav[0] = 'M'; sav[1] = '9'; sav[2] = 'S'; sav[3] = (uint8_t)'1'; sav[4] = 1;
    sav_opts_get(sav + SAV_OPT);
    if (hs_state == 1) { for (int i = 0; i < HS_N; i++) sav[SAV_HS + i] = hs_last[i]; sav[5] |= 1; }
    sav[254] = sav_sum(); sav[255] = (uint8_t)~sav[254];
    crumb(0x4000);
    for (int i = 0; i < 256; i++) md_cmd(0x0B00, (uint16_t)(i << 8 | sav[i]));
    md_rv(0x0C00, 0);
    sav_ok = 1; sav_n++;
}
static int hs_read(uint8_t *d)
{
    int k = 0;
    for (int e = 0; e < N_HSE; e++) for (int i = 0; i < hs_tab[e].n; i++) { const int v = peek_m(hs_tab[e].a + (uint32_t)i); if (v < 0) return 0; d[k++] = (uint8_t)v; }
    return 1;
}
static int hs_ready(void)
{
    for (int e = 0; e < N_HSE; e++)
        if (peek_m(hs_tab[e].a) != hs_tab[e].s || peek_m(hs_tab[e].a + hs_tab[e].n - 1u) != hs_tab[e].e) return 0;
    return 1;
}
static void hs_step(void)                                           /* (the main loop; every half second) */
{
    if (!fit8 || gTicks - hs_t < 30) return;
    hs_t = gTicks;
    if (hs_state == 0) {
        if (!hs_ready()) { hs_seen_not = 1; return; }
        if (!hs_seen_not) return;
        if (sav_ok && (sav[5] & 1)) {                               /* the saved table into the game's */
            int k = 0;
            for (int e = 0; e < N_HSE; e++) for (int i = 0; i < hs_tab[e].n; i++) poke_m(hs_tab[e].a + (uint32_t)i, sav[SAV_HS + k++]);
            hs_put++;
        }
        if (hs_read(hs_last)) hs_state = 1;
        return;
    }
    if (!hs_read(hs_cur)) return;
    int d = 0;
    for (int i = 0; i < HS_N; i++) if (hs_cur[i] != hs_last[i]) { hs_last[i] = hs_cur[i]; d = 1; }
    if (d) { hs_dirty = 1; hs_dirty_t = gTicks; return; }
    if (hs_dirty && gTicks - hs_dirty_t >= 180) { hs_dirty = 0; sav_write(); }
}
enum { M_RESUME, M_LIVES, M_DIFF, M_CONT, M_DEMO, M_CHEAT0 };   /* (V25: STAGE and RESTART gone - the owner) */
#define M_AUTO      (M_CHEAT0 + N_CHEAT)
#define M_TWO       (M_AUTO + 1)
#define M_SMOOTH    (M_AUTO + 2)
#define M_COPY      (M_AUTO + 3)
#define M_STATUS    (M_AUTO + 4)
#define M_CREDITS   (M_AUTO + 5)
#define M_N         (M_AUTO + 6)
static void menu_text(int row, const char *t, int sel, int grey)
{
    char b[44], *p = strs(b, sel ? "> " : "  "); strs(p, t);
    text(40, 26 + row * 9, b, grey ? C_GREY : sel ? C_YEL : C_WHITE);
}
static void menu_draw(int sel)
{
    char b[44], *p;
    for (int k = 0; k < 2; k++) {
        fb_setup();
        if (credits_page) {
            text(40, 40, M92_TITLE " " M92_VER, C_YEL);
            text(40, 64, "PORTED BY MICRONUT99", C_WHITE);
            text(40, 88, "THE ARCADE IN THE EVERDRIVE", C_WHITE);
            text(40, 99, "PRO'S FPGA: MISTER'S IREM M92", C_WHITE);
            text(40, 110, "CORE (GPL-2.0)", C_WHITE);
            text(40, 134, "REFERENCE: MAME", C_WHITE);
            text(40, 158, "R-TYPE LEO (C) IREM 1992", C_GREY);
            text(40, 190, "ANY BUTTON: BACK", C_WHITE);
        } else {
            text(40, 12, M92_TITLE " " M92_VER " - PAUSED", C_YEL);   /* (docs/16: the version in every video of the menu) */
            menu_text(M_RESUME, "RESUME", sel == M_RESUME, 0);
            p = strs(b, "LIVES           < "); p = strs(p, lives_name[opt_lives]); strs(p, " >"); menu_text(M_LIVES, b, sel == M_LIVES, 0);
            p = strs(b, "DIFFICULTY      < "); p = strs(p, diff_name[opt_diff]); strs(p, " >"); menu_text(M_DIFF, b, sel == M_DIFF, 0);
            menu_text(M_CONT, opt_nocont ? "CONTINUE        < NO >" : "CONTINUE        < YES >", sel == M_CONT, 0);
            menu_text(M_DEMO, opt_demo ? "DEMO SOUNDS     < ON >" : "DEMO SOUNDS     < OFF >", sel == M_DEMO, 0);
            for (int c = 0; c < N_CHEAT; c++) {
                p = strs(b, cheats[c].name); while (p < b + 15) *p++ = ' '; *p = 0;   /* (15 + " < " = the 18th letter) */
                strs(p, cheat_on[c] ? " < ON >" : " < OFF >"); menu_text(M_CHEAT0 + c, b, sel == M_CHEAT0 + c, !fit8);
            }
            menu_text(M_AUTO, autofire ? "AUTOFIRE        < ON >" : "AUTOFIRE        < OFF >", sel == M_AUTO, 0);
            menu_text(M_TWO, two_players ? "2 PLAYERS       < ON >" : "2 PLAYERS       < OFF >", sel == M_TWO, !fit8);
            menu_text(M_SMOOTH, smooth == 2 ? "SMOOTH 30       < AUTO >" : smooth ? "SMOOTH 30       < ON >" : "SMOOTH 30       < OFF >", sel == M_SMOOTH, 0);
            menu_text(M_COPY, primed ? "COPY            < SAFE >" : "COPY            < FAST >", sel == M_COPY, 0);
            menu_text(M_STATUS, status == 2 ? "SCREEN DIAGS    < FULL >" : status ? "SCREEN DIAGS    < ON >" : "SCREEN DIAGS    < OFF >", sel == M_STATUS, 0);
            menu_text(M_CREDITS, "CREDITS", sel == M_CREDITS, 0);
            const int y = 26 + M_N * 9 + 2;
            if (sel == M_LIVES || sel == M_DIFF || sel == M_CONT || sel == M_DEMO) text(40, y, "AT THE GAME'S NEXT START", C_GREY);
            else if (sel == M_TWO) text(40, y, "PAD 2 PLAYS PLAYER 2", C_GREY);
            else if (sel == M_SMOOTH) text(40, y, smooth == 2 ? "EVEN 30 ONLY WHEN 60 CANNOT BE" : "AN EVEN 30 PICTURES A SECOND", C_GREY);
            else if (sel == M_STATUS) text(40, y, "ON: ONE LINE  FULL: TWO LINES", C_GREY);
            else if (sel == M_COPY) text(40, y, "FAST: ~10 % QUICKER; WRONG DOTS?", C_GREY);
            else if (!fit8 && sel >= M_CHEAT0 && sel < M_AUTO) text(40, y, "NEEDS THE FIT 8 CORE", C_GREY);
            else if (sel == M_RESUME) {                             /* (docs/11) the save: kept on the SD card */
                p = strs(b, sav_ok ? "SAVED: OPTIONS" : "NO SAVE YET"); if (sav_ok && (sav[5] & 1)) p = strs(p, ", HIGH SCORES");
                text(40, y, b, C_GREY);
            }
            text(160 - 20 * 4, 191, "Ported by MicroNut99", C_GREY);   /* (the owner: centred near the foot, after CREDITS) */
            text(40, 202, "UP/DOWN PICK  LEFT/RIGHT SET", C_WHITE);
            text(40, 212, "A/START: DO IT   B: BACK", C_WHITE);
        }
        flip();
        cram_text();
    }
}
static uint16_t menu_pad(void)                                      /* the Genesis buttons pressed since the last call */
{
    static uint16_t prev = 0xFFFF;
    uint16_t p = pad_md;
    if ((p & SEGA_CTRL_TYPE) == SEGA_CTRL_NONE || p == 0xFFFF) p = 0;
    p &= 0x0FFF;
    const uint16_t hit = p & (uint16_t)~prev;
    prev = p;
    return hit;
}
static void md_rv(uint16_t c, uint16_t a);
static void mus_pause(void);
static uint16_t *last_p;
static void menu(void)
{
    menu_open = 1; crumb(0x1000);
    const uint32_t menu_t0 = gTicks;                                /* (docs/13: the intro's clock stops with the music) */
    if (fit8) (void)M_R(R_PAUSE);
    mus_pause(); sfx_stop_all();
    pad_in[0] = pad_in[1] = 0; (void)M_R(R_PAD(0)); if (fit8) (void)M_R(R_PAD2(0));   /* (no button left held) */
    int sel = 0, restart = 0;
    uint8_t o0[10], o1[10];
    sav_opts_get(o0);
    credits_page = 0;
    (void)menu_pad();
    { uint32_t t = gTicks; while (gTicks - t < 2) { } (void)menu_pad(); }
    crumb(0x1001);
    menu_draw(sel);
    crumb(0x1002);
    for (;;) {
        { uint32_t t = gTicks; while (gTicks == t) { } }
        const uint16_t hit = menu_pad();
        if (!hit) continue;
        if (credits_page) { credits_page = 0; menu_draw(sel); continue; }
        if (hit & SEGA_CTRL_UP) sel = (sel + M_N - 1) % M_N;
        if (hit & SEGA_CTRL_DOWN) sel = (sel + 1) % M_N;
        const int d = (hit & SEGA_CTRL_RIGHT) ? 1 : (hit & SEGA_CTRL_LEFT) ? -1 : 0;
        const int act = (hit & (SEGA_CTRL_A | SEGA_CTRL_START)) != 0;
        if (d || act) {
            if (sel == M_LIVES) opt_lives = (opt_lives + (d ? d : 1) + 4) & 3;
            if (sel == M_DIFF) opt_diff = (opt_diff + (d ? d : 1) + 4) & 3;
            if (sel == M_CONT) opt_nocont ^= 1;
            if (sel == M_DEMO) opt_demo ^= 1;
            if (sel >= M_CHEAT0 && sel < M_AUTO && fit8) cheat_on[sel - M_CHEAT0] ^= 1;
            if (sel == M_AUTO) autofire ^= 1;
            if (sel == M_TWO && fit8) two_players ^= 1;
            if (sel == M_SMOOTH) smooth = (smooth + (d < 0 ? 2 : 1)) % 3;
            if (sel == M_COPY) primed ^= 1;
            if (sel == M_STATUS) status = (status + (d < 0 ? 2 : 1)) % 3;
        }
        if (hit & SEGA_CTRL_B) break;
        if (act) {
            if (sel == M_RESUME) break;
            if (sel == M_CREDITS) credits_page = 1;
        }
        menu_draw(sel);
    }
    while (pad_md & (SEGA_CTRL_START | SEGA_CTRL_A | SEGA_CTRL_B) && (pad_md & SEGA_CTRL_TYPE) != SEGA_CTRL_NONE) { }
    st_hold[0] = 1000; st_seq[0] = 0;                               /* (not again until Start is let go) */
    crumb(0x1003);
    if (dip_word() != dip_sent) { while (MARS_SYS_COMM0) { } md_rv(0x0800, dip_word()); dip_sent = dip_word(); }
    menu_req = 0;
    sav_opts_get(o1);
    { int ch = 0; for (int i = 0; i < 10; i++) if (o0[i] != o1[i]) ch = 1; if (ch || (restart && hs_dirty)) { hs_dirty = 0; sav_write(); } }
    if (restart) hs_state = hs_seen_not = 0;                       /* (the game's RAM test, then the table put back again) */
    if (restart) {                                                  /* (docs/10: the song stopped, not resumed, and no fade left) */
        (void)M_R(R_RESET); if (last_p) *last_p = 0xFFFF;
        mq_r = mq_w; fade_at = 0; loop_at = 0;
        if (mdp_on) { while (MARS_SYS_COMM0) { } md_rv(0x0400, 0); if (fade_vol != 255) { fade_vol = 255; md_rv(0x0900, 0x15FF); } }
    } else mus_pause();
    if (loop_at) loop_at = (loop_at + (gTicks - menu_t0)) | 1;
    if (fit8) (void)M_R(R_RUN);
    auto_go = 0;
    if (restart == 2) { auto_f0 = M_R(R_FRAMES); auto_go = 1; }
    menu_open = 0; crumb(0x1004);
}

static uint16_t pal[256] __attribute__((aligned(16)));

int main(void)
{
    char b[64], *p;
    mdp_on = (uint16_t)MARS_SYS_COMM12 == 0x4D50;
    MARS_VDP_DISPMODE = MARS_224_LINES | MARS_VDP_MODE_256 | 0x80;  /* (PRI: the 32X in front of the Genesis' planes) */
    cram_text();
    {   /* (docs/14) the last run's breadcrumbs: where each CPU was when it stopped - a photograph of this line */
        char cb[48], *q = cb; cb[0] = 0;
        if (CRUMB[0] == 0x43524D42u) {
            CRUMB[1]++;
            q = strs(q, "LAST "); q = decs(q, CRUMB[1]); q = strs(q, " M"); q = hexs(q, CRUMB[2], 4);
            q = strs(q, " K"); q = hexs(q, CRUMB[3], 4); q = strs(q, " S"); q = hexs(q, CRUMB[4], 4);
            q = strs(q, " T"); q = decs(q, CRUMB[5]);
        } else { CRUMB[0] = 0x43524D42u; CRUMB[1] = 0; }
        CRUMB[2] = 0x0001; CRUMB[3] = 0; CRUMB[4] = 0; CRUMB[5] = 0;
        message("STARTING THE CORE", cb[0] ? cb : 0, 0);
    }
    uint16_t id = 0;
    for (int n = 0; n < 1000 && (id = M_R(R_ID)) != M92_ID; n++) { }
    if (id != M92_ID) {
        p = strs(b, "THE CORE'S ID: "); hexs(p, id, 4);
        message("NO M92 CORE IN THE CART", "PUT ITS MEGA-PRO.RBF BY THE .32X", b);
        while (1) { }
    }
    fit8 = M_R(R_VER) >= 0x0101;
    p = strs(b, "CORE "); p = hexs(p, M_R(R_VER), 4); p = strs(p, mdp_on ? "  MD+ MUSIC" : "  NO MD+: NO MUSIC");
    message("THE CORE IS THERE", b, "START HELD: THE MENU");
    sav_load();                                                     /* (docs/11) the options from the SD card's save */
    if (dip_word()) { md_rv(0x0800, dip_word()); dip_sent = dip_word(); }   /* (before the start: the game reads them then) */
    snd_rp = M_R(R_SND_WP) & 0x1FF;
    sfx_init();                                                     /* (before the start: the cart is still the mapper's) */
    (void)M_R(R_START);
    pad_on = 1;

    uint16_t last = M_R(R_FRONT_FRAME);
    last_p = &last;
    uint32_t t_sec = gTicks, shown = 0, shown_s = 0, frames_s0 = M_R(R_FRAMES), fps_core = 0;
    uint32_t copy_now = 0, copy_show = 0, copy_max = 0, copy_max_s = 0, late = 0, late_at = 0, late_show = 0;
    uint32_t cut = 0, fixed = 0, words = 0, packed_n = 0;
    /* (docs/12) the FULL line: GA22's counts (fit 10's registers 10-12, read each picture: 16 bits wrap within a second),
       the copy's nanoseconds a word and its share of the second, the blanks each picture was held */
    const uint16_t ver = M_R(R_VER); const int fitn = ver >= 0x0103 ? 10 : ver >= 0x0102 ? 9 : ver >= 0x0101 ? 8 : 7;
    /* (docs/35) core 0x0203 on: registers 10-12 are the PSRAM's measure - words that were not settled a clock before
       they were taken (all reads / the tile rows'), the mapper's steals of a chip */
    const int psm = ver >= 0x0203 && ver < 0x0300;
    /* (docs/39) core 0x0207 on: registers 10, 11 the mapper's steals of chip 0 / 1, 13 those of 3 clocks or less, 14-15 the
       last longer one (its cart address, chip, length) - the second status line shows them, so SCREEN DIAGS goes to FULL */
    const int srec = ver >= 0x0207 && ver < 0x0300;
    { extern int sfx_fxbuf; sfx_fxbuf = ver >= 0x0209 && ver < 0x0300; }   /* (docs/42) the effects through the window */
    /* (V22: the owner, 2 Dec - SCREEN DIAGS off unless asked for in the menu; V18-V21 set FULL here) */
    uint16_t sr_last = 0; uint32_t sr_acc = 0, sr_show = 0, sr_hi = 0, sr_lo = 0;
    uint16_t dg_last[3] = { 0, 0, 0 }; uint32_t dg_acc[3] = { 0, 0, 0 }, dg_show[3] = { 0, 0, 0 };
    if (fitn >= 10) for (int k = 0; k < 3; k++) dg_last[k] = M_R(R_DG(k));
    if (srec) sr_last = M_R(R_DG(3));
    uint32_t copy_sum = 0, copy_words = 0, copy_sum_s = 0, ns_word = 0, held_s[3] = { 0, 0, 0 }, slow_s = 0;
    while (1) {
        uint16_t ff, fr;
        uint32_t t_wait = gTicks, t_page = 0;
        for (;;) {
            if (menu_req) { menu(); t_wait = gTicks; t_page = 0; frames_s0 = M_R(R_FRAMES); t_sec = gTicks; shown = 0; late_at = late; copy_max_s = 0; }
            if (auto_go && (uint16_t)(M_R(R_FRAMES) - auto_f0) >= AUTO_START_FR) { auto_go = 0; st_seq[0] = 1; }   /* (docs/16) */
            crumb(0x3000); mus_step(); sfx_feed();
            crumb(0x3001); hs_step();
            crumb(0x3002);
            ff = M_R(R_FRONT_FRAME); fr = M_R(R_FRONT);
            /* (docs/36) the game draws some sprites in turn a frame each - the ship and its white copy (MiSTer's frames 1,480-1,487):
               at 60 a second that is a steady ship. The 32X shows every second or third frame; frames of both parities and the
               ship blinks (the owner, 1 Dec: "RType never blinks"). So only frames of the same parity as the last one shown are
               taken - unless none has come for 3 blanks (a picture the core cut, the menu): then any, and that parity from then on */
            if (fr != 3 && ff != last && (!((uint16_t)(ff - last) & 1) || gTicks - t_wait >= 3)) break;
            if (gTicks - t_wait >= 120 && (!t_page || gTicks - t_page >= 60)) { stall_page(gTicks - t_wait, last); t_page = gTicks; }
        }
        crumb(0x3010); (void)M_R(R_LOCK(fr));
        /* a picture published between the read of the front and the lock taking: the writer chose its next buffer with
           the old lock - it may be this one (Mega Man X docs/14). Again. */
        if (M_R(R_FRONT_FRAME) != ff) { late++; continue; }
        if ((uint16_t)(ff - last) > 1) late += (uint16_t)(ff - last) - 1;
        last = ff;
        const uint32_t w_lock = WDT_N;                              /* (docs/18: the stopwatch runs from the last swap) */
        m92_purge();
        const uint16_t n = M_P(P_N), flags = M_P(P_FLAGS);
        int ncol = M_P(P_NCOL);
        if ((flags & 1) || n > RUN_CAP) { cut++; continue; }        /* (cut by the core: the last good one stays) */
        if (flags & 2) { fixed++; ncol = 255; }
        const int packed = (flags & 4) != 0;                       /* (docs/07: 8 bits a pixel, 160 words a line) */
        if (packed) packed_n++;
        if (ncol > 255) ncol = 255;
        const int n16 = (0x100 + n + 7) >> 3;
        const int np = (ncol + 8) >> 3;                             /* (docs/12: the colours used, not all 256) */
        /* (docs/18) the palette past the cache, each word read three times running: the first read of a window line may
           come back as the old line's word (V11 on the console: single reads disagreed on every picture - Z rose by 2 a
           picture), the second is the line's own (Mega Man X's docs/12), the third checks it */
        for (int i = 0; i < np * 8; i++) {
            (void)M_R(P_PAL + 2 * i);
            uint16_t v = M_R(P_PAL + 2 * i);
            const uint16_t v3 = M_R(P_PAL + 2 * i);
            if (v3 != v) { zlate++; v = M_P(P_PAL + 2 * i); }
            pal[i] = v;
        }
        int nb = n16;
        if (packed && status) nb -= (status == 2 ? 17 : 8) * (STRIDE8 >> 3);   /* (docs/18) the lines under the status box: not copied */
        if (primed) m92_copy_blkp((const void *)(WIN_C + P_IMG), FB, nb);
        else m92_copy_blk((const void *)(WIN_C + P_IMG), FB, nb);
        /* (docs/28) the long lines of the owner's videos (fits 10b-17 alike): one picture line shown from another place - a
           line table word that came back as an old word from the window (V11 checked it only without the primer). Packed:
           the table is fixed, written here. Run-length: the table read again past the cache (each line's runs summed and
           read again cost 22 ms a picture in ares - R-Type Leo P30 -> P20: not kept). */
        if (packed) {
            for (int i = 0; i < 224; i++) { const uint16_t v = (uint16_t)(LINE0 + i * STRIDE8); if (FB[i] != v) { FB[i] = v; zlate++; } }
        } else {
            for (int i = 0; i < 224; i++) { const uint16_t v = M_P(P_IMG + 2 * i); if (v != FB[i]) { FB[i] = v; zlate++; } }
        }
        const uint32_t w_copy = WDT_N;
        copy_now = w_copy - w_lock;
        copy_sum += copy_now; copy_words += (uint32_t)(np + n16) << 3;
        if (fitn >= 10) for (int k = 0; k < 3; k++) { const uint16_t v = M_R(R_DG(k)); dg_acc[k] += (uint16_t)(v - dg_last[k]); dg_last[k] = v; }
        if (srec) { const uint16_t v = M_R(R_DG(3)); sr_acc += (uint16_t)(v - sr_last); sr_last = v; }
        t_dg = WDT_N - w_copy; dg_sum += t_dg;
        if (copy_now > copy_max_s) copy_max_s = copy_now;
        pre_max += t_pre; post_max += t_post; copy_tot += copy_now;
        words = n;
        shown++;
        want_mode = packed ? MARS_VDP_MODE_256 : MARS_VDP_MODE_RLE;
        if (gTicks - t_sec >= 60) {
            const uint16_t fr_now = M_R(R_FRAMES);
            fps_core = (uint16_t)(fr_now - frames_s0); frames_s0 = fr_now;
            shown_s = shown; copy_max = copy_max_s; copy_max_s = 0; copy_show = copy_now; { const uint32_t q = shown ? shown : 1; pre_show = (pre_max + q / 2) / q; post_show = (post_max + q / 2) / q; copy_avg = (copy_tot + q / 2) / q; } pre_max = post_max = copy_tot = 0; shown = 0;
            ns_word = copy_words ? (uint32_t)((uint64_t)copy_sum * 356000u / copy_words) : 0;
            copy_sum_s = copy_sum; copy_sum = 0; copy_words = 0;
            for (int k = 0; k < 3; k++) { held_s[k] = held[k]; held[k] = 0; dg_show[k] = dg_acc[k]; dg_acc[k] = 0; }
            if (srec) { sr_show = sr_acc; sr_acc = 0; sr_hi = M_R(R_DG(4)); sr_lo = M_R(R_DG(5)); }
            { const uint32_t q = shown_s ? shown_s : 1; dg_show_ms = dg_sum * 356 / 1000 / q; rle_show_ms = rle_sum * 356 / 1000 / q; } dg_sum = rle_sum = 0; rt_made_s = rt_made; rt_made = 0;
            /* SMOOTH AUTO: two blanks a picture while a copy took longer than a blank's 16.7 ms (some held 2, some 1: the
               motion jerks); one again after two seconds with every copy under 14 ms */
            if (copy_max * 356 / 1000 >= 17) { smooth_auto = 1; slow_s = 0; }
            else if (copy_max * 356 / 1000 < 14 && ++slow_s >= 2) smooth_auto = 0;
            late_show = late - late_at; late_at = late;
            t_sec += 60;
        }
        /* (docs/18) the status text is made once a second (and for the first picture): on the console its making - 2,560
           pixels into runs whenever a figure changed, the effects' count many times a second - cost pictures */
        static char sb[64], sb2[48]; static uint16_t sbox[2][8 * STRIDE8]; static int sb_at = -1, sb_packed = -1;
        if (status && (sb_at != (int)t_sec || !sb[0])) {
            char *const b = sb, *const b2 = sb2;
            sb_at = (int)t_sec; sb_packed = -1;
            p = strs(b, "P"); p = decs(p, shown_s); p = strs(p, " S"); p = decs(p, fps_core);
            /* (docs/18) C a+b+c: the last second's pictures, the mean milliseconds from the swap to the lock, of the
               copy, and from the copy to asking for the swap */
            p = strs(p, " C"); p = decs(p, pre_show * 356 / 1000); p = strs(p, "+"); p = decs(p, copy_avg * 356 / 1000); p = strs(p, "+"); p = decs(p, post_show * 356 / 1000);
            p = strs(p, packed ? " B" : " W"); p = decs(p, words / 1000);
            if (zlate) { p = strs(p, " Z"); p = decs(p, zlate); }
            if (cut && !psm) { p = strs(p, " X"); p = decs(p, cut); }       /* (40 letters a line: the zeros left out) */
            if (fixed && !psm) { p = strs(p, " F"); p = decs(p, fixed); }   /* (docs/36: X and F off the line for Q and R) */
            { const uint32_t d = M_R(R_LOST) & 0xFF; if (d) { p = strs(p, " D"); p = decs(p, d); } }
            p = strs(p, primed ? " P" : " K");
            if (mdp_on) p = strs(p, " M+");
            if (sfx_count) { p = strs(p, " E"); p = decs(p, sfx_started); }
            if (sav_n || hs_put) { p = strs(p, " V"); p = decs(p, sav_n); if (hs_put) p = strs(p, "H"); }
            /* (docs/36) T was 0 on the console from start to end (V16): the line now shows the post's parts instead - Q the
               registers' reads, the status runs (ms a picture), R the times a second the runs were made again; G the steals */
            if (psm) { p = strs(p, " Q"); p = decs(p, dg_show_ms); p = strs(p, "+"); p = decs(p, rle_show_ms); p = strs(p, " R"); p = decs(p, rt_made_s); if (dg_show[2]) { p = strs(p, " G"); p = decs(p, dg_show[2]); } }
            if (status == 2) {                                      /* (docs/12) the second line */
                char *q = b2;
                if (srec) {                                     /* (docs/39) A steals chip 0/1, Y of them short, L the last longer one's
                                                                   cart address, K its chip, N its clocks (a second's counts) */
                    q = strs(q, "A"); q = decs(q, dg_show[0]); q = strs(q, "/"); q = decs(q, dg_show[1]);
                    q = strs(q, " Y"); q = decs(q, sr_show);
                    q = strs(q, " L"); q = hexs(q, sr_hi << 8 | (sr_lo >> 8 & 0xFE), 6);
                    q = strs(q, " K"); q = decs(q, sr_lo >> 8 & 1); q = strs(q, " N"); q = decs(q, sr_lo & 0xFF);
                    q = strs(q, " G"); q = decs(q, dg_show[2]);
                } else q = strs(q, "FIT"), q = decs(q, (uint32_t)fitn);
                if (srec) {} else if (psm) {
                    q = strs(q, " N"); q = decs(q, dg_show[0]);
                    q = strs(q, " T"); q = decs(q, dg_show[1]);
                    q = strs(q, " G"); q = decs(q, dg_show[2]);
                } else if (fitn >= 10) {
                    q = strs(q, " G"); q = decs(q, dg_show[0] / 1000);
                    q = strs(q, " H"); q = decs(q, dg_show[0] ? dg_show[1] * 100 / dg_show[0] : 0);
                    q = strs(q, " Q"); q = decs(q, dg_show[2]);
                }
                q = strs(q, " U"); q = decs(q, ns_word);
                q = strs(q, " Y"); q = decs(q, copy_sum_s * 356 / 10000);
                q = strs(q, " J"); q = decs(q, held_s[0]); q = strs(q, "/"); q = decs(q, held_s[1]); q = strs(q, "/"); q = decs(q, held_s[2]);
                if (smooth == 2) q = strs(q, smooth_auto ? " A2" : " A1");
                if (sfx_cart) { q = strs(q, " R"); q = decs(q, sfx_cart); }
            }
        }
        if (status) {
            char *const b = sb, *const b2 = sb2;
            if (packed) {                                           /* (8 bits: the two lines drawn once, then copied) */
                if (sb_packed != status) {
                    for (int k = 0; k < 2; k++) for (int i = 0; i < 8 * STRIDE8; i++) sbox[k][i] = 0;
                    for (int k = 0; k < (status == 2 ? 2 : 1); k++) {
                        const char *t = k ? b2 : b; int x = 4;
                        for (; *t && x < 320; t++, x += 8) {
                            int ch = (uint8_t)*t; if (ch < 32 || ch > 127) ch = '?';
                            const unsigned char *g = font8x8[ch - 32];
                            for (int r = 0; r < 8; r++) for (int q = 0; q < 8; q += 2)
                                sbox[k][r * STRIDE8 + (x >> 1) + (q >> 1)] = (uint16_t)(((g[r] & (0x80 >> q)) ? 255 : 0) << 8 | ((g[r] & (0x40 >> q)) ? 255 : 0));
                        }
                    }
                    sb_packed = status;
                }
                volatile uint16_t *d = FB + LINE0 + 216 * STRIDE8;
                for (int i = 0; i < 8 * STRIDE8; i++) d[i] = sbox[0][i];
                if (status == 2) { d = FB + LINE0 + 207 * STRIDE8; for (int i = 0; i < 8 * STRIDE8; i++) d[i] = sbox[1][i]; for (int i = 0; i < STRIDE8; i++) d[8 * STRIDE8 + i] = 0; }
            }
            else { const uint32_t w0 = WDT_N; const int w1 = rle_text(0, 216, b, n16 << 3, 255); if (status == 2) (void)rle_text(1, 207, b2, (n16 << 3) + w1, 255); t_rle = WDT_N - w0; rle_sum += t_rle; }
        }
        t_post = WDT_N - w_copy; t_pre = w_lock;
        crumb(0x3020); flip(); crumb(0x3021);
        WDT_W = 0x5A00; WDT_W = 0xA53F;                             /* (count from 0, clock / 8192: 0.356 ms) */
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
