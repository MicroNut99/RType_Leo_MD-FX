// R-Type Leo MD-FX bench, the cart's whole core (fpga/rtl/m92_cart_top.sv): MiSTer's M92 core with the cart's SRAM
// (m92_sram), PSRAM (m92_psram) and GA22 (ga22_cart_patch.py), one clock (clk_sys, 40 MHz).
// The memories as the cart's chips: the SRAM a word a clock behind flip-flops; each PSRAM chip's data right only once
// its address has stood TB_PS_T clocks (7: 175 ns), otherwise 0xDEAD - so a read taken early shows.
// Usage: tb_cart <image.sdr> <frames> [ppm_every] [outdir]      env: TB_PS_T, TB_PLAY (1, 2: tb.cpp's)
#include "Vm92_cart_top.h"
#include "Vm92_cart_top___024root.h"
#include "Vm92_cart_top__Syms.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <string>

static std::vector<uint8_t> sdr;
static std::vector<uint16_t> sram(1 << 18);
static std::vector<uint16_t> chip[2];

// m92_psram.sv's packing: the chip's byte offset of the core's word pair
static uint32_t pack(uint32_t a) {
    uint32_t o = (a >> 1) & ~1u;
    if ((a & 0xc00000) == 0xc00000) return o - 0x380000;
    if (a & 0x400000) return o - 0x180000;
    return o;
}
static const uint32_t CHIP_BASE[2] = {0x100000, 0x000000};

