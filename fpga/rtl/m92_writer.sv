// R-Type Leo MD-FX: the picture writer - the M92 core's picture as the 32X wants it, in the cart's SRAM.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz).
//
// Each picture's 224 lines from TOP (of the core's 240 visible), 320 pixels each, as the 32X VDP's run-length mode
// (mode 3: a word a run, its length - 1 in the high byte, its colour's number in the low): Mega Man X CD32X's fit 9
// format, at 320 pixels wide. Each picture's colours numbered 1-255 in the order met (0 stays black), from a 512-entry
// hash table (block RAM: valid, BGR555, number), cleared after each picture; past 255 colours a pixel gets 255.
// MAME over a whole game (docs/06): at most 216 colours a picture, at most 36,211 runs.
//
// A picture's buffer (SRAM words, from its base): + 0x000 the palette (256 BGR555 words, the 32X's CRAM order),
// + 0x100 the info (0 the run words n, 1 the colours used, 2 the picture's frame number, 3 bit 0: past RUN_CAP, cut),
// + 0x200 what the 32X copies into its frame buffer as it is (0x100 + n words): the line table (line y's word = 0x100 +
// the run words before it; 224 lines) and from + 0x300 the runs.
// Three buffers. A finished picture becomes the front (front, front_frame); the next goes to the buffer that is neither
// the front nor the one the console has locked (lock: 3 none).
module m92_writer #(
    parameter [7:0] TOP = 8'd8,                    // the first of the 240 visible lines kept
    parameter [17:0] BASE0 = 18'h12000,            // the buffers (after the core's RAMs: words 0x00000-0x11FFF)
    parameter [17:0] BASE1 = 18'h1C400,
    parameter [17:0] BASE2 = 18'h26800,
    parameter [15:0] RUN_CAP = 16'd40960           // run words a picture at most (the buffers are 0xA400 words apart)
) (
    input clk,
    input reset,

    input ce_pix,
    input [14:0] rgb,
    input hblank,
    input vblank,

    // SRAM writes (to m92_sram's writer port): one held until taken
    output reg [17:0] w_addr,
    output reg [15:0] w_data,
    output reg w_req,
    input w_ack,

    input [1:0] lock,
    output reg [1:0] front,
    output reg [15:0] front_frame,
    output reg [15:0] frames,
    output reg [7:0] lost                          // pixels the writer had no room for (stops at 255)
);

