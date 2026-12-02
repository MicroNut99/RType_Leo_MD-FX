/* sfx.c - R-Type Leo MD-FX (docs/08): the game's sound effects on the 32X's PWM. MIT (Mega Man X CD32X's
 * sfx.c, its engine: Road Rash CD32X's engine.c way).
 *
 * The cart has no sound board: the effects the game asks it for are played by the 32X. Each one was recorded once from
 * MAME alone (tools/sfx/rec.sh: the main CPU suspended, the command written to the sound board) into the effects file
 * (tools/sfx/m92_sfx.py: 'M9FX', 8 bits mono at 11,025 Hz), which tools/m92_cart.sh puts at cart 0x480000 - banks 9-14,
 * which the 68000 puts in windows 1-5 and 7 (the SH2's 0x02080000-0x022FFFFF and 0x02380000-0x023FFFFF; window 6 is the
 * core's). Both PSRAM chips are the core's once it runs: every cart read here takes a chip from it for a moment (the
 * mapper is given it, docs/06). So the effects the game sends most (the file's flag: the play log's counts, ~160 KB)
 * are copied into SDRAM before the core starts; the rest are fed from the cart by the master between two picture
 * copies into a ring a voice (docs/19: the slave never reads the cart).
 * The master reads the core's sound log (main.c) and calls sfx_play(command) for each effect; the slave mixes six voices
 * into the PWM, its DMA channel 1 from two buffers in turn (CHCR 0x18E5, PWM control 0x0185, 22,041 Hz), stepping the
 * 11,025 Hz samples. A command already playing starts again on its voice; else a free voice, else the oldest.
 */
#include <stdint.h>
#include "32x.h"

#define UNC(p)      ((__typeof__(p))((uint32_t)(p) | 0x20000000u))          /* (past the cache: shared by the SH2s) */
#define VOICES      6
#define ENG_N       256
#define ENG_CYCLE   1045                                                    /* 23,011,361 / 1044 = 22,041 Hz (NTSC) */
#define ENG_MID     522
#define ENG_TOP     (ENG_CYCLE - 8)
#define PRE_MAX     (176 * 1024 + 4096)                             /* (docs/11: 192 KB; docs/19: 176, the rings' room) */
#define RING        2048                                            /* (docs/19) a cart effect's samples ahead of the slave */

/* the file's offset o as an SH2 address (through the cache): banks 9-13 in windows 1-5, bank 14 in window 7 */
static uint32_t fx_addr(uint32_t o)
{
    const uint32_t w = o >> 19;
    return 0x02000000u + ((w < 5 ? w + 1 : 7) << 19) + (o & 0x7FFFFu);
}
#define FX_FILE     0x02080000u

#define FP 12
typedef struct { const int8_t *data; uint32_t len, gen, step, loop; } Voice;   /* len, pos, loop: 20.12 (the audit, docs/10:
   16.16 wrapped past 5.9 s); loop past len: once */
static Voice voice[VOICES];                                                 /* (the master writes them past the cache) */
static uint8_t voice_cmd[VOICES]; static uint32_t voice_age[VOICES], age;
static const int8_t *fx_ptr[256]; static uint32_t fx_len[256], fx_loop[256];   /* fx_loop: the loop's start + 1 (0: none) */
static uint32_t v_pos[VOICES], v_gen[VOICES];                               /* (the slave's) */
static uint32_t eng_buf[2][ENG_N]; static int32_t mix_s[ENG_N]; static int eng_cur;
static int8_t pre[PRE_MAX] __attribute__((aligned(16)));
static uint32_t fx_step = 0x800;
/* (docs/19) THE SLAVE NEVER READS THE CART. On the console (V12's videos, every frame) a slave's cart read while the
   master copied a picture from the window left wrong blocks in that picture - short dark dashes on a few lines, moving
   down the screen with the beat of the PWM buffers and the copy, only while a cart effect sounded. An effect that is not
   in SDRAM is now fed by the master (sfx_feed, the main loop: between two copies) into its voice's ring, which the slave
   plays past the cache; s_fed: the samples fed so far (20 bits, as the positions). */
