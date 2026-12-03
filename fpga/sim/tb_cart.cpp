// R-Type Leo MD-FX bench, the cart's whole core (fpga/rtl/m92_cart_top.sv): MiSTer's M92 core with the cart's SRAM,
// PSRAM, GA22, the picture writer and the window in bank 26, one clock (clk_sys, 40 MHz).
// The memories as the cart's chips: the SRAM a word a clock behind flip-flops; each PSRAM chip's data right only once
// its address has stood TB_PS_T clocks (7: 175 ns), otherwise 0xDEAD - so a read taken early shows.
// The console as the 32X program will be: the key, the start, the pad each frame, and (TB_CONSOLE=1) each new picture
// locked and read through the window a word every TB_CON_T clocks, its runs decoded and compared with the core's own
// picture of that frame (224 lines from line 8) - the whole path, writer, SRAM, window.
// Usage: tb_cart <image.sdr> <frames> [ppm_every] [outdir]      env: TB_PS_T, TB_PLAY (1, 2), TB_CONSOLE, TB_CON_T
// TB_DUMP=<file> (docs/07): each picture the writer publishes (its buffer's words, from the SRAM model) and each sound
// command, with the clock since the core's start - the ares model's replay (ares_android branch m92: m92fx/). Records,
// little-endian: 'M92P' u64 clock, u16 front_frame, frames, front, 0, then 0x100 palette words, 4 info words and the
// 0x100 + n words of the frame buffer's image; 'M92S' u64 clock, u16 command. TB_DUMP_FROM=<frame>: from that frame on.
#include "Vm92_cart_top.h"
#include "Vm92_cart_top___024root.h"
#include "Vm92_cart_top__Syms.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <string>
#include <map>

static std::vector<uint8_t> sdr;
static std::vector<uint16_t> sram(1 << 18);
static std::vector<uint16_t> chip[2];

static uint32_t pack(uint32_t a) {          // m92_psram.sv's packing
    uint32_t o = (a >> 1) & ~1u;
    if ((a & 0xc00000) == 0xc00000) return o - 0x380000;
    if (a & 0x400000) return o - 0x180000;
    return o;
}
static const uint32_t CHIP_BASE[2] = {0x100000, 0x000000};
static const uint32_t W = 26u << 19;       // bank 26

// the console: a queue of bus accesses (address, write?, data, clocks), each giving the word read at its end
struct Acc { uint32_t a; bool wr; uint16_t d; int clocks; int tag; };