// ---- the pixels of the kept lines, into a FIFO: {line start, line end, picture end, BGR555}
reg [8:0] x; reg [8:0] y; reg phb, pvb; reg in_line;
wire keep = (y >= TOP) && (y < TOP + 9'd224);
reg [17:0] fifo [512];
reg [8:0] f_wp, f_rp;
wire [8:0] f_n = f_wp - f_rp;
reg [17:0] f_in; reg f_put;
always_ff @(posedge clk) begin
    f_put <= 1'b0;
    if (reset) begin x <= 0; y <= 0; phb <= 1; pvb <= 1; f_wp <= 0; lost <= 0; end
    else if (ce_pix) begin
        phb <= hblank; pvb <= vblank;
        if (vblank && !pvb) begin
            f_in <= {3'b001, 15'd0}; f_put <= 1'b1;            // the picture's end
            y <= 0;
        end
        if (!hblank && !vblank) begin
            if (keep && x < 9'd320) begin
                f_in <= {x == 0, x == 9'd319, 1'b0, rgb}; f_put <= 1'b1;
            end
            x <= x + 9'd1;
        end
        if (hblank && !phb) begin x <= 0; if (!vblank) y <= y + 9'd1; end
    end
    if (f_put) begin
        if (f_n != 9'h1FF) begin fifo[f_wp] <= f_in; f_wp <= f_wp + 9'd1; end
        else if (lost != 8'hFF) lost <= lost + 8'd1;
    end
end

// ---- the colour table
reg [23:0] ht [512];                              // {valid, BGR555, number}
reg [8:0] ht_a, ht_wa; reg [23:0] ht_q; reg ht_we; reg [23:0] ht_d;
always_ff @(posedge clk) begin
    if (ht_we) ht[ht_wa] <= ht_d;
    ht_q <= ht[ht_a];
end
reg [17:0] f_q;                                   // the FIFO's word at f_rp (block RAM: read a clock later)
always_ff @(posedge clk) f_q <= fifo[f_rp];
function automatic [8:0] chash(input [14:0] c); chash = c[8:0] ^ {c[14:9], 3'b000} ^ {3'b000, c[14:9]}; endfunction

// ---- the consumer: a pixel's number, the runs, the SRAM words
reg [1:0] wbuf;
reg [17:0] base;
always_comb case (wbuf) 2'd0: base = BASE0; 2'd1: base = BASE1; default: base = BASE2; endcase

reg [3:0] st;
localparam S_IDLE = 4'd0, S_LOOK = 4'd1, S_CMP = 4'd2, S_NUM = 4'd3, S_FLUSH = 4'd4, S_END = 4'd5, S_INFO = 4'd6,
           S_CLR = 4'd7, S_PAL = 4'd8, S_GET = 4'd9;
reg [17:0] px;                                    // the pixel being numbered
reg [7:0] num, ncol;                              // its number; the colours so far
reg [7:0] r_num; reg [8:0] r_len; reg r_v;        // the run so far
reg [15:0] nrun;                                  // run words so far
reg [7:0] line;                                   // lines done
reg cut;
reg [1:0] info_i;
reg last_px;                                      // the pixel ends its line
reg [15:0] pend_w; reg [17:0] pend_a; reg pend_v; // a word waiting for the SRAM (palette or run or table)


always_ff @(posedge clk) begin
    ht_we <= 1'b0;
    if (w_req && w_ack) w_req <= 1'b0;
    if (reset) begin
        st <= S_CLR; ht_a <= 0; f_rp <= 0; wbuf <= 2'd0; front <= 2'd3; frames <= 0; front_frame <= 0;
        ncol <= 0; nrun <= 0; line <= 0; r_v <= 0; cut <= 0; w_req <= 0; pend_v <= 0;
    end else if (pend_v) begin
        // a word to write first
        if (!w_req) begin w_addr <= pend_a; w_data <= pend_w; w_req <= 1'b1; pend_v <= 1'b0; end
    end else begin
        case (st)
        S_IDLE: if (f_n != 0) st <= S_GET;                                   // (f_q is f_rp's word from the next clock)
        S_GET: begin
            px <= f_q; f_rp <= f_rp + 9'd1;
            if (f_q[15]) st <= S_END;                                        // the picture's end
            else begin
                if (f_q[17] && line < 8'd224) begin                          // a line's start: its table word
                    pend_a <= base + 18'h200 + line; pend_w <= 16'h100 + nrun; pend_v <= 1'b1;
                end
                ht_a <= chash(f_q[14:0]); st <= S_LOOK;
            end
        end
        S_LOOK: st <= S_CMP;                                                 // the table's word comes
        S_CMP: begin
            if (ht_q[23] && ht_q[22:8] == px[14:0]) begin num <= ht_q[7:0]; st <= S_NUM; end
            else if (ht_q[23]) begin ht_a <= ht_a + 9'd1; st <= S_LOOK; end   // taken by another colour: on
            else begin                                                       // new: the next number
                if (ncol != 8'hFF) begin
                    ht_we <= 1'b1; ht_wa <= ht_a; ht_d <= {1'b1, px[14:0], ncol + 8'd1};
                    num <= ncol + 8'd1; ncol <= ncol + 8'd1;
                    pend_a <= base + {10'd0, ncol + 8'd1}; pend_w <= {1'b0, px[14:0]}; pend_v <= 1'b1;
                end else num <= 8'hFF;
                st <= S_NUM;
            end
        end
        S_NUM: begin
            // the pixel on the run, or the run out and a new one
            if (r_v && r_num == num && r_len != 9'd256) begin
                r_len <= r_len + 9'd1;
            end else begin
                if (r_v) begin
                    if (nrun < RUN_CAP) begin pend_a <= base + 18'h300 + nrun; pend_w <= {r_len[7:0] - 8'd1, r_num}; pend_v <= 1'b1; nrun <= nrun + 16'd1; end
                    else cut <= 1'b1;
                end
                r_v <= 1'b1; r_num <= num; r_len <= 9'd1;
            end
            st <= px[16] ? S_FLUSH : S_IDLE;
        end
        S_FLUSH: begin                                                       // the line's last run
            if (nrun < RUN_CAP) begin pend_a <= base + 18'h300 + nrun; pend_w <= {r_len[7:0] - 8'd1, r_num}; pend_v <= 1'b1; nrun <= nrun + 16'd1; end
            else cut <= 1'b1;
            r_v <= 1'b0; line <= line + 8'd1;
            st <= S_IDLE;
        end
        S_END: begin info_i <= 0; st <= S_INFO; end
        S_INFO: begin
            case (info_i)
            2'd0: begin pend_a <= base + 18'h100; pend_w <= nrun; end
            2'd1: begin pend_a <= base + 18'h101; pend_w <= {8'd0, ncol}; end
            2'd2: begin pend_a <= base + 18'h102; pend_w <= frames; end
            default: begin pend_a <= base + 18'h103; pend_w <= {15'd0, cut | (line != 8'd224)}; end
            endcase
            pend_v <= 1'b1; info_i <= info_i + 2'd1;
            if (info_i == 2'd3) begin st <= S_PAL; end
        end
        S_PAL: if (!w_req) begin
            // the last word is out: the picture is the front; the next buffer neither the front nor locked
            front <= wbuf; front_frame <= frames; frames <= frames + 16'd1;
            if (wbuf != 2'd0 && lock != 2'd0) wbuf <= 2'd0;
            else if (wbuf != 2'd1 && lock != 2'd1) wbuf <= 2'd1;
            else wbuf <= 2'd2;
            ht_a <= 0; st <= S_CLR;
        end
        S_CLR: begin                                                         // the table cleared, then the next picture
            ht_we <= 1'b1; ht_wa <= ht_a; ht_d <= 24'd0;
            if (ht_a == 9'h1FF) begin st <= S_IDLE; ncol <= 0; nrun <= 0; line <= 0; r_v <= 0; cut <= 0; end
            ht_a <= ht_a + 9'd1;
        end
        default: st <= S_IDLE;
        endcase
    end
end
endmodule
