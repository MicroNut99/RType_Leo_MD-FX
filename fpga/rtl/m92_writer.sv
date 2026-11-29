// R-Type Leo MD-FX: the picture writer - the M92 core's picture as the 32X wants it, in the cart's SRAM.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz).
//
// Each picture's 224 lines from `top` (of the core's 240 visible; fit 9, docs/09: the load port's word 2 - R-Type Leo's
// score is on its last lines, Gun Force II's on its first), 320 pixels each (the core's 319 and a black one), as the 32X VDP's run-length mode
// (mode 3: a word a run, its length - 1 in the high byte, its colour's number in the low): Mega Man X CD32X's fit 9
// format, at 320 pixels wide. Each picture's colours numbered 1-255 in the order met (0 stays black), from a 512-entry
// hash table (block RAM: valid, BGR555, number), cleared after each picture. A picture with more than 255 colours (the
// title's logo has ~1,100) is flagged and the next pictures use a fixed palette (3 bits of red and green, 2 of blue:
// the colour's own bits, no table) until one of them would have fitted again (tried every 32nd picture).
// MAME over a whole game (docs/06): at most 216 colours a picture in play, at most 36,211 runs.
// PACKED (docs/07): a picture whose runs were 35,840 or more (Gun Force II: 38,000-47,000 in play, past RUN_CAP) makes the
// next ones the 32X's packed mode instead - 8 bits a pixel, 160 words a line, 35,840 words whatever is in it - until a
// picture's runs (still counted) fall under PK_OFF. Info word 0 is then 35,840 and bit 2 of the flags is set.
//
// A picture's buffer (SRAM words, from its base): + 0x000 the palette (256 BGR555 words, the 32X's CRAM order),
// + 0x100 the info (0 the run words n, 1 the colours used, 2 the picture's frame number, 3 bit 0: cut - past RUN_CAP,
// a line missing, pixels lost or more than 255 colours: show the last good one -, bit 1: the fixed palette, bit 2: packed),
// + 0x200 what the 32X copies into its frame buffer as it is (0x100 + n words): the line table (line y's word = 0x100 +
// the run words before it; 224 lines) and from + 0x300 the runs - or, packed, line y's word = 0x100 + y x 160 and from
// + 0x300 the lines' bytes (two pixels a word, the left one high).
// Three buffers. A finished picture becomes the front (front, front_frame); the next goes to the buffer that is neither
// the front nor the one the console has locked (lock: 3 none).
module m92_writer #(
    parameter [17:0] BASE0 = 18'h12000,            // the buffers (after the core's RAMs: words 0x00000-0x11FFF)
    parameter [17:0] BASE1 = 18'h1C400,
    parameter [17:0] BASE2 = 18'h26800,
    parameter [15:0] RUN_CAP = 16'd40960,          // run words a picture at most (the buffers are 0xA400 words apart)
    parameter [15:0] PK_ON = 16'd35840,            // runs this many or more: the next picture packed (its size)
    parameter [15:0] PK_OFF = 16'd30000            // a packed picture's runs (counted) under this: the next one as runs
) (
    input clk,
    input reset,
    input [7:0] top,                               // the first of the 240 visible lines kept (0-16)

    input ce_pix,
    input [14:0] rgb,
    input hblank,
    input vblank,

    // SRAM writes (to m92_sram's writer port): one held until taken
    output reg [17:0] w_addr,
    output reg [15:0] w_data,
    output reg w_req,
    input w_ack,                                   // the word taken this clock

    input [1:0] lock,
    output reg [1:0] front,
    output reg [15:0] front_frame,
    output reg [15:0] frames,
    output reg [7:0] lost                          // pixels the writer had no room for (stops at 255)
);