static int8_t ring[VOICES][RING] __attribute__((aligned(16)));
static uint32_t s_fed[VOICES], m_src[VOICES];
#define IN_CART(d)  (((uint32_t)(d) >> 24) == 0x02)
/* (V20, docs/42) core 0x0209 on: the cart's effects through the core's window - never through krikzz's mapper. Core
   0x0208 gives a mapper's read of the PSRAM its pins 75 ns later than before (the console's 180,000 short pulses a second
   ignored, docs/40); an SH2's read of the cart lasts 7 clocks of 40 MHz and took its word before it was there: on the
   console every effect not in SDRAM was noise. The core fetches 512 words of chip 0 into a buffer at bank 26 + 0x48000
   (asked for by reading + 0x44000 + (lo << 1), then + 0x46000 + (hi << 1): the cart's word address {hi, lo}; register 16
   at + 0x40020 bit 0 busy), read here past the cache. */
int sfx_fxbuf;                                                              /* (main.c: the core's version) */
#define FXW         0x22300000u                                             /* (the window past the cache) */
static uint32_t fxb_base = 0xFFFFFFFFu;                                     /* the cart byte address of the buffer's word 0 */
uint32_t sfx_fills, sfx_fill_lost;
static uint32_t cart_of(const int8_t *d)                                   /* the SH2 address in windows 1-5 / 7 -> the cart's */
{
    const uint32_t p = (uint32_t)d, w = (p >> 19) & 7;
    return 0x480000u + (((w == 7 ? 5u : w - 1u)) << 19) + (p & 0x7FFFFu);
}
static int fx_byte(uint32_t a)                                              /* the cart's byte a, or -1 */
{
    if (a - fxb_base >= 1024u) {
        const uint32_t w = a >> 1;
        fxb_base = 0xFFFFFFFFu;
        (void)*(volatile uint16_t *)(FXW + 0x44000u + ((w & 0xFFFu) << 1));
        (void)*(volatile uint16_t *)(FXW + 0x46000u + (((w >> 12) & 0x3FFu) << 1));
        int seen = 0;                                                        /* (busy seen once: the fill was taken) */
        for (uint32_t n = 0; ; n++) {
            const int busy = *(volatile uint16_t *)(FXW + 0x40020u) & 1;
            if (busy) seen = 1; else if (seen) break;
            if ((!seen && n > 200u) || n > 20000u) { sfx_fill_lost++; return -1; }
        }
        fxb_base = w << 1; sfx_fills++;
    }
    const uint32_t o = a - fxb_base;
    const uint16_t v = *(volatile uint16_t *)(FXW + 0x48000u + (o & ~1u));
    return (int)(int8_t)((o & 1) ? (v & 0xFF) : (v >> 8));
}
static void feed_one(int k, const int8_t *d, uint32_t len, uint32_t loop1, uint32_t pos, int most)
{
    uint32_t fed = *UNC(&s_fed[k]);
    uint32_t ahead = (fed - pos) & 0xFFFFFu; if (ahead > 0x80000u) ahead = 0;
    int want = RING - 64 - (int)ahead; if (want > most) want = most;
    volatile int8_t *r = ((volatile int8_t *)((uint32_t)&ring[k][0] | 0x20000000u));
    while (want > 0) {
        if (m_src[k] >= len) { if (!loop1 || loop1 - 1 >= len) break; m_src[k] = loop1 - 1; }
        uint32_t n = len - m_src[k]; if (n > (uint32_t)want) n = (uint32_t)want;
        if (sfx_fxbuf) {
            const uint32_t a0 = cart_of(d) + m_src[k];
            for (uint32_t i = 0; i < n; i++) { const int b = fx_byte(a0 + i); r[(fed + i) & (RING - 1)] = (int8_t)(b < 0 ? 0 : b); }
        } else
        for (uint32_t i = 0; i < n; i++) r[(fed + i) & (RING - 1)] = d[m_src[k] + i];
        fed = (fed + n) & 0xFFFFFu; m_src[k] += n; want -= (int)n;
    }
    *UNC(&s_fed[k]) = fed;
}
static volatile uint32_t sfx_go;
/* the master asks (sfx_hold): the slave stops with its interrupts off and says so (sfx_held) while the 68000 holds RV = 1
   for MD+ (an SH2's cart read is garbage then) - the DMA goes on from the SDRAM buffer meanwhile */
volatile uint32_t sfx_hold, sfx_held;
static void sfx_hold_here(void)
{
    if (!*UNC(&sfx_hold)) return;
    uint32_t sr;
    __asm__ volatile("stc sr,%0" : "=r"(sr));
    __asm__ volatile("ldc %0,sr" : : "r"(0xF0));
    *UNC(&sfx_held) = 1; ((volatile uint32_t *)0x2603D000)[4] = 0x5101;   /* (docs/14: the slave's crumb, main.c CRUMB) */
    while (*UNC(&sfx_hold)) { }
    *UNC(&sfx_held) = 0; ((volatile uint32_t *)0x2603D000)[4] = 0x5100;
    __asm__ volatile("ldc %0,sr" : : "r"(sr));
}
int sfx_count, sfx_pre_n; uint32_t sfx_started, sfx_cart;

