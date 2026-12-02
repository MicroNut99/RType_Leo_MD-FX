// R-Type Leo MD-FX: the core's window in cart bank 26 - what the 68000 and the 32X's SH2s read and write there.
// Written for this port (GPL-2.0-or-later). clk = clk_sys (40 MHz): the cart's bus is sampled here as krikzz's mapper
// samples it at 50 MHz (both asynchronous to it).
//
// Bank 26 (byte offsets in the bank; the 68000 sees it through an SSF window, the SH2 at 0x22000000 + window x 512 KB):
//   + 0x00000-0x3FFFF  the locked picture's buffer (m92_writer.sv's layout), word w at + w x 2: the palette at + 0,
//                      the info at + 0x200, the frame buffer image at + 0x400
//   + 0x40000-0x4001F  the registers (words): 0 the newest picture's frame, 1 the newest picture (0-2; 3 none), 2 every
//                      picture made, 3 the sound log's write pointer, 4 the ID 0x4D39 ('M9'), 5 pixels the writer lost,
//                      6 the version 0x0100, 7 bit 0 the core running, bit 1 armed
//   + 0x40080          a read: the core starts (once armed)
//   + 0x40100 + b x 2  a read: picture b locked (0-2; 3 none) - the writer never writes it nor the newest
//   + 0x41000-0x413FF  the load port: word n at + 0x41000 + n x 4 (its high half; low half at + 2); word 2 (fit 9) the
//                      picture's first line of 240 (0-16; 8 until written); word 0xFF the key
//                      'M92K' arms the core; word 0 the board (MiSTer's .mra board byte: R-Type Leo
//                      0x00), word 1 the DIP switches (MiSTer's dip_sw: 0 = the games' defaults)
//   + 0x4E000-0x4E3FF  the sound log: 512 words {frame bits 7-0, command}, the newest at the write pointer - 1
//   + 0x60000 + (b << 1)  a read: the inputs b (12 bits: 9-0 player 1 as MiSTer's p1_input - right left down up, button 1
//                      to 6 -, 10 start 1, 11 coin 1)
// Version 0x0101 (docs/08, fit 8):
//   + 0x70000 + (b << 1)  a read: player 2's inputs (the same bits: start 2, coin 2)
//   + 0x40180 / + 0x40182 a read: the core paused / running again (MiSTer's pause_rq: the CPU stops at the next blank;
//                      the picture goes on as it stands); register 7 bit 2: paused
//   + 0x40184          a read: the core reset (16 clocks; the window, its memories and the key kept): the game again
//   + 0x50000 + (a << 1)  a read: the poke's word address a (15 bits: the CPU's RAM 0xE0000 + 2a)
//   + 0x4C000 + (v << 1)  a read: the poke: v = {byte enables (2), the byte (8)} written to that word (both bytes = the
//                      byte, the enables pick: 01 the even address, 10 the odd) - the options' lives, invulnerability
//   register 8         the peek: the word at the poke's address, read from the SRAM after each + 0x50000 read (the
//                      stage select's cheat - "if the byte is 1, write 3" - needs to see it); register 9 bit 0 busy
//   registers 10-12    (fit 10, docs/11) GA22: sprite columns drawn, of them from its column cache, lines that ended
//                      before all their columns were drawn (16 bits each, wrapping: the 32X takes the differences)
// A read that does something counts once its whole address is the same in three samples with CE and OE down (Mega Man X
// CD32X's rule, from Metal Slug CD32X's console findings), and once a read.
module m92_window (
    input clk,
    input reset,

    // the cart's bus, the bank already applied (byte address in the 16 MB space)
    input [23:0] bus_addr,
    input bus_ce,                   // a cart-ROM-area access
    input bus_oe,                   // a read (active high)
    input bus_we,                   // a write (either byte)
    input [15:0] bus_data,

    output reg [15:0] map_do,       // the window's word
    output ours,                    // this access is the window's (bank 26, picture / registers / sound log)
    output reg armed,
    output reg on,
    output reg [8:0] cfg_board,
    output reg [23:0] cfg_dip,
    output reg [7:0] cfg_top,       // (fit 9) the load port's word 2: the picture's first line (8 until written)

    output reg [11:0] pad,
    output reg [11:0] pad2,
    output reg pause,
    input paused,
    output reg srst,                // a pulse: the core reset
    output reg [14:0] poke_a,
    output reg [1:0] poke_be,
    output reg [7:0] poke_d,
    output reg poke_req,
    input poke_ack,
    output reg [1:0] lock,
    input [1:0] front,
    input [15:0] front_frame,
    input [15:0] frames,
    input [7:0] lost,
    input [7:0] snd_cmd,
    input snd_wr,

    // the locked picture's words from the SRAM (m92_sram's console port)
    input [17:0] base0, input [17:0] base1, input [17:0] base2,
    output reg [17:0] c_addr,
    output reg c_req,
    input [15:0] c_data,
    input c_ack,
    input [15:0] dg_cols, input [15:0] dg_hits, input [15:0] dg_short,  // (fit 10) GA22's counts (core 0x0203 on: m92_cart_top's)
    input [15:0] dg13, input [15:0] dg14, input [15:0] dg15,           // (core 0x0207, docs/39) the steals' record
    // (core 0x0209, docs/42) the effects buffer's words from PSRAM chip 0 (m92_psram.sv's channel 3)
    output reg fx_req, output reg [22:0] fx_addr, input [15:0] fx_dout, input fx_rdy
);