static int g_fmax = 0; static long g_fbusy = 0, g_ffull = 0;
int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "tb_cart <image.sdr> <frames> [ppm_every] [outdir]\n"); return 1; }
    FILE* f = fopen(argv[1], "rb"); if (!f) return 1;
    sdr.resize(0x1000000); fread(sdr.data(), 1, sdr.size(), f); fclose(f);
    int board = 0; { std::string c = std::string(argv[1]) + ".cfg"; FILE* g = fopen(c.c_str(), "r"); if (g) { fscanf(g, "%d", &board); fclose(g); } }
    int frames = atoi(argv[2]); int ppm_every = argc > 3 ? atoi(argv[3]) : 0; std::string od = argc > 4 ? argv[4] : ".";
    int PS_T = getenv("TB_PS_T") ? atoi(getenv("TB_PS_T")) : 7;
    int play = getenv("TB_PLAY") ? atoi(getenv("TB_PLAY")) : 0;
    bool console = getenv("TB_CONSOLE") != nullptr;
    long pv_hist[64] = {0}; int pv_at = -1;
    int CON_T = getenv("TB_CON_T") ? atoi(getenv("TB_CON_T")) : 24;     // the SH2's cart read: ~600 ns
    for (int c = 0; c < 2; c++) chip[c].assign(1 << 22, 0);
    auto fill = [&](uint32_t from, uint32_t to) {
        for (uint32_t a = from; a < to; a += 2) { int c = (a >> 1) & 1; chip[c][(CHIP_BASE[c] + pack(a & ~3u)) >> 1] = sdr[a] | (sdr[a + 1] << 8); }
    };
    fill(0x000000, 0x100000); fill(0x400000, 0x800000); fill(0xc00000, 0xe00000);

    Verilated::commandArgs(argc, argv);
    Vm92_cart_top* t = new Vm92_cart_top;
    t->reset = 1; t->ps_steal = 0;
    t->bus_addr = 0; t->bus_ce = 0; t->bus_oe = 0; t->bus_we = 0; t->bus_data = 0;
    long clk = 0; int frame = 0; bool pvb = false, phb = false;
    std::vector<uint32_t> img(320 * 256); int x = 0, y = 0;
    FILE* slog = fopen((od + "/snd.txt").c_str(), "w");
    FILE* hlog = fopen((od + "/hash.txt").c_str(), "w");
    uint32_t pa[2] = {0, 0}; long pa_t[2] = {0, 0}; bool pwr = false;
    // the console's accesses
    std::vector<Acc> q; size_t qi = 0; int qt = 0; uint16_t last_rd = 0;
    auto push = [&](uint32_t a, bool wr, uint16_t d, int clocks, int tag) { q.push_back({a, wr, d, clocks, tag}); };
    // (docs/46) TB_POKES="E286A=60,E27FD=80": bytes of the CPU's RAM poked every frame from TB_POKE_FROM (1200) as the 32X's
    // cheats do - at the frame's end, or (TB_POKE_LINE=1) at a line that moves each frame, as the 32X's blank falls
    std::vector<std::pair<uint32_t, int>> pk;
    if (getenv("TB_POKES")) { const char* s = getenv("TB_POKES"); unsigned a, v; int n;
        while (sscanf(s, "%x=%x%n", &a, &v, &n) == 2) { pk.push_back({a, (int)v}); s += n; if (*s == ',') s++; else break; } }
    const int poke_wait = getenv("TB_POKE_WAIT") ? atoi(getenv("TB_POKE_WAIT")) : 0;
    const int poke_from = getenv("TB_POKE_FROM") ? atoi(getenv("TB_POKE_FROM")) : 1200;
    auto poke_all = [&]() {
        if (pk.empty() || !t->on || frame < poke_from) return;
        for (auto& p : pk) { const uint32_t w = (p.first - 0xE0000u) >> 1;
            push(W | 0x50000 | ((w & 0x7FFF) << 1), false, 0, 12, 0);
            push(W | 0x4C000 | ((((p.first & 1) ? 0x200 : 0x100) | p.second) << 1), false, 0, 12, 0);
            // (docs/46) TB_POKE_WAIT=n: V24's n reads of register 9 after each poke, its write done before the next address
            for (int i = 0; i < poke_wait; i++) push(W | 0x40012, false, 0, 12, 0); }
    };
    push(W | 0x41000, true, 0, 12, 0); push(W | 0x000000, false, 0, 6, 0);           // the board byte (word 0)
    push(W | 0x41002, true, (uint16_t)board, 12, 0); push(W | 0x000000, false, 0, 6, 0);
    const int top = getenv("TB_TOP") ? atoi(getenv("TB_TOP")) : 8;   // (fit 9) the picture's first line: word 2
    if (getenv("TB_TOP")) { push(W | 0x41008, true, 0, 12, 0); push(W | 0x000000, false, 0, 6, 0); push(W | 0x4100A, true, (uint16_t)top, 12, 0); push(W | 0x000000, false, 0, 6, 0); }
    push(W | 0x413FC, true, 0x4D39, 12, 0); push(W | 0x000000, false, 0, 6, 0);       // the key's high half, a gap
    push(W | 0x413FE, true, 0x324B, 12, 0); push(W | 0x000000, false, 0, 6, 0);       // its low half
    push(W | 0x40080, false, 0, 12, 0);                                               // the start
    bool cache_on = getenv("TB_CACHE") != nullptr;
    bool fxt = getenv("TB_FX") != nullptr; uint16_t peek_v = 0, peek_b = 0;
    uint16_t dg[3] = {0, 0, 0}; int dg_n = 0, dg_bad = 0;   // (fit 10, docs/11) the window's registers 10-12, read every 300 frames
    FILE* dumpf = getenv("TB_DUMP") ? fopen(getenv("TB_DUMP"), "wb") : nullptr; long clk_on = -1, d_at = -1; int d_ff = -1; int dump_from = getenv("TB_DUMP_FROM") ? atoi(getenv("TB_DUMP_FROM")) : 0, dump_to = getenv("TB_DUMP_TO") ? atoi(getenv("TB_DUMP_TO")) : 1 << 30; long d_n = 0, d_w = 0;
    std::vector<uint32_t> ctag[2][3]; long chit[2][3] = {{0}}, cn_[2] = {0, 0};
    for (int i = 0; i < 2; i++) for (int k = 0; k < 3; k++) ctag[i][k].assign(256u << k, 0xffffffff);
    int pics_core = 0;                              // the core's pictures since its start (the writer's numbering: its
                                                    // picture 0 is the part before the first blank)
    std::map<int, std::vector<uint16_t>> crop;      // the core's picture n, 224 lines from 8, BGR555
    std::vector<uint16_t> cur(320 * 240);
    // the console's state: 0 idle, 1 reading the registers, 2 locked, reading a picture
    int steal_n = getenv("TB_STEAL") ? atoi(getenv("TB_STEAL")) : 0; int stl_left[2] = {0, 0}; long n_steal = 0;
    // (docs/38) TB_MAPSTEAL=1: a console read of bank 26 outside the window's zones (the lock, the pad, the poke port...)
    // is krikzz's mapper's read of PSRAM chip 1 as on the cart (map_m92.sv sys1 = rom1.oe & !ours): the chip is taken
    // for as long as the read lasts
    int glitch_pm = getenv("TB_GLITCH") ? atoi(getenv("TB_GLITCH")) : 0, gl_left = 0, gl_steal = 0, gl_ce = 0; long n_glitch = 0;
    bool mapsteal = getenv("TB_MAPSTEAL") != nullptr; int rnd_steal = 0, map_steal = 0; long n_mapsteal = 0, mst_clk = 0; std::map<int, long> late_y, mst_y;
    uint32_t q_bg = 0, q_sp = 0, q_cpu = 0; long n_chk = 0, n_badrom = 0;
    int c_front_locked = 0; long fixed_pics = 0, packed_pics = 0;
    int cs = 0; int c_front = -1, c_frame = 0, c_n = 0; std::vector<uint16_t> c_buf; long checked = 0, bad_pics = 0, bad_px = 0, cut_pics = 0; int last_checked = -1;
    long b2b = 0; std::map<int, long> b2b_f; long sram_viol = 0; std::map<int, long> sram_viol_f;
    long t_out[3] = {-1, -1, -1}, lat_max[3] = {0, 0, 0}, lat_h[3][64] = {}, n_late[3] = {0, 0, 0}; bool rq_d[3] = {false, false, false};
    std::map<int, long> late_f;
    // the SRAM's writes, judged at every edge (rising and falling: WE comes from a falling-edge flip-flop since core
    // 0x0200's 2-clock write): a write counts only if its address stood at least half a clock when WE fell, did not move
    // while WE was low nor at the edge WE rose, and OE was off; any other is a violation, and writes the word at every
    // address the pins showed, as the chip would.
    bool sram_ideal = getenv("TB_SRAM_IDEAL") != nullptr;
    auto sram_wr = [&](uint32_t a, uint16_t d, int be) { uint16_t m = (be & 1 ? 0x00ff : 0) | (be & 2 ? 0xff00 : 0); sram[a] = (sram[a] & ~m) | (d & m); };
    long hs = 0, h_since = 0; uint32_t h_a = 0xffffffff; bool h_we = false, h_ok = false; uint32_t h_fa = 0, h_a2 = 0; uint16_t h_d = 0; int h_be = 0;
    auto sram_half = [&]() {
        uint32_t a = t->sram_a & 0x3ffff; bool we = !t->sram_we_n;
        if (a != h_a) { h_since = hs; h_a = a; }
        if (we && !h_we) { h_fa = a; h_a2 = a; h_ok = (hs - h_since >= 1) && !t->sram_oe; }
        if (we && h_we && a != h_fa) { h_ok = false; h_a2 = a; }
        if (we && t->sram_oe) h_ok = false;
        if (we) { h_d = t->sram_dq_o; h_be = (~t->sram_be_n) & 3; }
        if (!we && h_we) {
            bool ok = h_ok && a == h_fa;
            if (!ok) { sram_viol++; sram_viol_f[frame]++; sram_wr(a, h_d, h_be); sram_wr(h_a2, h_d, h_be); }
            sram_wr(h_fa, h_d, h_be);
        }
        h_we = we; hs++;
    };
    FILE* dlog = fopen((od + "/dma.txt").c_str(), "w"); bool dma_in_line = false; int dma_first = 0, dma_lines = 0;
    FILE* trf = getenv("TB_TRACE") ? fopen(getenv("TB_TRACE"), "w") : nullptr; bool t_pbc_low = false, t_wait = false;
    int tr_from = getenv("TB_TRACE_FROM") ? atoi(getenv("TB_TRACE_FROM")) : 0;
    while (frame < frames) {
        t->clk_sys = 1; t->eval();
        {   // (docs/46) a poke's write waits for the SRAM writer; a new address read meanwhile moves it (poke_a)
            static bool pr = false; static long p0 = 0, pmax = 0, pn = 0, pmoved = 0; static unsigned pa0 = 0; static int last_f = -1;
            auto& Wq = t->rootp->vlSymsp->TOP__m92_cart_top;
            const bool r = Wq.window__DOT__poke_req;
            if (r && !pr) { p0 = clk; pa0 = Wq.window__DOT__poke_a; pn++; }
            if (r && pr && Wq.window__DOT__poke_a != pa0) { pmoved++; pa0 = Wq.window__DOT__poke_a;
                if (pmoved <= 20) fprintf(stderr, "TB_POKES: frame %d line %d: a poke's address moved before its write (0x%05x)\n", frame, y, 0xE0000 + 2 * pa0); }
            if (!r && pr && clk - p0 > pmax) pmax = clk - p0;
            pr = r;
            if (frame % 200 == 0 && frame != last_f && pn) { last_f = frame; fprintf(stderr, "TB_POKES: frame %d: %ld pokes, the longest write wait %ld clocks, %ld moved\n", frame, pn, pmax, pmoved); }
        }
        // TB_BUFLOG=<frame> (docs/34): the SRAM controller's buffer port, clock by clock, in that frame (first 3,000 lines)
        { static int bl = getenv("TB_BUFLOG") ? atoi(getenv("TB_BUFLOG")) : -1; static int bn = 0;
          if (frame == bl && bn < 3000) {
            auto& Q = t->rootp->vlSymsp->TOP__m92_cart_top__core__cart_sram;
            auto& r = t->rootp->vlSymsp->TOP__m92_cart_top__core;
            if ((Q.buf_live || Q.buf_we || Q.f_wp != Q.f_rp || Q.b_rd_issued) && (!getenv("TB_BUFLOG_A") || (Q.buf_addr & 0x1fff) < (unsigned)atoi(getenv("TB_BUFLOG_A")) || (Q.sram_a & 0x3ffff) == 0x10001)) { bn++;
              fprintf(stderr, "BUF %ld ph%d a=%04x we=%d din=%04x q=%04x rdy=%d | s_base=%04x s_n=%d fifo=%d bw_a=%04x bw_d=%04x b_rd_iss=%d b_drop=%d kind=%d left=%d | cpu %05x mout=%04x ce1=%d\n",
                clk, Q.ph, Q.buf_addr, Q.buf_we, Q.buf_din, Q.buf_q, Q.buf_ready, Q.s_base, Q.s_n, (int)(Q.f_wp - Q.f_rp) & 7, Q.pw_a, Q.pw_d, Q.b_rd_issued, Q.b_drop, Q.kind, Q.left, r.cpu_mem_addr, r.cpu_mem_out, r.ce_1_cpu); } } }
        // TB_TRACE=<file> (docs/34): as tb.cpp's - each value the CPU takes from its bus (the first ce_1 after n_bcyst
        // rises), but only off the ROM (addresses 0xC0000 on, and I/O): RAM, buffer, video
        if (trf && frame >= tr_from) {
            auto& r = t->rootp->vlSymsp->TOP__m92_cart_top__core;
            if (!r.cpu_n_bcyst && !t_pbc_low) t_pbc_low = true;
            if (t_pbc_low && r.cpu_n_bcyst) { t_wait = true; t_pbc_low = false; }
            if (t_wait && r.ce_1_cpu) {
                if (r.cpu_mem_addr >= 0xc0000 || !r.cpu_m_io) fprintf(trf, "%d %05x %d %04x\n", frame, r.cpu_mem_addr, r.cpu_m_io * 2 + r.cpu_r_w, r.cpu_r_w ? r.cpu_mem_in : r.cpu_mem_out);
                t_wait = false;
            }
        }
        if (t->rootp->vlSymsp->TOP__m92_cart_top__core.dma_busy || t->rootp->vlSymsp->TOP__m92_cart_top__core.objram_we) dma_in_line = true;
        { auto& Q = t->rootp->vlSymsp->TOP__m92_cart_top__core__cart_sram; int n = (Q.f_wp - Q.f_rp) & 7; if (n > g_fmax) g_fmax = n; if (n) g_fbusy++;
          if (Q.p_stall) g_ffull++; }
        { static bool dl = getenv("TB_DMALOG") != nullptr; static bool pb = false; static long b0 = 0, held = 0; static int y0 = 0;
          if (dl) { auto& r = t->rootp->vlSymsp->TOP__m92_cart_top__core; auto& Q = t->rootp->vlSymsp->TOP__m92_cart_top__core__cart_sram;
            if (r.dma_busy && !pb) { b0 = clk; held = 0; y0 = y; }
            if (r.dma_busy && !Q.buf_ready) held++;
            { static long run = 0; if (r.dma_busy && !Q.buf_ready) run++; else run = 0;
              if (run == 300 || (run > 0 && run % 5000 == 0))
                fprintf(stderr, "HELD f%d clk %ld run %ld: buf_addr %04x live %d we %d s_base %04x s_n %d b_rd_iss %d b_fa %04x | pw %d pw_a %05x f %d | kind %d left %d ph %d | cpu_rd %d c_iss %d cpu_we %d cpu_addr %04x | c_req %d con_busy %d w_req %d\n",
                  frame, clk, run, Q.buf_addr, Q.buf_live, Q.buf_we, Q.s_base, Q.s_n, Q.b_rd_issued, Q.b_fa, Q.pw, Q.pw_a, (Q.f_wp - Q.f_rp) & 7, Q.kind, Q.left, Q.ph, Q.cpu_rd, Q.c_rd_issued, Q.cpu_we, Q.cpu_addr, Q.c_req, Q.con_busy, Q.w_req); }
            if (!r.dma_busy && pb) fprintf(stderr, "DMA frame %d line %d -> %d: %ld clocks, GA21 held %ld\n", frame, y0, y, clk - b0, held);
            pb = r.dma_busy; } }
        if (clk == 200) t->reset = 0;
        // SRAM (core 0x02xx, docs/34): the console's chip, not an ideal one. TB_SRAM_IDEAL=1: the old model (a word a clock).
        // A read's word is there only once its address has stood a whole clock before the edge that takes it (the pins'
        // 11 ns + the chip's 10 ns + the data's 7 ns: 28 ns, more than a clock); otherwise garbage (0xDEAD).
        // Writes: sram_half() below, at both edges.
        {
            static long a_since = 0; static uint32_t a_prev = 0xffffffff;
            uint32_t aa = t->sram_a & 0x3ffff;
            if (aa != a_prev) { a_since = clk; a_prev = aa; }
            if (sram_ideal) { if (!t->sram_we_n) sram_wr(aa, t->sram_dq_o, (~t->sram_be_n) & 3); }
            else sram_half();
            t->sram_dq_i = (sram_ideal || clk - a_since >= 1) ? sram[aa] : 0xdead;
        }
        // TB_STEAL=n: about one clock in n the mapper takes a chip for 12-40 clocks (the 68000's or an SH2's cart read):
        // its own address on the pins, garbage for the core
        if (steal_n) {
            for (int c = 0; c < 2; c++) {
                if (stl_left[c]) { if (--stl_left[c] == 0) rnd_steal &= ~(1 << c); }
                else if ((rand() % steal_n) == 0) { stl_left[c] = 12 + rand() % 29; rnd_steal |= 1 << c; n_steal++; }
            }
        }
        if (mapsteal) {
            int ms = 0; uint32_t a = t->bus_addr; uint32_t bk = a >> 19;
            bool ours = t->ours;   // (the window's own decode, m92_window.sv)
            if (t->bus_ce && t->bus_oe && !ours && bk != 31 && t->on) ms = bk >= 16 ? 2 : 1;
            if (ms && !map_steal) { n_mapsteal++; mst_y[y / 8 * 8]++; }
            if (ms) mst_clk++;
            map_steal = ms;
        }
        // (docs/40) TB_GLITCH=<per mille>: the console's short steals (core 0x0207: 150,000-190,000 a second, all but a few 3
        // clocks or less, 4 in 5 on chip 0): at each edge of a console access's CE, with that chance, a pulse of 1-3 clocks
        if (glitch_pm) {
            if (gl_left) { if (--gl_left == 0) gl_steal = 0; }
            else if (t->bus_ce != gl_ce && t->on && (rand() % 1000) < glitch_pm) { gl_left = 1 + rand() % 3; gl_steal = (rand() % 5) ? 1 : 2; n_glitch++; }
            gl_ce = t->bus_ce;
        }
        t->ps_steal = rnd_steal | map_steal | gl_steal;
        // PSRAM
        for (int c = 0; c < 2; c++) {
            uint32_t a = (c ? t->ps1_addr : t->ps0_addr) & 0x7ffffe;
            if ((t->ps_grant >> c) & 1) a = 0x7f0000 + (rand() & 0xfffe);       // the mapper's address (once granted)
            if (a != pa[c]) { pa[c] = a; pa_t[c] = clk; }
            uint16_t d = (clk - pa_t[c] >= PS_T - 1) ? chip[c][a >> 1] : 0xdead;
            if ((t->ps_grant >> c) & 1) d = rand();
            if (c) t->ps1_dato = d; else t->ps0_dato = d;
        }
        // every ROM answer checked against the image (the requests' addresses kept as the core makes them)
        {
            auto& T = t->rootp->vlSymsp->TOP__m92_cart_top;
            if (T.bg_req) q_bg = T.bg_a; if (T.sp_req) q_sp = T.sp_a; if (T.cpu_req) q_cpu = T.cpu_a;
            auto w = [&](uint32_t a) { return (uint64_t)(sdr[a] | (sdr[a + 1] << 8)); };
            if (T.bg_rdy) { uint64_t e = w(q_bg) | (w(q_bg + 2) << 16); n_chk++; if ((uint32_t)T.bg_d != (uint32_t)e) n_badrom++; }
            if (T.sp_rdy) { uint64_t e = w(q_sp) | (w(q_sp + 2) << 16) | (w(q_sp + 4) << 32) | (w(q_sp + 6) << 48); n_chk++; if (T.sp_d != e) n_badrom++; }
            if (T.cpu_rdy) { uint64_t e = w(q_cpu) | (w(q_cpu + 2) << 16) | (w(q_cpu + 4) << 32) | (w(q_cpu + 6) << 48); n_chk++; if (T.cpu_d != e) n_badrom++; }
        }
        // TB_CACHE=1: how often a direct-mapped cache of 256 / 512 / 1024 entries would hold the tile and sprite reads
        if (cache_on) {
            auto& top = *t;
            bool br = t->rootp->vlSymsp->TOP__m92_cart_top.bg_req, sr = t->rootp->vlSymsp->TOP__m92_cart_top.sp_req;
            if (br) { uint32_t a = t->rootp->vlSymsp->TOP__m92_cart_top.bg_a >> 2; for (int k = 0; k < 3; k++) { uint32_t n = 256u << k; if (ctag[0][k][a % n] == a) chit[0][k]++; else ctag[0][k][a % n] = a; } cn_[0]++; }
            if (sr) { uint32_t a = t->rootp->vlSymsp->TOP__m92_cart_top.sp_a >> 3; for (int k = 0; k < 3; k++) { uint32_t n = 256u << k; if (ctag[1][k][a % n] == a) chit[1][k]++; else ctag[1][k][a % n] = a; } cn_[1]++; }
            (void)top;
        }
        // (docs/23) GA23's tile rows: a layer asks for the next tile's row when it loads the current one; if its row
        // has not come back by its next load, the shifter takes the old row - 8 wrong pixels on that line
        {
            auto& S = t->rootp->vlSymsp->TOP__m92_cart_top__core;
            bool rq[3] = {(bool)S.ga23__DOT__sdram__DOT__req_a, (bool)S.ga23__DOT__sdram__DOT__req_b, (bool)S.ga23__DOT__sdram__DOT__req_c},
                 rd[3] = {(bool)S.ga23__DOT__sdram__DOT__rdy_a, (bool)S.ga23__DOT__sdram__DOT__rdy_b, (bool)S.ga23__DOT__sdram__DOT__rdy_c};
            for (int k = 0; k < 3; k++) {
                if (rd[k] && t_out[k] >= 0) { long l = clk - t_out[k]; if (l > lat_max[k]) lat_max[k] = l; if (l < 64) lat_h[k][l]++; else lat_h[k][63]++; t_out[k] = -1; }
                if (rq[k] && !rq_d[k]) { if (t_out[k] >= 0) { n_late[k]++; late_f[frame]++; late_y[y / 8 * 8]++; } t_out[k] = clk; }
                rq_d[k] = rq[k];
            }
        }
        // the console's bus
        if (clk > 300) {
            if (qi < q.size()) {
                Acc& A = q[qi];
                t->bus_addr = A.a; t->bus_ce = 1; t->bus_oe = !A.wr; t->bus_we = A.wr; t->bus_data = A.d;
                if (A.tag == 3) {               // (docs/28) a picture word: the clocks until the window holds it
                    auto& Wn = t->rootp->vlSymsp->TOP__m92_cart_top;
                    unsigned k = Wn.window__DOT__pw & 7;
                    bool ok = (Wn.window__DOT__hit0 && (Wn.window__DOT__lv[0] >> k & 1)) || (Wn.window__DOT__hit1 && (Wn.window__DOT__lv[1] >> k & 1));
                    if (ok && pv_at < 0) pv_at = qt;
                }
                if (++qt >= A.clocks) {
                    if (A.tag == 3) { int b = pv_at < 0 ? 63 : (pv_at > 62 ? 62 : pv_at); pv_hist[b]++; pv_at = -1; }
                    last_rd = t->map_do;
                    if (A.tag == 1) {           // a register: words 0, 1
                        if ((A.a & 0x1e) == 0) c_frame = last_rd;
                        if ((A.a & 0x1e) == 2) c_front = last_rd;
                    }
                    if (A.tag == 2) c_n = last_rd;                     // the run words
                    if (A.tag == 5) peek_b = last_rd;
                    if (A.tag == 6) peek_v = last_rd;
                    if (A.tag >= 7 && A.tag <= 9) dg[A.tag - 7] = last_rd;
                    if (A.tag == 3) c_buf.push_back(last_rd);          // a picture word
                    qi++; qt = 0;
                    t->bus_ce = 0; t->bus_oe = 0; t->bus_we = 0;
                }
            } else {
                t->bus_ce = 0; t->bus_oe = 0; t->bus_we = 0;
                q.clear(); qi = 0;
                if (console && t->on) {
                    if (cs == 0) { push(W | 0x40000, false, 0, CON_T, 1); push(W | 0x40002, false, 0, CON_T, 1); cs = 1; }
                    else if (cs == 1) {
                        if (c_front != 3 && c_frame != last_checked && crop.count(c_frame)) {
                            push(W | (0x40100 + c_front * 2), false, 0, CON_T, 0);     // lock it
                            c_front_locked = c_front;
                            push(W | 0x200, false, 0, CON_T, 2);                       // its run words
                            cs = 2;
                        } else cs = 0;
                    } else if (cs == 2) {
                        c_buf.clear();
                        for (int i = 0; i < 0x100; i++) push(W | (i * 2), false, 0, CON_T, 3);           // the palette
                        for (int i = 0; i < 0x100 + c_n; i++) push(W | (0x400 + i * 2), false, 0, CON_T, 3);   // the image
                        cs = 3;
                    } else if (cs == 3) {
                        // decode and compare with the core's picture c_frame
                        // decode, then compare with the core's pictures c_frame - 1, c_frame, c_frame + 1 (the last two
                        // only to tell a numbering slip from a wrong picture)
                        std::vector<uint16_t> dec(320 * 224, 0xffff); bool shortline = false;
                        static const uint32_t BBk[3] = {0x12000, 0x1C400, 0x26800};
                        const bool packed = (sram[BBk[c_front_locked] + 0x103] & 4) != 0;     // (docs/07: 8 bits a pixel)
                        if (packed) { packed_pics++;
                            for (int yy = 0; yy < 224; yy++) { int off = c_buf[0x100 + yy] - 0x100;
                                for (int k = 0; k < 160; k++) { uint16_t w = 0x200 + off + k < (int)c_buf.size() ? c_buf[0x200 + off + k] : 0;
                                    dec[yy * 320 + 2 * k] = c_buf[w >> 8] & 0x7fff; dec[yy * 320 + 2 * k + 1] = c_buf[w & 0xff] & 0x7fff; } } }
                        else for (int yy = 0; yy < 224; yy++) {
                            int off = c_buf[0x100 + yy] - 0x100, xx = 0;
                            while (xx < 320 && 0x200 + off < (int)c_buf.size()) {
                                uint16_t w = c_buf[0x200 + off++]; int len = (w >> 8) + 1; uint16_t col = c_buf[w & 0xff] & 0x7fff;
                                for (int k = 0; k < len && xx < 320; k++, xx++) dec[yy * 320 + xx] = col;
                            }
                            if (xx != 320) shortline = true;
                        }
                        // the picture's flags (info word 3): bit 0 cut (the 32X shows the last good one), bit 1 the fixed palette
                        static const uint32_t BBf[3] = {0x12000, 0x1C400, 0x26800};
                        uint16_t flags = sram[BBf[c_front_locked] + 0x103];
                        auto q332 = [](uint16_t c) { int r = c & 31, g = (c >> 5) & 31, b = (c >> 10) & 31;
                            int R = ((r >> 2) << 2) | (r >> 3), G = ((g >> 2) << 2) | (g >> 3), B = ((b >> 3) << 3) | ((b >> 3) << 1) | (b >> 4);
                            return (uint16_t)((B << 10) | (G << 5) | R); };
                        long bd[3] = {-1, -1, -1};
                        for (int d = -1; d <= 1; d++) if (crop.count(c_frame + d)) { auto& r = crop[c_frame + d]; long b = 0;
                            for (int i = 0; i < 320 * 224; i++) b += dec[i] != ((flags & 2) ? q332(r[i]) : r[i]); bd[d + 1] = b; }
                        if (flags & 1) { cut_pics++; bd[1] = 0; }
                        if (flags & 2) fixed_pics++;
                        long bad = bd[1];
                        int ucol = 0; { std::vector<char> seen(32768, 0); for (auto v : crop[c_frame]) if (!seen[v & 0x7fff]) { seen[v & 0x7fff] = 1; ucol++; } }
                        // the same words straight from the SRAM model: the window's reads against them
                        {
                            static const uint32_t BB[3] = {0x12000, 0x1C400, 0x26800};
                            uint32_t b0 = BB[c_front_locked]; long wd = 0; int first = -1;
                            for (size_t i = 0; i < c_buf.size(); i++) { uint32_t si = i < 0x100 ? i : i + 0x100; if (sram[b0 + si] != c_buf[i]) { wd++; if (first < 0) first = i; } }
                            if (bad && bad_pics < 8) fprintf(stderr, "  window words different from the SRAM: %ld (first at %d: %04x vs %04x); SRAM n %u flag %u colours %u (the core's picture: %d); writer lost %u\n", wd, first, first >= 0 ? c_buf[first] : 0, first >= 0 ? sram[b0 + (first < 0x100 ? first : first + 0x100)] : 0, sram[b0 + 0x100], sram[b0 + 0x103], sram[b0 + 0x101], ucol, (unsigned)t->rootp->vlSymsp->TOP__m92_cart_top.writer__DOT__lost);
                            if (bad && bad_pics < 2) for (int yy = 0; yy < 224; yy++) { int off = c_buf[0x100 + yy] - 0x100, xx = 0, nr = 0; int nx = yy < 223 ? c_buf[0x100 + yy + 1] - 0x100 : c_n;
                                for (int o = off; o < nx && 0x200 + o < (int)c_buf.size(); o++) { xx += (c_buf[0x200 + o] >> 8) + 1; nr++; }
                                if (xx != 320) fprintf(stderr, "    line %d: %d runs, %d pixels\n", yy, nr, xx); }
                        }
                        {
                            checked++; if (bad) { bad_pics++; bad_px += bad; if (bad_pics < 8) fprintf(stderr, "picture %d: %ld pixels wrong (%d run words%s; against %d: %ld, %d: %ld)\n", c_frame, bad, c_n, shortline ? ", a line short" : "", c_frame - 1, bd[0], c_frame + 1, bd[2]); }
                        }
                        last_checked = c_frame; push(W | 0x40106, false, 0, CON_T, 0);        // unlock (3)
                        cs = 0;
                    }
                }
            }
        }
        // TB_DUMP: a picture published (the writer's front changed), a sound command
        if (dumpf && t->on && frame >= dump_from && frame < dump_to) {
            auto& T = t->rootp->vlSymsp->TOP__m92_cart_top;
            if (clk_on < 0) clk_on = clk;
            // (dumped 16 clocks after the front changed: the SRAM's last write reaches the chip a few clocks after its ack)
            if (T.front != 3 && (int)T.front_frame != d_ff && d_at < 0) d_at = clk + 16;
            if (d_at >= 0 && clk >= d_at) {
                d_at = -1; d_ff = T.front_frame;
                static const uint32_t BBd[3] = {0x12000, 0x1C400, 0x26800};
                uint32_t b0 = BBd[T.front & 3]; uint16_t n = sram[b0 + 0x100];
                uint64_t c = clk - clk_on; uint16_t hd[4] = {(uint16_t)T.front_frame, (uint16_t)T.frames, (uint16_t)T.front, 0};
                fwrite("M92P", 1, 4, dumpf); fwrite(&c, 8, 1, dumpf); fwrite(hd, 2, 4, dumpf);
                fwrite(&sram[b0], 2, 0x100, dumpf); fwrite(&sram[b0 + 0x100], 2, 4, dumpf);
                uint32_t nw = 0x100u + (n <= 40960 ? n : 0); fwrite(&sram[b0 + 0x200], 2, nw, dumpf);
                d_n++; d_w += nw;
            }
            if (t->snd_wr && !pwr) { uint64_t c = clk - clk_on; uint16_t cmd = t->snd_cmd; fwrite("M92S", 1, 4, dumpf); fwrite(&c, 8, 1, dumpf); fwrite(&cmd, 2, 1, dumpf); }
        }
        // the sound commands
        bool w = t->snd_wr;
        if (w && !pwr) { fprintf(slog, "%d C %02x\n", frame, t->snd_cmd); fflush(slog); }
        pwr = w;
        // the picture
        if (t->ce_pix) {
            bool hb = t->HBlank, vb = t->VBlank;
            if (!hb && !vb && x < 320 && y < 256) {
                img[y * 320 + x] = (t->R << 16) | (t->G << 8) | t->B;
                if (y < 240) cur[y * 320 + x] = ((t->B >> 3) << 10) | ((t->G >> 3) << 5) | (t->R >> 3);
            }
            if (!hb) x++;
            if (hb && !phb) {
                // GA21's copy in a shown line (MiSTer's never is in R-Type Leo's attract mode): dma.txt as tb.cpp's
                if (dma_in_line && !vb) { if (!dma_lines) dma_first = y; dma_lines++; }
                dma_in_line = false;
                x = 0; if (!vb) y++;
                if (getenv("TB_POKE_LINE") && (vb ? 240 : y) == (frame * 37) % 262) poke_all();
#ifdef M92_FAULT
                { static int ff = -2, fl0, fl1, fm; if (ff == -2) { ff = -1; if (getenv("TB_FAULT")) sscanf(getenv("TB_FAULT"), "%d:%d:%d:%d", &ff, &fl0, &fl1, &fm); }
                  t->rootp->vlSymsp->TOP__m92_cart_top__roms.fault = (frame == ff && y >= fl0 && y <= fl1) ? fm : 0; }
#endif
            }
            phb = hb;
            if (vb && !pvb) {
                if (t->on) {
                    if (pics_core >= 1 && y == 240) { for (int yy = 0; yy < 240; yy++) cur[yy * 320 + 319] = 0; crop[pics_core].assign(cur.begin() + top * 320, cur.begin() + (top + 224) * 320); if (crop.size() > 12) crop.erase(crop.begin()); }
                    pics_core++;
                }
                if (t->on && frame % 300 == 150) {   // (fit 10) GA22's counts through the window, against the module's
                    auto& G = t->rootp->vlSymsp->TOP__m92_cart_top__core__ga22;
                    if (dg_n) { int b = 0; fprintf(stderr, "frame %d: window registers 10-12 = %u %u %u (read 300 frames ago; GA22 now %u %u %u)\n", frame, dg[0], dg[1], dg[2], G.st_cols & 0xffff, G.st_hits & 0xffff, G.st_short & 0xffff); (void)b; }
                    push(W | 0x40014, false, 0, CON_T, 7); push(W | 0x40016, false, 0, CON_T, 8); push(W | 0x40018, false, 0, CON_T, 9); dg_n++;
                }
                if (fxt && t->on) {       // TB_FX=1 (docs/08): pause 400-460, a poke at 500, the core reset at 600
                    if (frame == 400) push(W | 0x40180, false, 0, 12, 0);
                    if (frame == 460) push(W | 0x40182, false, 0, 12, 0);
                    if (frame == 500) { push(W | 0x50000 | (0x1000 << 1), false, 0, 12, 0); push(W | 0x4C000 | (((1 << 8) | 0x5A) << 1), false, 0, 12, 0); }
                    if (frame == 502) fprintf(stderr, "TB_FX: the poke: SRAM word 0x1000 = %04x (low byte 5a wanted)\n", sram[0x1000]);
                    if (frame == 510) { push(W | 0x50000 | (0x1000 << 1), false, 0, 12, 0); for (int k = 0; k < 4; k++) push(W | 0x40012, false, 0, CON_T, 5); push(W | 0x40010, false, 0, CON_T, 6); }
                    if (frame == 512) fprintf(stderr, "TB_FX: the peek: register 8 = %04x (ff5a wanted), busy %d\n", peek_v, peek_b);
                    if (frame == 600) push(W | 0x40184, false, 0, 12, 0);
                    if (frame >= 395 && frame <= 470 && frame % 5 == 0) fprintf(stderr, "TB_FX: frame %d paused %d\n", frame, (int)t->rootp->vlSymsp->TOP__m92_cart_top.paused);
                    if (frame >= 598 && frame <= 640 && frame % 4 == 0) fprintf(stderr, "TB_FX: frame %d front %d frames %d\n", frame, (int)t->rootp->vlSymsp->TOP__m92_cart_top.front, (int)t->rootp->vlSymsp->TOP__m92_cart_top.frames);
                }
                if (getenv("TB_FXBUF") && t->on) {   // (docs/42) the effects buffer: 512 words of chip 0 at cart 0x480000 + 2k x 1024 asked for, then compared
                    static int fb_n = 0, fb_bad = 0, fb_tot = 0; const int f0 = atoi(getenv("TB_FXBUF"));
                    if (frame >= f0 && (frame - f0) % 4 == 0 && fb_n < 20) {
                        uint32_t wa = (0x480000u >> 1) + 512u * (uint32_t)fb_n * 3u + 1u;      // (odd starts: any word address)
                        for (int i = 0; i < 512; i++) chip[0][wa + i] = (uint16_t)(0x9E37u * (wa + i) + fb_n);
                        push(W | 0x44000 | ((wa & 0xfff) << 1), false, 0, 12, 0); push(W | 0x46000 | (((wa >> 12) & 0x3ff) << 1), false, 0, 12, 0);
                    }
                    if (frame >= f0 + 2 && (frame - f0 - 2) % 4 == 0 && fb_n < 20) {
                        uint32_t wa = (0x480000u >> 1) + 512u * (uint32_t)fb_n * 3u + 1u; int bad = 0;
                        auto& Wn = t->rootp->vlSymsp->TOP__m92_cart_top;
                        for (int i = 0; i < 512; i++) if (Wn.window__DOT__fxbuf[i] != chip[0][wa + i]) bad++;
                        fb_bad += bad; fb_tot += 512; fb_n++;
                        fprintf(stderr, "TB_FXBUF: fill %d at word 0x%06x: %d of 512 wrong (busy %d)%s\n", fb_n, wa, bad, (int)Wn.window__DOT__fx_busy, fb_n == 20 ? (fb_bad ? " - FAIL" : " - all 20 right") : "");
                    }
                }
                if (getenv("TB_STAGE") && t->on && frame >= 600 && frame % 3000 < 1100) {   // (docs/20) the menu's stage: the byte poked as the 32X does
                    push(W | 0x50000 | (0x10EB << 1), false, 0, 12, 0); push(W | 0x4C000 | (((2 << 8) | atoi(getenv("TB_STAGE"))) << 1), false, 0, 12, 0);
                }
                if (!getenv("TB_POKE_LINE")) poke_all();
                if (play) {
                    int fr = frame + 1;
                    int coin = (fr % 3000 >= 600 && fr % 3000 < 606), start = (fr % 3000 >= 700 && fr % 3000 < 706);
                    int ph = (fr / 180) % 4, rr = (fr / 90) % 3;
                    bool right = play == 2 ? (fr / 60) % 8 != 7 : rr == 0, left = play == 2 ? (fr / 60) % 8 == 7 : rr == 1;
                    int p = (right ? 1 : 0) | (left ? 2 : 0) | (ph == 2 ? 4 : 0) | (ph == 0 ? 8 : 0) | ((fr % 8 < 4) ? 16 : 0) | ((fr % 600 < 120) ? 32 : 0);
                    push(W | 0x60000 | ((p | (start << 10) | (coin << 11)) << 1), false, 0, 12, 0);    // the pad, through the window
                }
                if (dma_lines) { fprintf(dlog, "%d %d %d\n", frame, dma_first, dma_lines); fflush(dlog); dma_lines = 0; }
                uint64_t h = 14695981039346656037ULL;
                for (int i = 0; i < 320 * y; i++) { h ^= img[i]; h *= 1099511628211ULL; }
                fprintf(hlog, "%d %016llx %d\n", frame, (unsigned long long)h, y); fflush(hlog);
                static int ppm_from = getenv("TB_PPM_FROM") ? atoi(getenv("TB_PPM_FROM")) : 1 << 30, ppm_to = getenv("TB_PPM_TO") ? atoi(getenv("TB_PPM_TO")) : 1 << 30;
                if ((ppm_every && frame % ppm_every == 0) || (frame >= ppm_from && frame < ppm_to)) {
                    char fn[512]; snprintf(fn, sizeof fn, "%s/f%05d.ppm", od.c_str(), frame);
                    FILE* pp = fopen(fn, "wb"); fprintf(pp, "P6 320 %d 255\n", y);
                    for (int i = 0; i < 320 * y; i++) { uint8_t c3[3] = {(uint8_t)(img[i] >> 16), (uint8_t)(img[i] >> 8), (uint8_t)img[i]}; fwrite(c3, 1, 3, pp); }
                    fclose(pp);
                }
                frame++; y = 0;
            }
            pvb = vb;
        }
        t->clk_sys = 0; t->eval();
        if (!sram_ideal) sram_half();
        clk++;
    }
    auto& S = t->rootp->vlSymsp->TOP__m92_cart_top__core__cart_sram;
    auto& P = t->rootp->vlSymsp->TOP__m92_cart_top__roms;
    auto& G = t->rootp->vlSymsp->TOP__m92_cart_top__core__ga22;
    const char* pn[3] = {"CPU", "VRAM", "BUF"};
    { fprintf(stderr, "sram write violations (WE without a stable address around it, or with OE on): %ld; frames:", sram_viol); int n = 0; for (auto& p : sram_viol_f) if (n++ < 40) fprintf(stderr, " %d:%ld", p.first, p.second); fprintf(stderr, "\n"); }
    for (int k = 0; k < 3; k++) { fprintf(stderr, "ga23 layer %d: rows late %ld, the longest wait %ld clocks; waits:", k, n_late[k], lat_max[k]); for (int l = 0; l < 64; l++) if (lat_h[k][l]) fprintf(stderr, " %d:%ld", l, lat_h[k][l]); fprintf(stderr, "\n"); }
    if (glitch_pm) fprintf(stderr, "short steals (TB_GLITCH) %ld, %.0f a second\n", n_glitch, n_glitch * 40e6 / (double)clk);
    if (mapsteal) { fprintf(stderr, "mapper steals (console reads outside the window's zones) %ld, %ld clocks; by line:", n_mapsteal, mst_clk); for (auto& p : mst_y) fprintf(stderr, " %d:%ld", p.first, p.second); fprintf(stderr, "\n"); }
    { fprintf(stderr, "ga23 late rows by line:"); for (auto& p : late_y) fprintf(stderr, " %d:%ld", p.first, p.second); fprintf(stderr, "\n"); }
    { fprintf(stderr, "ga23 frames with late rows:"); int n = 0; for (auto& p : late_f) { if (n++ < 200) fprintf(stderr, " %d:%ld", p.first, p.second); } fprintf(stderr, " (%d frames)\n", n); }
    { const char* sn[5] = {"cpu", "vram", "buf", "writer", "console"}; for (int i = 0; i < 5; i++) fprintf(stderr, "sram %-7s %10u accesses (%7.0f a frame)\n", sn[i], S.st_n[i], S.st_n[i] / (double)(frame ? frame : 1));
      fprintf(stderr, "sram: the write FIFO's most words %d, clocks not empty %ld, the CPU held by a full FIFO %ld half-clocks\n", g_fmax, g_fbusy, g_ffull);
      fprintf(stderr, "sram: the CPU held %u clocks (%.2f %%), GA21 held %u, the writer's word waited %u clocks\n", S.st_hold[0], 100.0 * S.st_hold[0] / (double)clk, S.st_hold[1], S.st_wfull); }
    const char* cn[3] = {"tiles", "sprites", "cpu"};
    for (int i = 0; i < 3; i++) fprintf(stderr, "psram %-7s %10u reads (%7.0f a frame), %.1f clocks on average, %u at most\n", cn[i], P.st_n[i], P.st_n[i] / (double)(frame ? frame : 1), P.st_n[i] ? P.st_wait[i] / (double)P.st_n[i] : 0.0, P.st_wmax[i]);
    fprintf(stderr, "psram: words unsettled a clock before they were taken %u (tile rows %u), the mapper's steals %u (16 bits each)\n", (unsigned)P.mm_all, (unsigned)P.mm_bg, (unsigned)P.steal_n);
    fprintf(stderr, "sprites (GA22): %u columns drawn (%u from the column cache), %u dropped at a line's end, %u lines cut short, the longest fetch %u clocks\n", G.st_cols, G.st_hits, G.st_drop, G.st_short, G.st_wmax);
    { long n = 0; for (int i = 0; i < 64; i++) n += pv_hist[i];
      fprintf(stderr, "window picture reads %ld: clocks (40 MHz) from the read's start until the word is in the window:", n);
      long cum = 0; for (int i = 0; i < 64; i++) if (pv_hist[i]) { cum += pv_hist[i]; fprintf(stderr, " %s%d:%ld", i == 63 ? "never:" : "", i, pv_hist[i]); }
      fprintf(stderr, "\n"); }
    fprintf(stderr, "the core: started %d, pictures %d; the console checked %ld pictures through the window: %ld wrong (%ld pixels), %ld flagged cut (the last good one shown), %ld in the fixed palette, %ld packed\n", (int)t->on, pics_core, checked, bad_pics, bad_px, cut_pics, fixed_pics, packed_pics);
    if (cache_on) for (int i = 0; i < 2; i++) fprintf(stderr, "cache (%s): %ld reads; hits with 256 / 512 / 1024 entries: %.1f / %.1f / %.1f %%\n", i ? "sprites" : "tiles", cn_[i],
        100.0 * chit[i][0] / (cn_[i] ? cn_[i] : 1), 100.0 * chit[i][1] / (cn_[i] ? cn_[i] : 1), 100.0 * chit[i][2] / (cn_[i] ? cn_[i] : 1));
    fprintf(stderr, "ROM answers checked against the image: %ld, wrong %ld; the mapper took a chip %ld times (%u words read again)\n", n_chk, n_badrom, n_steal, P.st_steals);
    if (dumpf) { fclose(dumpf); fprintf(stderr, "TB_DUMP: %ld pictures, %ld words\n", d_n, d_w); }
    fprintf(stderr, "%d frames, %ld clocks\n", frame, clk);
    delete t; return 0;
}