/* (the master, BEFORE the core starts: the cart is still the mapper's alone) the table, the preloaded effects copied */
int sfx_init(void)
{
    const volatile uint8_t *f = (const volatile uint8_t *)(FX_FILE | 0x20000000u);
    if (f[0] != 'M' || f[1] != '9' || f[2] != 'F' || f[3] != 'X') return 0;
    const int n = f[4] << 8 | f[5], rate = f[6] << 8 | f[7];
    fx_step = (uint32_t)(((uint32_t)rate << FP) / 22041u);
    uint32_t used = 0;
    for (int i = 0; i < n && i < 256; i++) {
        const volatile uint8_t *e = f + 8 + 12 * i;
        const uint32_t off = (uint32_t)e[4] << 24 | (uint32_t)e[5] << 16 | (uint32_t)e[6] << 8 | e[7];
        const uint32_t len = (uint32_t)e[8] << 24 | (uint32_t)e[9] << 16 | (uint32_t)e[10] << 8 | e[11];
        const int c = e[0];
        fx_len[c] = len;
        fx_loop[c] = (e[1] & 2) ? (uint32_t)(e[2] << 8 | e[3]) + 1 : 0;   /* (docs/09: an effect that loops until 0x20) */
        if ((e[1] & 1) && used + len <= PRE_MAX) {
            const volatile int8_t *s = (const volatile int8_t *)(fx_addr(off) | 0x20000000u);
            for (uint32_t k = 0; k < len; k++) pre[used + k] = s[k];
            fx_ptr[c] = pre + used; used = (used + len + 3) & ~3u; sfx_pre_n++;
        } else fx_ptr[c] = (const int8_t *)fx_addr(off);
    }
    sfx_count = n;
    *UNC(&sfx_go) = 1;
    return n;
}

int sfx_has(int cmd) { return fx_ptr[cmd & 0xFF] != 0; }

void sfx_play(int cmd)                                                      /* (the master) */
{
    cmd &= 0xFF;
    if (!fx_ptr[cmd]) return;
    int v = -1;
    for (int k = 0; k < VOICES; k++)
        if (voice_cmd[k] == cmd) { UNC(&voice[k])->data = 0; voice_cmd[k] = 0; v = k; break; }
    if (v < 0) {
        uint32_t oldest = 0xFFFFFFFFu; v = 0;
        for (int k = 0; k < VOICES; k++) {
            volatile Voice *p = UNC(&voice[k]);
            if (!p->data) { v = k; break; }
            if (voice_age[k] < oldest) { oldest = voice_age[k]; v = k; }
        }
    }
    volatile Voice *p = UNC(&voice[v]);
    p->data = 0;                                                            /* (the slave leaves it while it changes) */
    p->len = fx_len[cmd] << FP; p->step = fx_step; p->loop = fx_loop[cmd] ? (fx_loop[cmd] - 1) << FP : 0xFFFFFFFFu;
    p->gen = p->gen + 1;
    if (IN_CART(fx_ptr[cmd])) { *UNC(&s_fed[v]) = 0; m_src[v] = 0; feed_one(v, fx_ptr[cmd], fx_len[cmd], fx_loop[cmd], 0, 1024); }
    p->data = fx_ptr[cmd];
    voice_cmd[v] = (uint8_t)cmd; voice_age[v] = ++age; sfx_started++;
    if ((uint32_t)fx_ptr[cmd] >> 24 == 0x02) sfx_cart++;
}

void sfx_feed(void)                                                         /* (the master, between two copies: docs/19) */
{
    for (int k = 0; k < VOICES; k++) {
        volatile Voice *p = UNC(&voice[k]);
        const int8_t *d = p->data;
        if (!d || !IN_CART(d)) continue;
        const int cmd = voice_cmd[k];
        const uint32_t pos = *UNC(&v_gen[k]) == p->gen ? *UNC(&v_pos[k]) >> FP : 0;
        feed_one(k, d, fx_len[cmd], fx_loop[cmd], pos, RING);
    }
}

void sfx_stop_all(void)                                                     /* (the menu, a reset) */
{
    for (int k = 0; k < VOICES; k++) { UNC(&voice[k])->data = 0; voice_cmd[k] = 0; }
}