// ---- the pixels of the kept lines, into a FIFO: {line start, line end, picture end, BGR555}
reg [8:0] x; reg [8:0] y; reg phb, pvb; reg in_line;
wire keep = (y >= {1'b0, top}) && (y < {1'b0, top} + 9'd224);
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
            if (keep && x < 9'd319) begin f_in <= {x == 0, 1'b0, 1'b0, rgb}; f_put <= 1'b1; end
            x <= x + 9'd1;
        end
        // the line's end: its 320th pixel (the core shows 319 between its blanks: hcnt 104-422), black
        if (hblank && !phb && !vblank && keep) begin f_in <= {3'b010, 15'd0}; f_put <= 1'b1; end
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

// ---- the words for the SRAM: a 4-entry queue, one word a clock out when the SRAM has a free clock (w_ack)
reg [33:0] wq [4]; reg [1:0] wq_r, wq_w; reg [2:0] wq_n;
wire wq_full = wq_n >= 3'd3;                       // (room kept for the clock a push decided on)
always_comb begin w_req = wq_n != 0; {w_addr, w_data} = wq[wq_r]; end
reg q_push; reg [33:0] q_in;
always_ff @(posedge clk) begin
    if (reset) begin wq_r <= 0; wq_w <= 0; wq_n <= 0; end
    else begin
        if (q_push) begin wq[wq_w] <= q_in; wq_w <= wq_w + 2'd1; end
        if (w_ack) wq_r <= wq_r + 2'd1;
        wq_n <= wq_n + (q_push ? 3'd1 : 3'd0) - (w_ack ? 3'd1 : 3'd0);
    end
end

// ---- the consumer: a pixel's number, the runs, the SRAM words
reg [1:0] wbuf;
reg [17:0] base;
always_comb case (wbuf) 2'd0: base = BASE0; 2'd1: base = BASE1; default: base = BASE2; endcase

reg [8:0] f_wp_d;                                 // the FIFO's write pointer a clock ago: f_q is right for what it covers
always_ff @(posedge clk) f_wp_d <= f_wp;
wire f_has = (f_wp_d != f_rp);

reg [3:0] st;
localparam S_GET = 4'd0, S_LOOK = 4'd1, S_CMP = 4'd2, S_NUM = 4'd3, S_FLUSH = 4'd4, S_END = 4'd5, S_INFO = 4'd6,
           S_CLR = 4'd7, S_PAL = 4'd8, S_TAB = 4'd9, S_FPAL = 4'd10;
reg [17:0] px;                                    // the pixel being numbered
reg [7:0] num, ncol;                              // its number; the colours so far
reg [14:0] last_c; reg last_v;                    // the last pixel's colour (its number is r_num): a run goes on without the table
reg [7:0] r_num; reg [8:0] r_len; reg r_v;        // the run so far
reg [15:0] nrun;                                  // run words so far
reg [7:0] line;                                   // lines done
reg cut;
reg [1:0] info_i;
reg fixed, over;                                  // this picture in the fixed palette; more than 255 colours met
reg [4:0] fix_n;                                  // pictures since the fixed palette began
reg [8:0] pal_i;                                  // the fixed palette's words, written at the picture's end
reg [7:0] lost_at;                                // lost when the picture began
reg pk;                                           // this picture packed (docs/07)
reg [17:0] pk_lb;                                 // packed: the line's first word (0x300 + line x 160)
reg [7:0] pk_x, pk_hi; reg pk_odd;                // packed: the word in the line, the left pixel's number, the right one next
reg capped;                                       // the runs went past RUN_CAP (runs mode)

always_ff @(posedge clk) begin
    ht_we <= 1'b0;
    q_push <= 1'b0;
    if (reset) begin
        st <= S_CLR; ht_a <= 0; f_rp <= 0; wbuf <= 2'd0; front <= 2'd3; frames <= 0; front_frame <= 0;
        ncol <= 0; nrun <= 0; line <= 0; r_v <= 0; cut <= 0; last_v <= 0; fixed <= 1'b0; over <= 1'b0; fix_n <= 0;
        pk <= 1'b0; pk_lb <= 18'h300; pk_x <= 0; pk_odd <= 0; capped <= 0;
    end else if (!wq_full) begin
        case (st)
        S_GET: if (f_has) begin
            px <= f_q; f_rp <= f_rp + 9'd1;
            if (f_q[15]) st <= S_END;                                        // the picture's end
            else if (f_q[17]) st <= S_TAB;                                   // a line's start: its table word first
            else if (last_v && f_q[14:0] == last_c) begin num <= r_num; st <= S_NUM; end
            else if (fixed) begin num <= {f_q[4:2], f_q[9:7], f_q[14:13]}; st <= S_NUM; end
            else begin ht_a <= chash(f_q[14:0]); st <= S_LOOK; end
        end
        S_TAB: begin
            if (line < 8'd224) begin q_in <= {base + 18'h200 + line, pk ? pk_lb[15:0] - 16'h200 : 16'h100 + nrun}; q_push <= 1'b1; end
            last_v <= 1'b0; ht_a <= chash(px[14:0]);
            if (fixed) begin num <= {px[4:2], px[9:7], px[14:13]}; st <= S_NUM; end else st <= S_LOOK;
        end
        S_LOOK: st <= S_CMP;                                                 // the table's word comes
        S_CMP: begin
            if (ht_q[23] && ht_q[22:8] == px[14:0]) begin num <= ht_q[7:0]; st <= S_NUM; end
            else if (ht_q[23]) begin ht_a <= ht_a + 9'd1; st <= S_LOOK; end   // taken by another colour: on
            else begin                                                       // new: the next number, its palette word
                if (ncol != 8'hFF) begin
                    ht_we <= 1'b1; ht_wa <= ht_a; ht_d <= {1'b1, px[14:0], ncol + 8'd1};
                    num <= ncol + 8'd1; ncol <= ncol + 8'd1;
                    q_in <= {base + {10'd0, ncol + 8'd1}, 1'b0, px[14:0]}; q_push <= 1'b1;
                end else begin num <= 8'hFF; over <= 1'b1; end
                st <= S_NUM;
            end
        end
        S_NUM: begin
            // the pixel on the run, or the run out and a new one
            last_c <= px[14:0]; last_v <= 1'b1;
            if (r_v && r_num == num && r_len != 9'd256) r_len <= r_len + 9'd1;
            else begin
                if (r_v) begin
                    if (pk) begin if (nrun != 16'hFFFF) nrun <= nrun + 16'd1; end         // (packed: the runs only counted)
                    else if (nrun < RUN_CAP) begin q_in <= {base + 18'h300 + nrun, r_len[7:0] - 8'd1, r_num}; q_push <= 1'b1; nrun <= nrun + 16'd1; end
                    else begin cut <= 1'b1; capped <= 1'b1; end
                end
                r_v <= 1'b1; r_num <= num; r_len <= 9'd1;
            end
            if (pk) begin                                                    // packed: a word every two pixels
                if (!pk_odd) pk_hi <= num;
                else if (pk_x < 8'd160) begin q_in <= {base + pk_lb + {10'd0, pk_x}, pk_hi, num}; q_push <= 1'b1; pk_x <= pk_x + 8'd1; end
                pk_odd <= !pk_odd;
            end
            st <= px[16] ? S_FLUSH : S_GET;
        end
        S_FLUSH: begin                                                       // the line's last run
            if (pk) begin if (nrun != 16'hFFFF) nrun <= nrun + 16'd1; end
            else if (nrun < RUN_CAP) begin q_in <= {base + 18'h300 + nrun, r_len[7:0] - 8'd1, r_num}; q_push <= 1'b1; nrun <= nrun + 16'd1; end
            else begin cut <= 1'b1; capped <= 1'b1; end
            pk_x <= 0; pk_odd <= 1'b0; pk_lb <= pk_lb + 18'd160;
            r_v <= 1'b0; last_v <= 1'b0; line <= line + 8'd1;
            st <= S_GET;
        end
        S_END: begin info_i <= 0; pal_i <= 0; st <= fixed ? S_FPAL : S_INFO; end
        S_FPAL: begin                                                        // the fixed palette: number = RRRGGGBB
            q_in <= {base + {10'd0, pal_i[7:0]}, 1'b0, pal_i[1:0], pal_i[1:0], pal_i[1], pal_i[4:2], pal_i[4:3], pal_i[7:5], pal_i[7:6]};
            q_push <= 1'b1; pal_i <= pal_i + 9'd1;
            if (pal_i == 9'd255) st <= S_INFO;
        end
        S_INFO: begin
            case (info_i)
            2'd0: q_in <= {base + 18'h100, pk ? 16'd35840 : nrun};
            2'd1: q_in <= {base + 18'h101, 8'd0, ncol};
            2'd2: q_in <= {base + 18'h102, frames};
            default: q_in <= {base + 18'h103, 13'd0, pk, fixed, cut | over | (line != 8'd224) | (lost != lost_at)};
            endcase
            q_push <= 1'b1; info_i <= info_i + 2'd1;
            if (info_i == 2'd3) st <= S_PAL;
        end
        S_PAL: if (wq_n == 0 && !q_push) begin
            // every word is out: the picture is the front; the next buffer neither the front nor locked
            front <= wbuf; front_frame <= frames; frames <= frames + 16'd1;
            // the fixed palette after a picture with too many colours; the table tried again every 32nd picture
            if (over) begin fixed <= 1'b1; fix_n <= 0; end
            else if (fixed) begin fix_n <= fix_n + 5'd1; if (fix_n == 5'd31) fixed <= 1'b0; end
            // packed or runs for the next picture (docs/07)
            if (!pk && (capped || nrun >= PK_ON)) pk <= 1'b1;
            else if (pk && nrun < PK_OFF) pk <= 1'b0;
            if (wbuf != 2'd0 && lock != 2'd0) wbuf <= 2'd0;
            else if (wbuf != 2'd1 && lock != 2'd1) wbuf <= 2'd1;
            else wbuf <= 2'd2;
            ht_a <= 0; st <= S_CLR;
        end
        S_CLR: begin                                                         // the table cleared, then the next picture
            ht_we <= 1'b1; ht_wa <= ht_a; ht_d <= 24'd0;
            if (ht_a == 9'h1FF) begin st <= S_GET; ncol <= 0; nrun <= 0; line <= 0; r_v <= 0; cut <= 0; last_v <= 0; over <= 1'b0; lost_at <= lost;
                                      pk_lb <= 18'h300; pk_x <= 0; pk_odd <= 1'b0; capped <= 1'b0; end
            ht_a <= ht_a + 9'd1;
        end
        default: st <= S_GET;
        endcase
    end
end
endmodule
