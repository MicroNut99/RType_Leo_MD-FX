// R-Type Leo MD-FX bench, the cart's whole core (fpga/rtl/m92_cart_top.sv): MiSTer's M92 core with the cart's SRAM,
// PSRAM, GA22, the picture writer and the window in bank 26, one clock (clk_sys, 40 MHz).
// The memories as the cart's chips: the SRAM a word a clock behind flip-flops; each PSRAM chip's data right only once
// its address has stood TB_PS_T clocks (7: 175 ns), otherwise 0xDEAD - so a read taken early shows.
// The console as the 32X program will be: the key, the start, the pad each frame, and (TB_CONSOLE=1) each new picture
// locked and read through the window a word every TB_CON_T clocks, its runs decoded and compared with the core's own
// picture of that frame (224 lines from line 8) - the whole path, writer, SRAM, window.
// Usage: tb_cart <image.sdr> <frames> [ppm_every] [outdir]      env: TB_PS_T, TB_PLAY (1, 2), TB_CONSOLE, TB_CON_T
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

int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "tb_cart <image.sdr> <frames> [ppm_every] [outdir]\n"); return 1; }
    FILE* f = fopen(argv[1], "rb"); if (!f) return 1;
    sdr.resize(0x1000000); fread(sdr.data(), 1, sdr.size(), f); fclose(f);
    int board = 0; { std::string c = std::string(argv[1]) + ".cfg"; FILE* g = fopen(c.c_str(), "r"); if (g) { fscanf(g, "%d", &board); fclose(g); } }
    int frames = atoi(argv[2]); int ppm_every = argc > 3 ? atoi(argv[3]) : 0; std::string od = argc > 4 ? argv[4] : ".";
    int PS_T = getenv("TB_PS_T") ? atoi(getenv("TB_PS_T")) : 7;
    int play = getenv("TB_PLAY") ? atoi(getenv("TB_PLAY")) : 0;
    bool console = getenv("TB_CONSOLE") != nullptr;
    int CON_T = getenv("TB_CON_T") ? atoi(getenv("TB_CON_T")) : 8;
    for (int c = 0; c < 2; c++) chip[c].assign(1 << 22, 0);
    auto fill = [&](uint32_t from, uint32_t to) {
        for (uint32_t a = from; a < to; a += 2) { int c = (a >> 1) & 1; chip[c][(CHIP_BASE[c] + pack(a & ~3u)) >> 1] = sdr[a] | (sdr[a + 1] << 8); }
    };
    fill(0x000000, 0x100000); fill(0x400000, 0x800000); fill(0xc00000, 0xe00000);

    Verilated::commandArgs(argc, argv);
    Vm92_cart_top* t = new Vm92_cart_top;
    t->reset = 1;
    t->bus_addr = 0; t->bus_ce = 0; t->bus_oe = 0; t->bus_we = 0; t->bus_data = 0;
    long clk = 0; int frame = 0; bool pvb = false, phb = false;
    std::vector<uint32_t> img(320 * 256); int x = 0, y = 0;
    FILE* slog = fopen((od + "/snd.txt").c_str(), "w");
    FILE* hlog = fopen((od + "/hash.txt").c_str(), "w");
    uint32_t pa[2] = {0, 0}; long pa_t[2] = {0, 0}; bool pwr = false;
    // the console's accesses
    std::vector<Acc> q; size_t qi = 0; int qt = 0; uint16_t last_rd = 0;
    auto push = [&](uint32_t a, bool wr, uint16_t d, int clocks, int tag) { q.push_back({a, wr, d, clocks, tag}); };
    push(W | 0x41000, true, 0, 12, 0); push(W | 0x000000, false, 0, 6, 0);           // the board byte (word 0)
    push(W | 0x41002, true, (uint16_t)board, 12, 0); push(W | 0x000000, false, 0, 6, 0);
    push(W | 0x413FC, true, 0x4D39, 12, 0); push(W | 0x000000, false, 0, 6, 0);       // the key's high half, a gap
    push(W | 0x413FE, true, 0x324B, 12, 0); push(W | 0x000000, false, 0, 6, 0);       // its low half
    push(W | 0x40080, false, 0, 12, 0);                                               // the start
    int pics_core = -1;                             // the core's pictures since its start (the writer's numbering)
    std::map<int, std::vector<uint16_t>> crop;      // the core's picture n, 224 lines from 8, BGR555
    std::vector<uint16_t> cur(320 * 240);
    // the console's state: 0 idle, 1 reading the registers, 2 locked, reading a picture
    int cs = 0; int c_front = -1, c_frame = 0, c_n = 0; std::vector<uint16_t> c_buf; long checked = 0, bad_pics = 0, bad_px = 0, cut_pics = 0; int last_checked = -1;
    while (frame < frames) {
        t->clk_sys = 1; t->eval();
        if (clk == 200) t->reset = 0;
        // SRAM
        {
            uint32_t a = t->sram_a & 0x3ffff;
            if (!t->sram_we_n) { uint16_t m = (t->sram_be_n & 1 ? 0 : 0x00ff) | (t->sram_be_n & 2 ? 0 : 0xff00); sram[a] = (sram[a] & ~m) | (t->sram_dq_o & m); }
            t->sram_dq_i = sram[a];
        }
        // PSRAM
        for (int c = 0; c < 2; c++) {
            uint32_t a = (c ? t->ps1_addr : t->ps0_addr) & 0x7ffffe;
            if (a != pa[c]) { pa[c] = a; pa_t[c] = clk; }
            uint16_t d = (clk - pa_t[c] >= PS_T - 1) ? chip[c][a >> 1] : 0xdead;
            if (c) t->ps1_dato = d; else t->ps0_dato = d;
        }
        // the console's bus
        if (clk > 300) {
            if (qi < q.size()) {
                Acc& A = q[qi];
                t->bus_addr = A.a; t->bus_ce = 1; t->bus_oe = !A.wr; t->bus_we = A.wr; t->bus_data = A.d;
                if (++qt >= A.clocks) {
                    last_rd = t->map_do;
                    if (A.tag == 1) {           // a register: words 0, 1
                        if ((A.a & 0x1e) == 0) c_frame = last_rd;
                        if ((A.a & 0x1e) == 2) c_front = last_rd;
                    }
                    if (A.tag == 2) c_n = last_rd;                     // the run words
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
                        auto& ref = crop[c_frame]; long bad = 0;
                        if (c_n >= 40960) cut_pics++;
                        else {
                            for (int yy = 0; yy < 224; yy++) {
                                int off = c_buf[0x100 + yy] - 0x100, xx = 0;
                                while (xx < 320 && 0x200 + off < (int)c_buf.size()) {
                                    uint16_t w = c_buf[0x200 + off++]; int len = (w >> 8) + 1; uint16_t col = c_buf[w & 0xff];
                                    for (int k = 0; k < len && xx < 320; k++, xx++) if ((col & 0x7fff) != ref[yy * 320 + xx]) bad++;
                                }
                                if (xx != 320) bad += 320 - xx;
                            }
                            checked++; if (bad) { bad_pics++; bad_px += bad; if (bad_pics < 5) fprintf(stderr, "picture %d: %ld pixels wrong (%d run words)\n", c_frame, bad, c_n); }
                        }
                        last_checked = c_frame; push(W | 0x40106, false, 0, CON_T, 0);        // unlock (3)
                        cs = 0;
                    }
                }
            }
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
            if (hb && !phb) { x = 0; if (!vb) y++; }
            phb = hb;
            if (vb && !pvb) {
                if (t->on) {
                    if (pics_core >= 0 && y == 240) { crop[pics_core].assign(cur.begin() + 8 * 320, cur.begin() + 232 * 320); if (crop.size() > 12) crop.erase(crop.begin()); }
                    pics_core++;
                }
                if (play) {
                    int fr = frame + 1;
                    int coin = (fr % 3000 >= 600 && fr % 3000 < 606), start = (fr % 3000 >= 700 && fr % 3000 < 706);
                    int ph = (fr / 180) % 4, rr = (fr / 90) % 3;
                    bool right = play == 2 ? (fr / 60) % 8 != 7 : rr == 0, left = play == 2 ? (fr / 60) % 8 == 7 : rr == 1;
                    int p = (right ? 1 : 0) | (left ? 2 : 0) | (ph == 2 ? 4 : 0) | (ph == 0 ? 8 : 0) | ((fr % 8 < 4) ? 16 : 0) | ((fr % 600 < 120) ? 32 : 0);
                    push(W | 0x60000 | ((p | (start << 10) | (coin << 11)) << 1), false, 0, 12, 0);    // the pad, through the window
                }
                uint64_t h = 14695981039346656037ULL;
                for (int i = 0; i < 320 * y; i++) { h ^= img[i]; h *= 1099511628211ULL; }
                fprintf(hlog, "%d %016llx %d\n", frame, (unsigned long long)h, y); fflush(hlog);
                if (ppm_every && frame % ppm_every == 0) {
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
    fprintf(stderr, "the core: started %d, pictures %d; the console checked %ld pictures through the window: %ld wrong (%ld pixels), %ld past the run cap\n", (int)t->on, pics_core, checked, bad_pics, bad_px, cut_pics);
    fprintf(stderr, "%d frames, %ld clocks\n", frame, clk);
    delete t; return 0;
}
