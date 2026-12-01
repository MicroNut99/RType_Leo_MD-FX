// R-Type Leo MD-FX bench (M1): MiSTer's M92 core (rtl/m92.sv, fetched) under Verilator, the SDRAM channels answered
// from the .mra's image (mra2sdr.py). clk_sys 40 MHz, clk_ram 120 MHz (MiSTer's PLL), 3 ram clocks a sys clock.
// Out: a frame hash a frame, PPMs of chosen frames, the sound commands with their frame (as MAME's play.lua log).
// Usage: tb <image.sdr> <frames> [ppm_every] [outdir]   env: TB_LAT=<ram clocks an access> (10)
#include "Vm92.h"
#include "Vm92___024root.h"
#include "Vm92__Syms.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include <string>
#include <deque>

static std::vector<uint8_t> sdr;
#ifdef CART
static std::vector<uint16_t> sram(1 << 18);     // the cart's SRAM: 256 K words
#endif
static inline uint16_t w16(uint32_t wa) { uint32_t a = (wa << 1) & 0xffffff; return sdr[a] | (sdr[a + 1] << 8); }
static uint64_t burst(uint32_t byteaddr, int nw) {      // nw words of a 4-word burst, wrapping in its aligned group
    uint32_t w = (byteaddr >> 1); uint64_t v = 0;
    for (int i = 0; i < nw; i++) v |= (uint64_t)w16((w & ~3u) | ((w + i) & 3)) << (16 * i);
    return v;
}
struct Chan { bool prev = false; std::deque<uint32_t> q; };
// RAMSTAT builds: the accesses of the RAMs the cart moves out (CPU0/1 = the CPU's work RAM, BUFRAM = GA21's sprite
// buffer, VRAM = GA23's video RAM, PALRAM), per sys clock: counts, and how many different RAMs want the same clock.
static long g_sysclk = 0;
static long st_n[6], st_w[6], st_same[8], st_phase[6][6];
static long st_lastclk = -1; static int st_mask = 0;
extern int g_phase;
int g_phase = 0;
static void st_flush() { if (st_lastclk >= 0) { int k = __builtin_popcount(st_mask & ~2); st_same[k]++; } }
extern "C" void ramstat(int id, int we, int addr) {
    if (id > 5) return;
    st_n[id]++; st_w[id] += we != 0; st_phase[id][g_phase]++;
    if (g_sysclk != st_lastclk) { st_flush(); st_lastclk = g_sysclk; st_mask = 0; }
    st_mask |= 1 << id;
}

