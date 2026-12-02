// R-Type Leo MD-FX: the M92 core's ROMs in the EverDrive PRO's two PSRAM chips, in place of MiSTer's SDRAM.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz); the core's
// clk_ram is clk_sys on the cart.
//
// The three ROM channels of the core (rtl/m92.sv's sdr_bg_*, sdr_sprite_*, sdr_cpu_*): an address and a one-clock
// request; the data and a one-clock ready later. The words are interleaved over the chips (an even 16-bit word in
// chip 0, an odd one in chip 1), so a tile row (32 bits) is one read in each chip at the same time and a sprite row or
// a CPU cache line (64 bits) two. A chip read: the address held PS_LAT clocks, the data taken in the last one
// (Gate of Thunder CD32X's console figure: a read right in the address's 8th clock at 50 MHz, 160 ns; 7 at 40 MHz
// is 175 ns).
//
// The core's ROM space (byte addresses) packed into each chip (bytes, from the chip's base CHIP0_BASE / CHIP1_BASE):
//   CPU ROM    0x000000-0x0FFFFF (1 MB)  -> + 0x000000 (512 KB a chip)
//   sprites    0x400000-0x7FFFFF (4 MB)  -> + 0x080000 (2 MB a chip)
//   tiles      0xC00000-0xDFFFFF (2 MB)  -> + 0x280000 (1 MB a chip)     3.5 MB a chip in all
// A chip's word holds the core's little-endian word (the byte at the even address in bits 7-0) - the image tool lays
// the data out so; krikzz's PSRAM reads put the file's even byte in bits 15-8, so the tool swaps each pair of bytes.
`ifndef M92_PS_LAT
`define M92_PS_LAT 7
`endif
module m92_psram #(
    parameter [3:0] PS_LAT = 4'd`M92_PS_LAT,     // (docs/35) the kit's macro: 8 = 200 ns
    parameter [15:0] CPU_WAIT = 16'd48,
    parameter [22:0] CHIP0_BASE = 23'h100000,     // chip 0: after the 68000's and the 32X's program (banks 0-1)
    parameter [22:0] CHIP1_BASE = 23'h000000      // chip 1: from bank 16
) (
    input clk,
    input reset,

    input [24:0] bg_addr, input bg_req, output reg [31:0] bg_dout, output reg bg_rdy,
    input [24:0] sp_addr, input sp_req, output reg [63:0] sp_dout, output reg sp_rdy,
    input [24:0] cpu_addr, input cpu_req, output reg [63:0] cpu_dout, output reg cpu_rdy,

    // the chips (byte addresses; reads only - the image is loaded before the core starts)
    output reg [22:0] ps0_addr, output reg ps0_oe, input [15:0] ps0_dato,
    output reg [22:0] ps1_addr, output reg ps1_oe, input [15:0] ps1_dato,
    // the 68000 or an SH2 reading the cart's ROM in chip c through krikzz's mapper: asynchronous. Two clocks later the
    // chip's pins are the mapper's (grant, map_m92.sv's mux) until it is done; a word being read then is read again.
    input [1:0] steal,
    output [1:0] grant,
    // (core 0x0209, docs/42) a word of chip 0 for the window's effects buffer (m92_window.sv): asked with fx_req (its
    // chip byte address), given with fx_rdy - whenever chip 0 has nothing of the core's to read (channel 3)
    input fx_req, input [22:0] fx_addr, output reg [15:0] fx_dout, output reg fx_rdy,

    // (docs/35) the console's measure: reads whose word one clock before the taking differed from the word taken (all /
    // the tile rows'), and the mapper's steals - 16 bits each, wrapping, for the window's registers 10-12
    output reg [15:0] mm_all /*verilator public*/, output reg [15:0] mm_bg /*verilator public*/,
    output reg [15:0] steal_n /*verilator public*/,
    output reg [31:0] st_wait [3] /*verilator public*/,   // clocks from request to ready, summed (bg, sprite, cpu)
    output reg [15:0] st_wmax [3] /*verilator public*/,
    output reg [31:0] st_n [3] /*verilator public*/
);