int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "tb_cart <image.sdr> <frames> [ppm_every] [outdir]\n"); return 1; }
    FILE* f = fopen(argv[1], "rb"); if (!f) return 1;
    sdr.resize(0x1000000); fread(sdr.data(), 1, sdr.size(), f); fclose(f);
    int board = 0; { std::string c = std::string(argv[1]) + ".cfg"; FILE* g = fopen(c.c_str(), "r"); if (g) { fscanf(g, "%d", &board); fclose(g); } }
    int frames = atoi(argv[2]); int ppm_every = argc > 3 ? atoi(argv[3]) : 0; std::string od = argc > 4 ? argv[4] : ".";
    int PS_T = getenv("TB_PS_T") ? atoi(getenv("TB_PS_T")) : 7;
    int play = getenv("TB_PLAY") ? atoi(getenv("TB_PLAY")) : 0;
    // the chips' contents, as the image tool lays them (the core's words, interleaved, packed)
    for (int c = 0; c < 2; c++) chip[c].assign(1 << 22, 0);
    auto fill = [&](uint32_t from, uint32_t to) {
        for (uint32_t a = from; a < to; a += 2) {
            uint32_t w = a >> 1; int c = w & 1;
            uint32_t off = CHIP_BASE[c] + pack(a & ~3u);
            chip[c][off >> 1] = sdr[a] | (sdr[a + 1] << 8);
        }
    };
    fill(0x000000, 0x100000); fill(0x400000, 0x800000); fill(0xc00000, 0xe00000);

    Verilated::commandArgs(argc, argv);
    Vm92_cart_top* t = new Vm92_cart_top;
    t->board_cfg = board; t->dip_sw = 0; t->pause_rq = 0; t->coin = 0; t->start_buttons = 0; t->p1_input = 0; t->p2_input = 0;
    t->reset_n = 0;
    long clk = 0; int frame = 0; bool pvb = false, phb = false;
    std::vector<uint32_t> img(320 * 256); int x = 0, y = 0;
    FILE* slog = fopen((od + "/snd.txt").c_str(), "w");
    FILE* hlog = fopen((od + "/hash.txt").c_str(), "w");
    uint32_t pa[2] = {0, 0}; long pa_t[2] = {0, 0}; bool pwr = false;
    FILE* trf = getenv("TB_TRACE") ? fopen(getenv("TB_TRACE"), "w") : nullptr;
    int tr_to = getenv("TB_TRACE_TO") ? atoi(getenv("TB_TRACE_TO")) : 1 << 30;
    bool t_low = false, t_wait = false;
    while (frame < frames) {
        t->clk_sys = 1; t->eval();
        if (clk == 1000) t->reset_n = 1;
        // SRAM: a write lands at this edge, a read's data is on the pins by the next
        {
            uint32_t a = t->sram_a & 0x3ffff;
            if (!t->sram_we_n) { uint16_t m = (t->sram_be_n & 1 ? 0 : 0x00ff) | (t->sram_be_n & 2 ? 0 : 0xff00); sram[a] = (sram[a] & ~m) | (t->sram_dq_o & m); }
            t->sram_dq_i = sram[a];
        }
        // PSRAM: the data once the address has stood PS_T clocks
        for (int c = 0; c < 2; c++) {
            uint32_t a = (c ? t->ps1_addr : t->ps0_addr) & 0x7ffffe;
            if (a != pa[c]) { pa[c] = a; pa_t[c] = clk; }
            uint16_t d = (clk - pa_t[c] >= PS_T - 1) ? chip[c][a >> 1] : 0xdead;
            if (c) t->ps1_dato = d; else t->ps0_dato = d;
        }
        // TB_TRACE=<file>: every value the CPU takes from its bus (tb.cpp's), for frames below TB_TRACE_TO
        if (trf && frame < tr_to) {
            auto& r = t->rootp->vlSymsp->TOP__m92_cart_top__core;
            if (!r.cpu_n_bcyst && !t_low) t_low = true;
            if (t_low && r.cpu_n_bcyst) { t_wait = true; t_low = false; }
            if (t_wait && r.ce_1_cpu) {
                fprintf(trf, "%d %ld %05x %d %04x\n", frame, clk, r.cpu_mem_addr, r.cpu_m_io * 2 + r.cpu_r_w, r.cpu_r_w ? r.cpu_mem_in : r.cpu_mem_out);
                t_wait = false;
            }
        }
        // the sound commands
        bool w = t->snd_wr;
        if (w && !pwr) { fprintf(slog, "%d C %02x\n", frame, t->snd_cmd); fflush(slog); }
        pwr = w;
        // the picture
        if (t->ce_pix) {
            bool hb = t->HBlank, vb = t->VBlank;
            if (!hb && !vb && x < 320 && y < 256) img[y * 320 + x] = (t->R << 16) | (t->G << 8) | t->B;
            if (!hb) x++;
            if (hb && !phb) { x = 0; if (!vb) y++; }
            phb = hb;
            if (vb && !pvb && play) {
                int fr = frame + 1;
                t->coin = (fr % 3000 >= 600 && fr % 3000 < 606) ? 1 : 0;
                t->start_buttons = (fr % 3000 >= 700 && fr % 3000 < 706) ? 1 : 0;
                int ph = (fr / 180) % 4, rr = (fr / 90) % 3;
                bool right = play == 2 ? (fr / 60) % 8 != 7 : rr == 0, left = play == 2 ? (fr / 60) % 8 == 7 : rr == 1;
                t->p1_input = (right ? 1 : 0) | (left ? 2 : 0) | (ph == 2 ? 4 : 0) | (ph == 0 ? 8 : 0) | ((fr % 8 < 4) ? 16 : 0) | ((fr % 600 < 120) ? 32 : 0);
            }
            if (vb && !pvb) {
                uint64_t h = 14695981039346656037ULL;
                for (int i = 0; i < 320 * y; i++) { h ^= img[i]; h *= 1099511628211ULL; }
                fprintf(hlog, "%d %016llx %d\n", frame, (unsigned long long)h, y); fflush(hlog);
                if (ppm_every && frame % ppm_every == 0) {
                    char fn[512]; snprintf(fn, sizeof fn, "%s/f%05d.ppm", od.c_str(), frame);
                    FILE* p = fopen(fn, "wb"); fprintf(p, "P6 320 %d 255\n", y);
                    for (int i = 0; i < 320 * y; i++) { uint8_t c3[3] = {(uint8_t)(img[i] >> 16), (uint8_t)(img[i] >> 8), (uint8_t)img[i]}; fwrite(c3, 1, 3, p); }
                    fclose(p);
                }
                frame++; y = 0;
            }
            pvb = vb;
        }
        t->clk_sys = 0; t->eval();
        clk++;
    }
    auto& S = t->rootp->vlSymsp->TOP__m92_cart_top__core__cart_sram;
    auto& P = t->rootp->vlSymsp->TOP__m92_cart_top__roms;
    auto& G = t->rootp->vlSymsp->TOP__m92_cart_top__core__ga22;
    const char* pn[3] = {"CPU", "VRAM", "BUF"};
    for (int i = 0; i < 3; i++) fprintf(stderr, "sram %-4s %10u requests, waited %.3f clocks on average, %u at most\n", pn[i], S.st_req[i], S.st_req[i] ? S.st_wait[i] / (double)S.st_req[i] : 0.0, S.st_wmax[i]);
    fprintf(stderr, "sram writes lost: %u\n", S.st_lost);
    const char* cn[3] = {"tiles", "sprites", "cpu"};
    for (int i = 0; i < 3; i++) fprintf(stderr, "psram %-7s %10u reads (%7.0f a frame), %.1f clocks on average, %u at most\n", cn[i], P.st_n[i], P.st_n[i] / (double)(frame ? frame : 1), P.st_n[i] ? P.st_wait[i] / (double)P.st_n[i] : 0.0, P.st_wmax[i]);
    fprintf(stderr, "sprites (GA22): %u columns drawn, %u dropped at a line's end, the longest fetch %u clocks\n", G.st_cols, G.st_drop, G.st_wmax);
    fprintf(stderr, "the CPU's deferred clocks: %u now\n", (unsigned)t->rootp->vlSymsp->TOP__m92_cart_top__core.deferred_ce);
    fprintf(stderr, "%d frames, %ld clocks\n", frame, clk);
    delete t; return 0;
}