int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "tb <image.sdr> <frames> [ppm_every] [outdir]\n"); return 1; }
    FILE* f = fopen(argv[1], "rb"); if (!f) return 1;
    sdr.resize(0x1000000); fread(sdr.data(), 1, sdr.size(), f); fclose(f);
    int board = 0; { std::string c = std::string(argv[1]) + ".cfg"; FILE* g = fopen(c.c_str(), "r"); if (g) { fscanf(g, "%d", &board); fclose(g); } }
    int frames = atoi(argv[2]); int ppm_every = argc > 3 ? atoi(argv[3]) : 0; std::string od = argc > 4 ? argv[4] : ".";
    int LAT = getenv("TB_LAT") ? atoi(getenv("TB_LAT")) : 10;
    const char* inp = getenv("TB_INPUT");     // "frame:p1:coinstart,..." not yet
    Verilated::commandArgs(argc, argv);
    Vm92* t = new Vm92;
    t->board_cfg = board; t->z80_reset_n = 1; t->dip_sw = getenv("TB_DIP") ? (uint32_t)strtoul(getenv("TB_DIP"), 0, 16) : 0; t->pause_rq = 0; t->cpu_turbo = 0; t->sample_attn = 0;
    t->coin = 0; t->start_buttons = 0; t->p1_input = 0; t->p2_input = 0; t->p3_input = 0; t->p4_input = 0;
    t->dbg_en_layers = 7; int lay_from = getenv("TB_LAYERS_FROM") ? atoi(getenv("TB_LAYERS_FROM")) : 1 << 30, lay_v = getenv("TB_LAYERS") ? atoi(getenv("TB_LAYERS")) : 7; t->dbg_solid_sprites = 0; t->en_sprites = 1; t->en_audio_filters = 0; t->sprite_freeze = 0;
    t->ioctl_download = 0; t->ioctl_upload = 0; t->ioctl_wr = 0; t->hs_write = 0; t->hs_read = 0; t->bram_wr = 0;
    t->reset_n = 0;
    Chan bg, spr, cpu;
    // one access at a time, as the MiSTer controller: (channel, done time)
    int busy_ch = -1; long busy_until = 0; uint32_t busy_addr = 0;
    std::deque<std::pair<int, uint32_t>> pend;
    int PST = getenv("TB_PSRAM") ? atoi(getenv("TB_PSRAM")) : 0;
    struct PReq { int ch = 0; uint32_t addr = 0; long t0 = 0; int need[2] = {0, 0}, taken[2] = {0, 0}, done[2] = {0, 0}; };
    std::vector<PReq> preq; int chip_busy[2] = {-1, -1}; long chip_until[2] = {0, 0};
    long wsum[3] = {0, 0, 0}, wmax[3] = {0, 0, 0};
    int CPU_FIX = getenv("TB_CPU_FIX") ? atoi(getenv("TB_CPU_FIX")) : 0;
    int VID_IDEAL = getenv("TB_VID_IDEAL") ? atoi(getenv("TB_VID_IDEAL")) : 0;
    // TB_ORDER: the chips' order, three digits of 0 bg, 1 sprite, 2 cpu (default 012: the tiles first, their deadline
    // is the pixel; the sprites draw a line ahead; the CPU makes up its waits)
    int ORD[3] = {0, 1, 2};
    if (getenv("TB_ORDER")) for (int i = 0; i < 3; i++) ORD[i] = getenv("TB_ORDER")[i] - '0';
    int CHIPS = getenv("TB_CHIPS") ? atoi(getenv("TB_CHIPS")) : 2;      // 1: every word in one chip
    struct Fix { int ch; uint32_t a; long t; };
    std::vector<Fix> fixq;
    long dce_max = 0;
    long spr_line = 0, spr_lmax = 0, spr_hist[21] = {0};
    // TB_PPM_FROM / TB_PPM_TO: every picture in that range too; dma.txt: the frames whose visible lines saw GA21 copying
    // or the object RAM written (frame, first such line, lines)
    int ppm_from = getenv("TB_PPM_FROM") ? atoi(getenv("TB_PPM_FROM")) : 1 << 30, ppm_to = getenv("TB_PPM_TO") ? atoi(getenv("TB_PPM_TO")) : 1 << 30;
    int lb_frame = getenv("TB_LBLOG") ? atoi(getenv("TB_LBLOG")) : -1;
    FILE* lbf = lb_frame >= 0 ? fopen((od + "/lb.txt").c_str(), "w") : nullptr;
    int pl_from = getenv("TB_PALLOG") ? atoi(getenv("TB_PALLOG")) : -1;
    FILE* plf = pl_from >= 0 ? fopen((od + "/pal.txt").c_str(), "w") : nullptr;
    bool dma_in_line = false; int dma_lines = 0, dma_first = 0;
    FILE* dlog = fopen((od + "/dma.txt").c_str(), "w");
    long rc = 0;                // ram clocks
    int frame = 0; bool pvb = false;
    std::vector<uint32_t> img(320 * 256); int x = 0, y = 0; bool phb = false;
    FILE* slog = fopen((od + "/snd.txt").c_str(), "w");
    FILE* hlog = fopen((od + "/hash.txt").c_str(), "w");
    uint64_t accesses[3] = {0, 0, 0};
    struct Bus { int f; uint32_t a; uint8_t k; } ring[64]; unsigned rn = 0; bool pbc = true;
    FILE* trf = getenv("TB_TRACE") ? fopen(getenv("TB_TRACE"), "w") : nullptr;
    int tr_from = getenv("TB_TRACE_FROM") ? atoi(getenv("TB_TRACE_FROM")) : 0;
    bool t_pbc_low = false, t_wait = false;
    int play = getenv("TB_PLAY") ? atoi(getenv("TB_PLAY")) : 0;
    int sram_watch = getenv("TB_WATCH") ? (int)strtol(getenv("TB_WATCH"), 0, 16) : -1;
    while (frame < frames) {
        // clk_ram edge; clk_sys every third
        bool sys = (rc % 3) == 0;
        t->clk_ram = 1; if (sys) { t->clk_sys = 1; t->clk_bram = 1; }
        t->eval();
        if (rc == 3000) t->reset_n = 1;
#ifdef CART
        if (sys) {   // async SRAM behind flip-flops: a write lands at this edge, a read's data is on the pins by the next
            uint32_t a = t->sram_a & 0x3ffff;
            if (sram_watch >= 0 && (int)a == sram_watch) fprintf(stderr, "sram f%d sys%ld %s %04x (be_n %d) mem %04x\n", frame, g_sysclk, t->sram_we_n ? "rd" : "WR", t->sram_we_n ? sram[a] : t->sram_dq_o, t->sram_be_n, sram[a]);
            if (!t->sram_we_n) { uint16_t m = (t->sram_be_n & 1 ? 0 : 0x00ff) | (t->sram_be_n & 2 ? 0 : 0xff00); sram[a] = (sram[a] & ~m) | (t->sram_dq_o & m); }
            t->sram_dq_i = sram[a];
        }
#endif
        // the channels (sampled after the rising edge, as the controller's registers)
        t->sdr_bg_rdy = 0; t->sdr_sprite_rdy = 0; t->sdr_cpu_rdy = 0;
        bool r;
        r = t->sdr_sprite_req; if (r && !spr.prev) { pend.push_back({1, t->sdr_sprite_addr}); spr_line++; } spr.prev = r;
        r = t->sdr_bg_req;     if (r && !bg.prev)  pend.push_back({0, t->sdr_bg_addr});     bg.prev = r;
        r = t->sdr_cpu_req;    if (r && !cpu.prev) pend.push_back({2, t->sdr_cpu_addr});    cpu.prev = r;
        if (PST) {
            // TB_PSRAM=T: the cart's two PSRAM chips, words interleaved (an even word in chip 0, an odd in chip 1),
            // each chip a word every T ram clocks, the requests' words taken in TB_ORDER
            for (auto& p : pend) {
                if ((p.first == 2 && CPU_FIX) || (p.first != 2 && VID_IDEAL)) { fixq.push_back({p.first, p.second, rc + (p.first == 2 ? CPU_FIX : LAT)}); continue; }
                PReq q; q.ch = p.first; q.addr = p.second; q.t0 = rc;
                int nw = q.ch == 0 ? 2 : 4; uint32_t w = q.addr >> 1;
                for (int i = 0; i < nw; i++) q.need[CHIPS == 1 ? 0 : (((w & ~3u) | ((w + i) & 3)) & 1)]++;
                preq.push_back(q);
            }
            pend.clear();
            for (int c = 0; c < 2; c++) {
                if (chip_busy[c] >= 0 && rc >= chip_until[c]) { preq[chip_busy[c]].done[c]++; chip_busy[c] = -1; }
                if (chip_busy[c] < 0) {
                    int best = -1;
                    for (int pri : {ORD[0], ORD[1], ORD[2]}) { for (size_t i = 0; i < preq.size(); i++) if (preq[i].ch == pri && preq[i].taken[c] < preq[i].need[c]) { best = i; break; } if (best >= 0) break; }
                    if (best >= 0) { chip_busy[c] = best; preq[best].taken[c]++; chip_until[c] = rc + PST; }
                }
            }
            std::vector<PReq> keep; int map[2] = {-1, -1};
            for (size_t i = 0; i < preq.size(); i++) {
                auto& q = preq[i];
                if (q.done[0] == q.need[0] && q.done[1] == q.need[1]) {
                    if (q.ch == 0) { t->sdr_bg_dout = (uint32_t)burst(q.addr, 2); t->sdr_bg_rdy = 1; }
                    if (q.ch == 1) { t->sdr_sprite_dout = burst(q.addr, 4); t->sdr_sprite_rdy = 1; }
                    if (q.ch == 2) { t->sdr_cpu_dout = burst(q.addr, 4); t->sdr_cpu_rdy = 1; }
                    long wt = rc - q.t0; wsum[q.ch] += wt; if (wt > wmax[q.ch]) wmax[q.ch] = wt;
                    accesses[q.ch]++;
                } else {
                    for (int c = 0; c < 2; c++) if (chip_busy[c] == (int)i) map[c] = keep.size();
                    keep.push_back(q);
                }
            }
            chip_busy[0] = map[0]; chip_busy[1] = map[1]; preq.swap(keep);
            // TB_CPU_FIX=n: the CPU's ROM reads answered n ram clocks later, past the chips; TB_VID_IDEAL=1: the
            // video's after TB_LAT - so two runs can differ in one thing only
            for (size_t i = 0; i < fixq.size();) {
                if (rc >= fixq[i].t) {
                    if (fixq[i].ch == 0) { t->sdr_bg_dout = (uint32_t)burst(fixq[i].a, 2); t->sdr_bg_rdy = 1; }
                    if (fixq[i].ch == 1) { t->sdr_sprite_dout = burst(fixq[i].a, 4); t->sdr_sprite_rdy = 1; }
                    if (fixq[i].ch == 2) { t->sdr_cpu_dout = burst(fixq[i].a, 4); t->sdr_cpu_rdy = 1; }
                    accesses[fixq[i].ch]++; fixq.erase(fixq.begin() + i);
                } else i++;
            }
        }
        else if (busy_ch >= 0 && rc >= busy_until) {
            if (busy_ch == 0) { t->sdr_bg_dout = (uint32_t)burst(busy_addr, 2); t->sdr_bg_rdy = 1; }
            if (busy_ch == 1) { t->sdr_sprite_dout = burst(busy_addr, 4); t->sdr_sprite_rdy = 1; }
            if (busy_ch == 2) { t->sdr_cpu_dout = burst(busy_addr, 4); t->sdr_cpu_rdy = 1; }
            accesses[busy_ch]++; busy_ch = -1;
        }
        if (!PST && busy_ch < 0 && !pend.empty()) {
            // the controller's order: sprite, bg, cpu
            int best = -1;
            for (int pri : {1, 0, 2}) { for (size_t i = 0; i < pend.size(); i++) if (pend[i].first == pri) { best = i; break; } if (best >= 0) break; }
            busy_ch = pend[best].first; busy_addr = pend[best].second; pend.erase(pend.begin() + best); busy_until = rc + LAT;
        }
        if (sys && (t->rootp->vlSymsp->TOP__m92.dma_busy || t->rootp->vlSymsp->TOP__m92.objram_we)) dma_in_line = true;
        { static bool dl = getenv("TB_DMALOG") != nullptr; static bool pb = false; static long b0 = 0; static int y0 = 0;
          if (dl && sys) { bool b = t->rootp->vlSymsp->TOP__m92.dma_busy;
            if (b && !pb) { b0 = g_sysclk; y0 = y; }
            if (!b && pb) fprintf(stderr, "DMA frame %d line %d -> %d: %ld clocks\n", frame, y0, y, (long)(g_sysclk - b0));
            pb = b; } }
        if (sys) { long d = t->rootp->vlSymsp->TOP__m92.deferred_ce; if (d > dce_max) dce_max = d; }
        if (sys) { g_sysclk++; if (t->ce_pix) g_phase = 0; else g_phase = (g_phase + 1) % 6; }
        // video, on the pixel enable
        if (sys && t->ce_pix) {
            bool hb = t->HBlank, vb = t->VBlank;
            if (!hb && !vb && x < 320 && y < 256) img[y * 320 + x] = (t->R << 16) | (t->G << 8) | t->B;
            if (!hb) x++;
            if (hb && !phb) {
                if (dma_in_line && !vb) { if (!dma_lines) dma_first = y; dma_lines++; }
                dma_in_line = false;
                x = 0; if (!vb) y++;
                // the sprite chip's reads a line (GA22 draws the next line's sprites during this one)
                if (spr_line > spr_lmax) spr_lmax = spr_line;
                spr_hist[spr_line >= 200 ? 20 : spr_line / 10]++; spr_line = 0;
            }
            phb = hb;
            if (vb && !pvb && play) {
                // TB_PLAY=1: tools/m0/play.lua's inputs, frame for frame (no cheats): a coin, start, fire on and
                // off, the second button held now and then, the stick swept (RUN_RIGHT as play.lua's with TB_PLAY=2)
                int f = frame + 1;
                t->coin = (f % 3000 >= 600 && f % 3000 < 606) ? 1 : 0;
                t->start_buttons = (f % 3000 >= 700 && f % 3000 < 706) ? 1 : 0;
                int ph = (f / 180) % 4, rr = (f / 90) % 3;
                bool right = play == 2 ? (f / 60) % 8 != 7 : rr == 0, left = play == 2 ? (f / 60) % 8 == 7 : rr == 1;
                t->p1_input = (right ? 1 : 0) | (left ? 2 : 0) | (ph == 2 ? 4 : 0) | (ph == 0 ? 8 : 0) |
                              ((f % 8 < 4) ? 16 : 0) | ((f % 600 < 120) ? 32 : 0);
            }
            if (vb && !pvb) {
                uint64_t h = 14695981039346656037ULL;
                for (int i = 0; i < 320 * y; i++) { h ^= img[i]; h *= 1099511628211ULL; }
                fprintf(hlog, "%d %016llx %d\n", frame, (unsigned long long)h, y); fflush(hlog);
                if (dma_lines) { fprintf(dlog, "%d %d %d\n", frame, dma_first, dma_lines); dma_lines = 0; }
                if ((ppm_every && frame % ppm_every == 0) || (frame >= ppm_from && frame < ppm_to)) {
                    char fn[512]; snprintf(fn, sizeof fn, "%s/f%05d.ppm", od.c_str(), frame);
                    FILE* p = fopen(fn, "wb"); fprintf(p, "P6 320 %d 255\n", y);
                    for (int i = 0; i < 320 * y; i++) { uint8_t c[3] = {(uint8_t)(img[i] >> 16), (uint8_t)(img[i] >> 8), (uint8_t)img[i]}; fwrite(c, 1, 3, p); }
                    fclose(p);
                }
                frame++; y = 0;
                if (frame >= lay_from) t->dbg_en_layers = lay_v;   // (docs/36) a layer off from that frame: what is behind it
            }
            pvb = vb;
        }
        // the CPU's bus cycles (TB_BUSLOG=1: the last 64 printed at the end)
        if (sys) {
            auto& r = t->rootp->vlSymsp->TOP__m92;
            bool bc = r.cpu_n_bcyst;
            if (!bc && pbc) { Bus& b = ring[rn++ & 63]; b.f = frame; b.a = r.cpu_mem_addr; b.k = (uint8_t)(r.cpu_m_io * 2 + r.cpu_r_w); }
            pbc = bc;
        }
        // TB_TRACE=<file>: every value the CPU takes from its bus (the ce_1 of T2: the first ce_1 after n_bcyst
        // rises), with the clock - the bench's builds can be compared read for read
        if (sys && trf && frame >= tr_from) {
            auto& r = t->rootp->vlSymsp->TOP__m92;
            if (!r.cpu_n_bcyst && !t_pbc_low) t_pbc_low = true;
            if (t_pbc_low && r.cpu_n_bcyst) { t_wait = true; t_pbc_low = false; }
            if (t_wait && r.ce_1_cpu) {
                { static bool offrom = getenv("TB_TRACE_OFFROM") != nullptr;   // (docs/34) as tb_cart's: off the ROM only, no clock
                  if (!offrom) fprintf(trf, "%d %ld %05x %d %04x\n", frame, g_sysclk, r.cpu_mem_addr, r.cpu_m_io * 2 + r.cpu_r_w, r.cpu_r_w ? r.cpu_mem_in : r.cpu_mem_out);
                  else if (r.cpu_mem_addr >= 0xc0000 || !r.cpu_m_io) fprintf(trf, "%d %05x %d %04x\n", frame, (unsigned)r.cpu_mem_addr, r.cpu_m_io * 2 + r.cpu_r_w, (unsigned)(r.cpu_r_w ? r.cpu_mem_in : r.cpu_mem_out)); }
                t_wait = false;
            }
        }
        // TB_LBLOG=<frame>: GA22's line buffer writes in that frame (V, x, colour, flip, priority, the 64 bits)
        if (sys && lbf && frame == lb_frame) {
#if defined(PLAIN) || defined(CORE_GA22)
            auto& g = t->rootp->vlSymsp->TOP__m92;
            if (g.ga22__DOT__linebuf_write) {
                fprintf(lbf, "%d %d %d %d %d %016llx\n", g.ga22__DOT__V, g.ga22__DOT__linebuf_x, g.ga22__DOT__linebuf_color, g.ga22__DOT__linebuf_flip, g.ga22__DOT__linebuf_prio, (unsigned long long)g.ga22__DOT__sdr_data);
#else
            auto& g = t->rootp->vlSymsp->TOP__m92__ga22;
            if (g.linebuf_write) {
                fprintf(lbf, "%d %d %d %d %d %016llx\n", g.V, g.linebuf_x, g.linebuf_color, g.linebuf_flip, g.linebuf_prio, (unsigned long long)g.lb_bits);
#endif
            }
        }
        // TB_PALLOG=<from>: every palette write (frame, address, data) from that frame on
        if (sys && plf && frame >= pl_from) {
            auto& m = t->rootp->vlSymsp->TOP__m92;
            if (m.palram__DOT__ga21_we) fprintf(plf, "%d %04x %04x\n", frame, m.palram__DOT__ga21_addr, m.palram__DOT__din);
        }
#if defined(CART) && defined(BUFDBG)
        if (sys && frame == 602) {
            auto& m = t->rootp->vlSymsp->TOP__m92;
            auto& s = t->rootp->vlSymsp->TOP__m92__cart_sram;
            unsigned pa = m.ga21__DOT__copy_pal_addr;
            if (pa >= 0x2ca && pa <= 0x2cf)
                fprintf(stderr, "c%ld ce%d st%d src %03x pal %03x din %04x | buf_addr %04x live %d n_buf %d pend %d pa %05x age %d pick %d ok %d f %d/%d q %04x a %05x we %d\n", g_sysclk,
                    m.ga21__DOT__ce, m.ga21__DOT__copy_state, m.ga21__DOT__buffer_src_addr, pa, m.ga21__DOT__buffer_din,
                    s.buf_addr, s.buf_live, s.n_buf, s.p_pend[2], s.p_a[2], s.p_age[2], s.pick, s.pick_ok, s.f_port, s.f_read, s.buf_q, t->sram_a, t->sram_we_n);
        }
#endif
        static bool pcw = false;
        bool cw = t->rootp->vlSymsp->TOP__m92__sound.cmd_wr;
        if (sys && cw && !pcw) { fprintf(slog, "%d C %02x\n", frame, t->rootp->vlSymsp->TOP__m92__sound.cmd); fflush(slog); }
        if (sys) pcw = cw;
        t->clk_ram = 0; if (sys) { t->clk_sys = 0; t->clk_bram = 0; }
        t->eval();
        rc++;
    }
    fprintf(stderr, "sprite reads a line: %ld at most; lines with 0-9, 10-19, ... 190-199, 200+:", spr_lmax);
    for (int i = 0; i < 21; i++) fprintf(stderr, " %ld", spr_hist[i]);
    fprintf(stderr, "\n");
    fprintf(stderr, "the CPU's deferred clocks (ROM waits not yet made up): %ld at most\n", dce_max);
    if (PST) fprintf(stderr, "psram (a word every %d ram clocks a chip): waits bg %.1f / %ld, sprite %.1f / %ld, cpu %.1f / %ld ram clocks (mean / max)\n", PST,
        accesses[0] ? wsum[0] / (double)accesses[0] : 0, wmax[0], accesses[1] ? wsum[1] / (double)accesses[1] : 0, wmax[1], accesses[2] ? wsum[2] / (double)accesses[2] : 0, wmax[2]);
    st_flush();
    if (st_n[0] + st_n[3]) {
        const char* nm[6] = {"CPU0", "CPU1", "BUFRAM", "VRAM", "PALRAM", "?"};
        double fr = frame ? frame : 1;
        for (int i = 0; i < 5; i++) {
            fprintf(stderr, "ram %-6s %9.0f accesses a frame (%7.0f writes); by phase after ce_pix:", nm[i], st_n[i] / fr, st_w[i] / fr);
            for (int p = 0; p < 6; p++) fprintf(stderr, " %ld", st_phase[i][p]);
            fprintf(stderr, "\n");
        }
        fprintf(stderr, "sys clocks with 1/2/3/4 of CPU,BUFRAM,VRAM,PALRAM at once: %ld %ld %ld %ld (of %ld clocks)\n", st_same[1], st_same[2], st_same[3], st_same[4], g_sysclk);
    }
#ifdef CART
    {
        auto& s = t->rootp->vlSymsp->TOP__m92__cart_sram;
        const char* pn[3] = {"CPU", "VRAM", "BUF"};
        for (int i = 0; i < 3; i++)
            fprintf(stderr, "sram %-4s %10u requests (%7.0f a frame), waited %.3f clocks on average, %u at most\n", pn[i], s.st_req[i],
                    s.st_req[i] / (double)(frame ? frame : 1), s.st_req[i] ? s.st_wait[i] / (double)s.st_req[i] : 0.0, s.st_wmax[i]);
        fprintf(stderr, "sram writes lost: %u\n", s.st_lost);
#ifndef CORE_GA22
        auto& g = t->rootp->vlSymsp->TOP__m92__ga22;
        fprintf(stderr, "sprites (cart GA22): %u columns drawn, %u dropped at a line's end, the longest fetch %u clocks\n", g.st_cols, g.st_drop, g.st_wmax);
#endif
    }
#endif
    if (getenv("TB_BUSLOG")) for (unsigned i = rn > 64 ? rn - 64 : 0; i < rn; i++)
        fprintf(stderr, "bus f%d %05x %s\n", ring[i & 63].f, ring[i & 63].a, (const char*[]){"io-w", "io-r", "mem-w", "mem-r"}[ring[i & 63].k]);
    fprintf(stderr, "%d frames, %ld ram clocks; accesses bg %llu sprite %llu cpu %llu\n", frame, rc,
            (unsigned long long)accesses[0], (unsigned long long)accesses[1], (unsigned long long)accesses[2]);
    delete t; return 0;
}