// a chip's byte offset for the core's byte address (the word in that chip: core word >> 1)
function [22:0] pack(input [24:0] a);
    reg [22:0] o;    // (a >> 1) with bit 0 clear: the chip's byte offset of the core's word pair
    begin
        o = {a[23:2], 1'b0};
        if (a[23:22] == 2'b11) pack = o - 23'h380000;        // tiles 0xC00000-: 0x600000- -> 0x280000-
        else if (a[22]) pack = o - 23'h180000;               // sprites 0x400000-: 0x200000- -> 0x080000-
        else pack = o;                                        // CPU ROM 0-: 0- -> 0-
    end
endfunction

// the requests: channel 0 bg (2 words: 1 a chip), 1 sprite (4: 2 a chip), 2 cpu (4: 2 a chip)
reg        r_v [3];
reg [24:0] r_a [3];
reg [1:0]  r_done0 [3], r_done1 [3];      // words done in chip 0 / chip 1
reg [15:0] r_t [3];
reg [15:0] r_w [3][4];                    // the words, in the core's order

wire [1:0] r_need [3];
assign r_need[0] = 2'd1; assign r_need[1] = 2'd2; assign r_need[2] = 2'd2;

// a chip's sequencer: whose word, which of its words, the clock count
reg        c_busy [2];
reg [1:0]  c_ch [2];
reg        c_k [2];                       // 0 the request's first word in this chip, 1 its second
reg [3:0]  c_cnt [2];
reg [15:0] e_w [2];                       // (docs/35) the word one clock before it is taken
reg fx_v; reg [22:0] fx_a;                 // (core 0x0209) the effects buffer's word asked for, not yet read
`ifdef M92_FAULT
// (docs/36, the bench only) fault[c]: chip c's tile-row words are given as that chip's previous word (a chip that did not
// start a new read) - set by tb_cart for chosen lines
reg [1:0] fault /*verilator public*/ = 2'b00;
reg [15:0] last_w [2];
`endif

// the next job of chip c: the first channel (bg, sprite, cpu) with a word left in it that is not being read - but the
// CPU first once its request has waited CPU_WAIT clocks (in sprite-heavy lines the tiles and sprites would keep it
// out for a whole line: the bench saw 2,495 clocks)
`ifdef M92_BG_DELAY
// (docs/37, the bench only) a tile row is not started before it has waited M92_BG_DELAY clocks: rows made late on purpose
`define BG_OK (r_a[0][7:4] != 4'd0 || r_t[0] >= 16'd`M92_BG_DELAY)   // one row in 16 (its address), late on purpose
`else
`define BG_OK 1'b1
`endif
function [2:0] next_job(input int c);       // {valid, channel}
    begin
        next_job = 3'b000;
        for (int k = 2; k >= 0; k--) begin
            if (r_v[k] && (k != 0 || `BG_OK) && (c == 0 ? r_done0[k] : r_done1[k]) + ((c_busy[c] && c_ch[c] == k) ? 2'd1 : 2'd0) < r_need[k])
                next_job = {1'b1, k[1:0]};
        end
        // (fit 16, docs/23-25) ...but never ahead of a tile row: GA23's three layers ask for their rows one after another and
        // each must be back within 48 clocks (its next load) - a tile row late is 8 wrong pixels on that line
        if (r_v[2] && r_t[2] >= CPU_WAIT && (c == 0 ? r_done0[2] : r_done1[2]) < r_need[2] &&
            !(r_v[0] && (c == 0 ? r_done0[0] : r_done1[0]) + ((c_busy[c] && c_ch[c] == 2'd0) ? 2'd1 : 2'd0) < r_need[0])) next_job = 3'b110;
    end
endfunction

// the steal, into this clock: grant from the second sample (a word the chip was reading then is dropped, read again)
// (core 0x0208, docs/40) ...once it has been seen STEAL_MIN samples running. Core 0x0207 counted on the console 150,000-
// 190,000 steals a second in play and all but a few were 3 clocks or less (a mapper read is 8 or more: the 68000's MD+ read
// 13): pulses of sys0 / sys1 (map_m92.sv) where krikzz's decode and the window's own disagree for a few nanoseconds as the
// bus changes - each one held the chips back (no job picked while it stood) or took a word away. A steal shorter than
// STEAL_MIN clocks is ignored; a real one reaches the pins STEAL_MIN - 1 clocks later than before (75 ns at 4).
`ifndef M92_STEAL_MIN
`define M92_STEAL_MIN 4
`endif
localparam STEAL_MIN = `M92_STEAL_MIN;
reg [1:0] st_raw [6];
reg [1:0] st_s1, st_s2;
always_comb begin
    st_s1 = 2'b11;
    for (int k = 0; k < STEAL_MIN; k = k + 1) st_s1 = st_s1 & st_raw[k];
end
always_ff @(posedge clk) begin
    st_raw[0] <= steal;
    for (int k = 1; k < 6; k = k + 1) st_raw[k] <= st_raw[k - 1];
    st_s2 <= st_s1;
end
assign grant = st_s2;
reg [31:0] st_steals /*verilator public*/;

integer i, c;
always_ff @(posedge clk) begin
    bg_rdy <= 1'b0; sp_rdy <= 1'b0; cpu_rdy <= 1'b0; fx_rdy <= 1'b0;
    if (fx_req) begin fx_v <= 1'b1; fx_a <= fx_addr; end
    if (reset) begin
        for (i = 0; i < 3; i = i + 1) begin r_v[i] <= 1'b0; st_wait[i] <= 0; st_wmax[i] <= 0; st_n[i] <= 0; end
        for (i = 0; i < 2; i = i + 1) c_busy[i] <= 1'b0;
        ps0_oe <= 1'b0; ps1_oe <= 1'b0; st_steals <= 0; mm_all <= 16'd0; mm_bg <= 16'd0; steal_n <= 16'd0; fx_v <= 1'b0;
    end else begin
        // new requests (a channel never has two at once)
        if (bg_req)  begin r_v[0] <= 1'b1; r_a[0] <= bg_addr;  r_done0[0] <= 0; r_done1[0] <= 0; r_t[0] <= 0; end
        if (sp_req)  begin r_v[1] <= 1'b1; r_a[1] <= sp_addr;  r_done0[1] <= 0; r_done1[1] <= 0; r_t[1] <= 0; end
        if (cpu_req) begin r_v[2] <= 1'b1; r_a[2] <= cpu_addr; r_done0[2] <= 0; r_done1[2] <= 0; r_t[2] <= 0; end
        for (i = 0; i < 3; i = i + 1) if (r_v[i]) r_t[i] <= r_t[i] + 16'd1;

        // the chips
        for (c = 0; c < 2; c = c + 1) begin
            if (c_busy[c]) begin
                c_cnt[c] <= c_cnt[c] + 4'd1;
`ifndef M92_PS_CE_WITH_ADDR
                // (docs/36) the chip selected a clock after its address is out: the address stands 25 ns before CE# falls
                // (it changed on the same edge as CE# before - a routing skew could start the access on a mixed address)
                if (c_cnt[c] == 4'd0 && !st_s1[c]) begin if (c == 0) ps0_oe <= 1'b1; else ps1_oe <= 1'b1; end
`endif
                if (c_cnt[c] == PS_LAT - 4'd2) e_w[c] <= c == 0 ? ps0_dato : ps1_dato;   // (docs/35) a clock early
                if (st_s1[c] && c_cnt[c] != PS_LAT - 4'd1) begin
                    // the mapper takes the pins at the next edge: this word again once it is done (not counted)
                    c_busy[c] <= 1'b0; st_steals <= st_steals + 1; steal_n <= steal_n + 16'd1;
                    if (c == 0) ps0_oe <= 1'b0; else ps1_oe <= 1'b0;
                end else if (c_cnt[c] == PS_LAT - 4'd1) begin
                    // the word is on the pins: word index in the request = 2 x k + c
`ifdef M92_FAULT
                    last_w[c] <= c == 0 ? ps0_dato : ps1_dato;
                    if (fault[c] && c_ch[c] == 2'd0) r_w[c_ch[c]][{c_k[c], c[0]}] <= last_w[c]; else
`endif
                    if (c_ch[c] == 2'd3) begin fx_dout <= ps0_dato; fx_rdy <= 1'b1; fx_v <= 1'b0; end   // (core 0x0209)
                    else begin
                    r_w[c_ch[c]][{c_k[c], c[0]}] <= c == 0 ? ps0_dato : ps1_dato;
                    if ((c == 0 ? ps0_dato : ps1_dato) != e_w[c]) begin
                        mm_all <= mm_all + 16'd1;
                        if (c_ch[c] == 2'd0) mm_bg <= mm_bg + 16'd1;
                    end
                    if (c == 0) r_done0[c_ch[c]] <= r_done0[c_ch[c]] + 2'd1; else r_done1[c_ch[c]] <= r_done1[c_ch[c]] + 2'd1;
                    end
                    c_busy[c] <= 1'b0;
                    if (c == 0) ps0_oe <= 1'b0; else ps1_oe <= 1'b0;
                end
            end else begin : pick_job
                reg [2:0] j; reg [24:0] a; reg kk; reg [22:0] off;
                j = next_job(c);
                if (j[2] && !st_s1[c] && !st_s2[c]) begin
                    a = r_a[j[1:0]];
                    kk = (c == 0 ? r_done0[j[1:0]] : r_done1[j[1:0]]) != 0;
                    // word (2k + c) of the request: core word a/2 + 2k + c lives in chip c at pack(a) + 2k bytes
                    off = pack(a) + (kk ? 23'd2 : 23'd0);
                    c_busy[c] <= 1'b1; c_ch[c] <= j[1:0]; c_k[c] <= kk; c_cnt[c] <= 4'd0;
`ifdef M92_PS_CE_WITH_ADDR
                    if (c == 0) begin ps0_addr <= CHIP0_BASE + off; ps0_oe <= 1'b1; end
                    else begin ps1_addr <= CHIP1_BASE + off; ps1_oe <= 1'b1; end
`else
                    if (c == 0) ps0_addr <= CHIP0_BASE + off; else ps1_addr <= CHIP1_BASE + off;
`endif
                end else if (c == 0 && !j[2] && fx_v && !st_s1[0] && !st_s2[0]) begin
                    // (core 0x0209) nothing of the core's for chip 0: the effects buffer's word (its own address)
                    c_busy[0] <= 1'b1; c_ch[0] <= 2'd3; c_k[0] <= 1'b0; c_cnt[0] <= 4'd0; ps0_addr <= fx_a;
`ifdef M92_PS_CE_WITH_ADDR
                    ps0_oe <= 1'b1;
`endif
                end
            end
        end

        // a request whose words are all in: its ready (the data from the words taken, this clock's included next clock)
        for (i = 0; i < 3; i = i + 1) begin
            if (r_v[i] && r_done0[i] == r_need[i] && r_done1[i] == r_need[i]) begin
                r_v[i] <= 1'b0;
                st_n[i] <= st_n[i] + 1; st_wait[i] <= st_wait[i] + r_t[i]; if (r_t[i] > st_wmax[i]) st_wmax[i] <= r_t[i];
                case (i)
                0: begin bg_dout <= {r_w[0][1], r_w[0][0]}; bg_rdy <= 1'b1; end
                1: begin sp_dout <= {r_w[1][3], r_w[1][2], r_w[1][1], r_w[1][0]}; sp_rdy <= 1'b1; end
                default: begin cpu_dout <= {r_w[2][3], r_w[2][2], r_w[2][1], r_w[2][0]}; cpu_rdy <= 1'b1; end
                endcase
            end
        end
    end
end
endmodule