wire w26 = bus_ce && bus_addr[23:19] == 5'd26;
wire pic_zone = w26 && bus_addr[18] == 1'b0;
wire reg_zone = w26 && bus_addr[18:8] == 11'h400;
wire snd_zone = w26 && bus_addr[18:10] == 9'h138;
// (core 0x0209, docs/42) the effects buffer: + 0x48000-0x487FF, 512 words of PSRAM chip 0 fetched by the core.
// + 0x44000 + (lo << 1): the start's word address bits 11-0; + 0x46000 + (hi << 1): bits 22-12, and the fetch starts
// (512 words from the cart's word address {hi, lo}, chip 0: cart bytes 0-0x7FFFFF); register 16 (+ 0x40020) bit 0 busy.
// The 32X's effects not in SDRAM were read from the cart through krikzz's mapper - a steal of chip 0, which since core
// 0x0208 reaches the pins 75 ns late: the SH2's read (7 clocks) took a word not yet there (the console: the effects
// all noise). Now no read of the cart's PSRAM passes the mapper while the core runs.
wire fx_zone = w26 && bus_addr[18:11] == 8'h90;
// (core 0x0206, docs/38) all of bank 26 is the window's: a read anywhere in it never reaches krikzz's PSRAM. Before, a read
// outside the three zones - the lock (+ 0x40100), the pads (+ 0x60000 / 0x70000), the poke port, pause / run / reset -
// was the mapper's read of PSRAM chip 1 (map_m92.sv: sys1 = rom1.oe & !ours) and took the chip from the core for as long
// as the SH2's read lasted; the lock comes once a picture just after the core's frame - the tile rows late in lines 10-100.
// Nothing reads the PSRAM through bank 26 (the core's data in chip 1 ends in bank 22).
`ifdef M92_WINDOW_ZONES_ONLY
assign ours = armed && (pic_zone || reg_zone || snd_zone);
`else
assign ours = armed && w26;
`endif

// ---- reads that do something: the address the same three samples running, CE and OE down
reg [23:1] ra1, ra2, ra3; reg rd1, rd2, rd3, rd_taken;
wire ev = rd1 && rd2 && rd3 && ra1 == ra2 && ra2 == ra3 && !rd_taken;
always_ff @(posedge clk) begin
    ra1 <= bus_addr[23:1]; ra2 <= ra1; ra3 <= ra2;
    rd1 <= bus_ce && bus_oe; rd2 <= rd1; rd3 <= rd2;
    rd_taken <= rd1 ? (rd_taken | ev) : 1'b0;
end
wire e26 = ev && ra3[23:19] == 5'd26;
wire [18:0] ea = {ra3[18:1], 1'b0};

// ---- the load port's key
reg [3:0] s_w; reg [15:0] key_hi;
always_ff @(posedge clk) begin
    s_w <= {s_w[2:0], w26 && bus_addr[18:10] == 9'h104 && bus_we};
    if (reset) begin armed <= 1'b0; cfg_board <= 9'd0; cfg_dip <= 24'd0; cfg_top <= 8'd8; end
    else if (s_w[2:0] == 3'b011) begin
        if (!bus_addr[1]) key_hi <= bus_data;
        else begin
            if (bus_addr[9:2] == 8'hFF) armed <= {key_hi, bus_data} == 32'h4D39324B;      // 'M92K'
            if (bus_addr[9:2] == 8'h00) cfg_board <= bus_data[8:0];
            if (bus_addr[9:2] == 8'h01) cfg_dip <= {key_hi[7:0], bus_data};
            if (bus_addr[9:2] == 8'h02) cfg_top <= (bus_data[7:0] > 8'd16) ? 8'd16 : bus_data[7:0];
        end
    end
end

reg peek_go, peek_pend, pk_wait; reg [15:0] peek_q;  // (fit 8) the peek: asked, waiting for the lines to be idle, sent

// ---- start, lock, the inputs
always_ff @(posedge clk) begin
    srst <= 1'b0; peek_go <= 1'b0;
    if (poke_ack) poke_req <= 1'b0;
    if (reset) begin on <= 1'b0; lock <= 2'd3; pad <= 12'd0; pad2 <= 12'd0; pause <= 1'b0; poke_req <= 1'b0; end
    else begin
        if (e26 && armed && ea[18:8] == 11'h400 && ea[7:1] == 7'h40) on <= 1'b1;
        if (e26 && ea[18:8] == 11'h401 && ea[7] == 1'b0) lock <= ea[2:1];
        if (e26 && ea[18:8] == 11'h401 && ea[7:3] == 5'b10000) begin    // + 0x40180-0x40187
            if (ea[2:1] == 2'd0) pause <= 1'b1;
            if (ea[2:1] == 2'd1) pause <= 1'b0;
            if (ea[2:1] == 2'd2) srst <= 1'b1;
        end
        if (e26 && ea[18:15] == 4'hC) pad <= ea[12:1];
        if (e26 && ea[18:15] == 4'hE) pad2 <= ea[12:1];
        if (e26 && ea[18:16] == 3'b101) begin poke_a <= ea[15:1]; peek_go <= 1'b1; end
        if (e26 && ea[18:11] == 8'h98) begin poke_be <= ea[10:9]; poke_d <= ea[8:1]; poke_req <= 1'b1; end   // + 0x4C000-0x4C7FF
    end
end

// ---- (core 0x0209, docs/42) the effects buffer
reg [15:0] fxbuf [512];
reg [15:0] fx_q;
reg [11:0] fx_lo; reg [21:0] fx_w; reg [9:0] fx_i; reg fx_busy, fx_out; reg [11:0] fx_tmo;
always_ff @(posedge clk) begin
    fx_req <= 1'b0;
    if (reset) begin fx_busy <= 1'b0; fx_out <= 1'b0; end
    else begin
        if (e26 && ea[18:13] == 6'h22) fx_lo <= ea[12:1];                                  // + 0x44000-0x45FFF
        if (e26 && ea[18:13] == 6'h23 && !fx_busy) begin                                   // + 0x46000-0x47FFF
            fx_w <= {ea[10:1], fx_lo}; fx_i <= 10'd0; fx_busy <= 1'b1; fx_out <= 1'b0;
        end
        if (fx_busy && !fx_out) begin fx_req <= 1'b1; fx_addr <= {fx_w + {12'd0, fx_i}, 1'b0}; fx_out <= 1'b1; fx_tmo <= 12'd0; end
        if (fx_out && !fx_rdy) begin fx_tmo <= fx_tmo + 12'd1; if (fx_tmo == 12'hFFF) fx_out <= 1'b0; end   // (the core reset meanwhile: asked again)
        if (fx_rdy && fx_out) begin
            fxbuf[fx_i[8:0]] <= fx_dout; fx_out <= 1'b0;
            if (fx_i == 10'd511) fx_busy <= 1'b0; else fx_i <= fx_i + 10'd1;
        end
    end
    fx_q <= fxbuf[bus_addr[9:1]];
end

// ---- the sound log: 512 words in block RAM
reg [15:0] slog [512];
reg [8:0] s_wp; reg [7:0] fcount; reg pf;
reg [15:0] slog_q;
always_ff @(posedge clk) begin
    if (reset) begin s_wp <= 0; end
    else if (snd_wr) begin slog[s_wp] <= {front_frame[7:0], snd_cmd}; s_wp <= s_wp + 9'd1; end
    slog_q <= slog[bus_addr[9:1]];
end

// ---- the picture's words: two 8-word lines (the SH2 copies a 16-byte cache line at a time)
reg [15:0] ln [2][8];
reg [7:0] lv [2];                    // the words in
reg [14:0] ltag [2];                 // the line (word address >> 3) in the buffer
reg lcur;                            // which line the console is in
reg [17:0] l_base;
always_comb case (lock) 2'd0: l_base = base0; 2'd1: l_base = base1; default: l_base = base2; endcase

wire [17:0] pw = {1'b0, bus_addr[17:1]};          // the word the console is reading now (in the buffer)
wire [14:0] pl = pw[17:3];
wire hit0 = ltag[0] == pl, hit1 = ltag[1] == pl;
wire rd_pic = pic_zone && bus_oe;
reg f_on; reg f_l; reg [2:0] f_k; reg [3:0] f_n;   // the fill: which line, the word, the words left
reg skip_ack;                                       // an answer for a fill given up on is still to come
reg [1:0] prd;
reg [1:0] lock_d;
always_ff @(posedge clk) begin
    prd <= {prd[0], rd_pic};
    lock_d <= lock;
    // (another picture locked: what the lines hold is the old one's)
    if (reset || lock != lock_d) begin lv[0] <= 0; lv[1] <= 0; ltag[0] <= 15'h7FFF; ltag[1] <= 15'h7FFF; f_on <= 0; c_req <= 0; lcur <= 0; skip_ack <= 0;
        if (pk_wait) peek_pend <= 1'b1;                // (a peek in flight: asked again)
        pk_wait <= 1'b0; if (reset) peek_pend <= 1'b0; end
    else begin
        if (c_ack) c_req <= 1'b0;
        if (peek_go) peek_pend <= 1'b1;
        if (pk_wait && c_ack && !skip_ack && !f_on) begin peek_q <= c_data; pk_wait <= 1'b0; end
        if (rd_pic && prd[0] && !hit0 && !hit1) begin
            // a word in neither line: that line now, in the line the console is not in, from the word asked for
            f_l <= ~lcur; ltag[~lcur] <= pl; lv[~lcur] <= 8'd0; lcur <= ~lcur;
            f_k <= pw[2:0]; f_n <= 4'd8; f_on <= 1'b1;
            if (c_req && !c_ack) skip_ack <= 1'b1;
            if (pk_wait) begin pk_wait <= 1'b0; peek_pend <= 1'b1; end      // (the peek's answer will be skipped: again)
        end else begin
            if (rd_pic && prd[0] && (lcur ? hit0 : hit1)) lcur <= ~lcur;          // the console in the other line now
            if (f_on) begin
                if (c_ack && skip_ack) skip_ack <= 1'b0;
                else if (c_ack) begin
                    ln[f_l][f_k] <= c_data; lv[f_l][f_k] <= 1'b1;
                    f_k <= f_k + 3'd1; f_n <= f_n - 4'd1;
                    if (f_n == 4'd1) f_on <= 1'b0;
                end else if (!c_req && !skip_ack) begin c_addr <= l_base + {ltag[f_l], f_k}; c_req <= 1'b1; end
            end else if (peek_pend && !c_req && !pk_wait) begin
                c_addr <= {3'd0, poke_a}; c_req <= 1'b1; pk_wait <= 1'b1; peek_pend <= 1'b0;
            end else if (ltag[~lcur] != ltag[lcur] + 15'd1 && ltag[lcur] != 15'h7FFF && !c_req && !pk_wait) begin
                // idle: the line after the console's into the other buffer
                f_l <= ~lcur; ltag[~lcur] <= ltag[lcur] + 15'd1; lv[~lcur] <= 8'd0; f_k <= 3'd0; f_n <= 4'd8; f_on <= 1'b1;
            end
        end
    end
end

// ---- the word out
always_ff @(posedge clk) begin
    if (reg_zone) begin
        case (bus_addr[4:1])
        4'd0: map_do <= front_frame;
        4'd1: map_do <= {14'd0, front};
        4'd2: map_do <= frames;
        4'd3: map_do <= {7'd0, s_wp};
        4'd4: map_do <= 16'h4D39;
        4'd5: map_do <= {8'd0, lost};
`ifdef M92_VERSION
        4'd6: map_do <= `M92_VERSION;   // (fit 18, docs/29: 0x0111 R-Type Leo's core)
