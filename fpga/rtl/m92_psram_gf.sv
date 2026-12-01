// Gun Force II MD+FX: the M92 core's ROMs in the EverDrive PRO's two PSRAM chips - a layout for this game alone
// (docs/32). Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz).
//
// m92_psram.sv (both games, fits 6-19) spreads every ROM over both chips (an even word in chip 0, an odd one in chip 1),
// so the tiles, the sprites and the CPU take turns on both; a tile row that waited behind the CPU was drawn late (the
// dashes, docs/23, 30). Here the chips are split by what they hold:
//   chip 1: the tiles alone (core 0xC00000-0xDFFFFF, 2 MB -> + 0x000000 from CHIP1_BASE). No CPU, no sprite, no cart
//           access ever reads chip 1 (the 68000's and the SH2s' reads are in chip 0), so a tile row is never behind
//           anything: two words one after the other, 2 x PS_LAT clocks.
//   chip 0: the CPU ROM (core 0x000000-0x0FFFFF, 1 MB -> + 0x000000) and the sprites (core 0x400000-0x7FFFFF, 4 MB ->
//           + 0x100000) from CHIP0_BASE, four words a request; the sprites first, the CPU first once it has waited
//           CPU_WAIT clocks (as m92_psram.sv).
// A word in a chip: the address held PS_LAT clocks, the data taken in the last (as m92_psram.sv). The steal (the
// mapper taking a chip for a cart access) as m92_psram.sv: the word being read then is read again.
module m92_psram_gf #(
    parameter [3:0] PS_LAT = 4'd7,
    parameter [15:0] CPU_WAIT = 16'd48,
    parameter [22:0] CHIP0_BASE = 23'h080000,     // chip 0: after the 68000's and the 32X's program (bank 0)
    parameter [22:0] CHIP1_BASE = 23'h000000      // chip 1: from bank 16
) (
    input clk,
    input reset,
    input [24:0] bg_addr, input bg_req, output reg [31:0] bg_dout, output reg bg_rdy,
    input [24:0] sp_addr, input sp_req, output reg [63:0] sp_dout, output reg sp_rdy,
    input [24:0] cpu_addr, input cpu_req, output reg [63:0] cpu_dout, output reg cpu_rdy,
    output reg [22:0] ps0_addr, output reg ps0_oe, input [15:0] ps0_dato,
    output reg [22:0] ps1_addr, output reg ps1_oe, input [15:0] ps1_dato,
    input [1:0] steal,
    output [1:0] grant,
    output reg [31:0] st_wait [3] /*verilator public*/,
    output reg [15:0] st_wmax [3] /*verilator public*/,
    output reg [31:0] st_n [3] /*verilator public*/
);
// the chip's byte offset of the core's byte address a (a word: bit 0 clear)
function [22:0] place(input [24:0] a);
    begin
        if (a[23:22] == 2'b11) place = CHIP1_BASE + {2'b00, a[20:1], 1'b0};               // tiles 0xC00000-: + 0
        else if (a[22]) place = CHIP0_BASE + 23'h100000 + {1'b0, a[21:1], 1'b0};       // sprites 0x400000-: + 1 MB
        else place = CHIP0_BASE + {3'b000, a[19:1], 1'b0};                              // CPU ROM 0-: + 0
    end
endfunction

// the requests: 0 bg (2 words, chip 1), 1 sprite (4, chip 0), 2 cpu (4, chip 0)
reg        r_v [3];
reg [24:0] r_a [3];
reg [2:0]  r_done [3];
reg [15:0] r_t [3];
reg [15:0] r_w [3][4];
wire [2:0] r_need [3];
assign r_need[0] = 3'd2; assign r_need[1] = 3'd4; assign r_need[2] = 3'd4;

reg        c_busy [2];
reg [1:0]  c_ch [2];
reg [3:0]  c_cnt [2];

reg [1:0] st_s1, st_s2;
always_ff @(posedge clk) begin st_s1 <= steal; st_s2 <= st_s1; end
assign grant = st_s2;
reg [31:0] st_steals /*verilator public*/;

// chip 0's next job: the sprite, or the CPU once it waited CPU_WAIT (or with no sprite waiting)
function [2:0] next0;
    begin
        next0 = 3'b000;
        if (r_v[2] && r_done[2] < r_need[2]) next0 = 3'b110;
        if (r_v[1] && r_done[1] < r_need[1] && !(r_v[2] && r_t[2] >= CPU_WAIT && r_done[2] < r_need[2])) next0 = 3'b101;
    end
endfunction

integer i, c;
always_ff @(posedge clk) begin
    bg_rdy <= 1'b0; sp_rdy <= 1'b0; cpu_rdy <= 1'b0;
    if (reset) begin
        for (i = 0; i < 3; i = i + 1) begin r_v[i] <= 1'b0; st_wait[i] <= 0; st_wmax[i] <= 0; st_n[i] <= 0; end
        for (i = 0; i < 2; i = i + 1) c_busy[i] <= 1'b0;
        ps0_oe <= 1'b0; ps1_oe <= 1'b0; st_steals <= 0;
    end else begin
        if (bg_req)  begin r_v[0] <= 1'b1; r_a[0] <= bg_addr;  r_done[0] <= 0; r_t[0] <= 0; end
        if (sp_req)  begin r_v[1] <= 1'b1; r_a[1] <= sp_addr;  r_done[1] <= 0; r_t[1] <= 0; end
        if (cpu_req) begin r_v[2] <= 1'b1; r_a[2] <= cpu_addr; r_done[2] <= 0; r_t[2] <= 0; end
        for (i = 0; i < 3; i = i + 1) if (r_v[i]) r_t[i] <= r_t[i] + 16'd1;

        for (c = 0; c < 2; c = c + 1) begin
            if (c_busy[c]) begin
                c_cnt[c] <= c_cnt[c] + 4'd1;
                if (st_s1[c] && c_cnt[c] != PS_LAT - 4'd1) begin
                    c_busy[c] <= 1'b0; st_steals <= st_steals + 1;
                    if (c == 0) ps0_oe <= 1'b0; else ps1_oe <= 1'b0;
                end else if (c_cnt[c] == PS_LAT - 4'd1) begin
                    r_w[c_ch[c]][r_done[c_ch[c]][1:0]] <= c == 0 ? ps0_dato : ps1_dato;
                    r_done[c_ch[c]] <= r_done[c_ch[c]] + 3'd1;
                    c_busy[c] <= 1'b0;
                    if (c == 0) ps0_oe <= 1'b0; else ps1_oe <= 1'b0;
                end
            end else begin : pick_job
                reg [2:0] j;
                j = c == 1 ? ((r_v[0] && r_done[0] < r_need[0]) ? 3'b100 : 3'b000) : next0();
                if (j[2] && !st_s1[c] && !st_s2[c]) begin
                    c_busy[c] <= 1'b1; c_ch[c] <= j[1:0]; c_cnt[c] <= 4'd0;
                    if (c == 0) begin ps0_addr <= place(r_a[j[1:0]]) + {19'd0, r_done[j[1:0]][1:0], 1'b0}; ps0_oe <= 1'b1; end
                    else begin ps1_addr <= place(r_a[j[1:0]]) + {19'd0, r_done[j[1:0]][1:0], 1'b0}; ps1_oe <= 1'b1; end
                end
            end
        end

        for (i = 0; i < 3; i = i + 1) begin
            if (r_v[i] && r_done[i] == r_need[i]) begin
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