/* n samples of the six voices into out (left << 16 | right, the PWM's widths) */
static void mix(uint32_t *out, int n)
{
    for (int i = 0; i < n; i++) mix_s[i] = 0;
    for (int k = 0; k < VOICES; k++) {
        volatile Voice *v = UNC(&voice[k]);
        const int8_t *d = v->data;
        if (!d) continue;
        const uint32_t gen = v->gen;
        if (gen != v_gen[k]) { v_gen[k] = gen; v_pos[k] = 0; }
        uint32_t pos = v_pos[k]; const uint32_t len = v->len, step = v->step, loop = v->loop;
        int i = 0;
        if (IN_CART(d)) {                                                   /* (docs/19: from the ring the master feeds) */
            const volatile int8_t *r = ((const volatile int8_t *)((uint32_t)&ring[k][0] | 0x20000000u));
            const uint32_t fed = *UNC(&s_fed[k]);
            for (; i < n; i++, pos += step) {
                if (pos >= len && loop >= len) break;                       /* (a loop: the master feeds it round) */
                const uint32_t si = pos >> FP, av = (fed - si) & 0xFFFFFu;
                if (!av || av > 0x80000u) break;                            /* (not fed yet: it waits) */
                mix_s[i] += r[si & (RING - 1)];
            }
            v_pos[k] = pos;
            if (pos >= len && loop >= len && v->gen == gen) v->data = 0;
            continue;
        }
        for (; i < n; i++, pos += step) {
            if (pos >= len) { if (loop >= len) break; pos = loop + (pos - len); }   /* (a loop: round again) */
            mix_s[i] += d[pos >> FP];
        }
        v_pos[k] = pos;
        if (pos >= len && loop >= len && v->gen == gen) v->data = 0;        /* (done: free) */
    }
    for (int i = 0; i < n; i++) {
        int32_t s = ENG_MID + (mix_s[i] << 1);                              /* (one voice at full: half the width) */
        if (s < 8) s = 8; else if (s > ENG_TOP) s = ENG_TOP;
        out[i] = (uint32_t)s << 16 | (uint32_t)s;
    }
}

#define DMA_VCR1    (*(volatile uint32_t *)0xFFFFFFA8)
#define DMA_DMAOR   (*(volatile uint32_t *)0xFFFFFFB0)
#define INT_IPRA    (*(volatile uint16_t *)0xFFFFFEE2)

/* the slave's DMA channel 1 interrupt (crt0.s sec_dma_irq): the buffer has been played */
void sec_dma1_handler(void)
{
    (void)SH2_DMA_CHCR1; SH2_DMA_CHCR1 = 0;
    eng_cur ^= 1;
    SH2_DMA_SAR1 = (uint32_t)eng_buf[eng_cur]; SH2_DMA_TCR1 = ENG_N; SH2_DMA_CHCR1 = 0x18E5;
    ((volatile uint32_t *)0x2603D000)[4] = 0x5102;                       /* (docs/14: mixing) */
    mix(eng_buf[eng_cur ^ 1], ENG_N);
    ((volatile uint32_t *)0x2603D000)[4] = 0x5100;
}

/* the slave: waits for the master's go (the table read, the preloaded effects copied), then the PWM */
void secondary(void)
{
    while (!*UNC(&sfx_go)) sfx_hold_here();
    for (int k = 0; k < 2; k++) for (int i = 0; i < ENG_N; i++) eng_buf[k][i] = (uint32_t)ENG_MID << 16 | ENG_MID;
    MARS_PWM_CTRL = 0; MARS_PWM_CYCLE = ENG_CYCLE; MARS_PWM_CTRL = 0x0185;  /* TM = 1, the DMA request, left and right */
    for (int s = 1; s <= ENG_MID; s++)                                      /* (up to the middle slowly: no click) */
        for (int k = 0; k < 6; k++) { for (int w = 0; w < 4000 && (MARS_PWM_MONO & 0x8000); w++) { } MARS_PWM_MONO = (uint16_t)s; }
    DMA_VCR1 = 66;
    INT_IPRA = (uint16_t)((INT_IPRA & 0xF0FF) | 0x0500);
    DMA_DMAOR = 1;
    eng_cur = 0;
    SH2_DMA_DAR1 = 0x20004034; SH2_DMA_SAR1 = (uint32_t)eng_buf[0]; SH2_DMA_TCR1 = ENG_N; SH2_DMA_CHCR1 = 0x18E5;
    __asm__ volatile("ldc %0,sr" : : "r"(0x10));                           /* mask 1, the DMA interrupt is level 5 */
    for (;;) sfx_hold_here();
}