`else
        4'd6: map_do <= 16'h0103;   // (fit 10, docs/11: GA22's column cache; 0x0102 fit 9, 0x0101 fit 8)
`endif
        4'd7: map_do <= {13'd0, paused, armed, on};
        4'd8: map_do <= peek_q;
        4'd9: map_do <= {15'd0, peek_pend | pk_wait | peek_go};
        4'd10: map_do <= dg_cols;     // (fit 10, docs/11) GA22: sprite columns drawn (16 bits, wrapping)
        4'd11: map_do <= dg_hits;     //   of them from its column cache
        4'd12: map_do <= dg_short;    //   lines that ended before all their columns were drawn
        4'd13: map_do <= dg13;        // (core 0x0207) m92_stealrec.sv
        4'd14: map_do <= dg14;
        4'd15: map_do <= dg15;
        default: map_do <= 16'd0;
        endcase
        if (bus_addr[5]) map_do <= {15'd0, fx_busy};   // (core 0x0209) register 16 (+ 0x40020): the effects buffer filling
    end else if (snd_zone) map_do <= slog_q;
    else if (fx_zone) map_do <= fx_q;
    else if (hit0 && lv[0][pw[2:0]]) map_do <= ln[0][pw[2:0]];
    else if (hit1 && lv[1][pw[2:0]]) map_do <= ln[1][pw[2:0]];
end
endmodule
