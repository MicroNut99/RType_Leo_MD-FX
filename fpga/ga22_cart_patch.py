#!/usr/bin/env python3
"""ga22_cart_patch.py <MiSTer M92 core>/rtl/ga22.sv > ga22_cart.sv
MiSTer's GA22 (GPL-2.0, Martin Donlon) with the cart's sprite fetch. The MiSTer core reads a sprite column's 64 bits
in a fixed slot (4 clocks of 13.33 MHz, 225 ns) from SDRAM; the cart's PSRAM needs longer (two 16-bit reads a chip).
So the slot machine (the always block that walks the sprite list) is replaced: a scanner walks the same list, the
same slots per line (212, as the core's count reaches between two hpulses), works out the same columns with the same
arithmetic, and hands each visible one to a fetcher that asks the ROM, waits for the data, and writes the line buffer
- in the list's order, as the core does. The line buffer, the scan-out, V and the ports are the core's. A line whose
columns are not all drawn by the next hpulse loses the rest (counted: st_drop). Everything else in the file is MiSTer's.
(docs/11, fit 10) A column cache in front of the fetcher: direct-mapped, 256 columns of 64 bits (3 M9K), the index the
column address's bits 10-3, the tag its bits 24-11 and a valid bit; filled from the PSRAM's answers (the ROM never
changes), cleared at reset. A hit is 3 clocks, a miss 2 more than before. And a fetch a new line cut off while its
PSRAM read was out is waited for before the next is asked (m92_psram.sv starts a channel's request again on a new one
while a chip may still be reading the old one's word: one wrong column on a line that was dropping anyway before - in
the cache it would stay). --nocache: no hits (the cache never answers), the rest as above."""
import sys
nocache = '--nocache' in sys.argv
s = open([a for a in sys.argv[1:] if not a.startswith('--')][0]).read()
a = s.index('reg data_rdy;')
b = s.rindex('endmodule')
new = r'''// ---- (cart) the sprite list walked by a scanner, the columns fetched in order (ga22_cart_patch.py)
reg data_rdy;
always_ff @(posedge clk_ram) begin
    if (sdr_req)
        data_rdy <= 0;
    else if (sdr_rdy)
        data_rdy <= 1;
end

reg [8:0] V;
wire [8:0] VE = V ^ {9{NL}};

localparam [7:0] SLOTS = 8'd212;      // the slots the core's count walks in a line (848 clocks of 13.33 MHz)

reg [31:0] st_cols /*verilator public*/;    // columns drawn
reg [31:0] st_drop /*verilator public*/;    // columns a line had no time for
reg [15:0] st_wmax /*verilator public*/;    // the longest fetch, clocks

// the scanner: entries, spans, slots
reg [1:0] sc_st;            // 0 address the entry, 1 wait, 2 take it, 3 its spans
reg [7:0] sc_slot;          // slots used this line
reg [3:0] sc_span;
reg sc_done;
// one column handed over: valid, the ROM address and what the line buffer needs
reg q_v; reg [24:0] q_addr; reg [9:0] q_x; reg q_flip; reg [6:0] q_color; reg q_pri;
// the fetcher
reg f_busy, f_wait; reg [24:0] f_addr; reg [9:0] f_x; reg f_flip; reg [6:0] f_color; reg f_pri; reg [15:0] f_t;
reg [3:0] lb_cnt;
reg w_v; reg [63:0] w_bits; reg [9:0] w_x; reg w_flip; reg [6:0] w_color; reg w_pri;   // the column waiting for the line buffer

// (docs/11) the column cache: its RAMs (read address registered: block RAM), the fetcher's look-up and the drain
// one RAM, {valid, the column address's bits 24-11, the 64 bits}: fit 10's first try had the tags in a RAM of their own,
// which Quartus made of 3,840 flip-flops (148 %); 256 x 79 in one block, ramstyle M9K (3 M9K)
(* ramstyle = "M9K" *) reg [78:0] c_mem [0:255];
reg [7:0] c_ra, c_wa; reg c_we; reg [14:0] c_wt; reg [63:0] c_wd;
reg [78:0] c_q;
always @(posedge clk) begin
    if (c_we) c_mem[c_wa] <= {c_wt, c_wd};
end
always @(posedge clk) begin
    c_q <= c_mem[c_ra];
end
wire [14:0] c_tq = c_q[78:64];
wire [63:0] c_dq = c_q[63:0];
reg [8:0] c_clr;                // 256 .. 1: clearing the tags after a reset (every look a miss meanwhile)
reg [1:0] f_look;               // 1: the RAMs read this edge, 2: the tag is in
reg f_miss, f_drain;            // a PSRAM read out for this fetch / one a new line cut off, waited for
reg [31:0] st_hits /*verilator public*/;   // columns from the cache
reg [31:0] st_short /*verilator public*/;  // lines that ended before all their columns were drawn (scanned or not)
assign dg_cols = st_cols[15:0]; assign dg_hits = st_hits[15:0]; assign dg_short = st_short[15:0];   // (fit 10: the window's registers 10-12)
wire c_hit = __HIT__;


always_ff @(posedge clk) begin
    reg [3:0] span;
    reg [15:0] code;
    reg [8:0] height_px;
    reg [3:0] width;
    reg [8:0] rel_y;
    reg [8:0] row_y;
    reg [3:0] sc_end_v;

    sdr_req <= 0;
    sdr_refresh <= 0;
    linebuf_write <= 0;
    if (lb_cnt != 0) lb_cnt <= lb_cnt - 4'd1;

    if (reset) begin
        V <= 9'd0;
        sc_st <= 2'd0; sc_slot <= 8'd0; sc_done <= 1'b1; q_v <= 1'b0; f_busy <= 1'b0; f_wait <= 1'b0; lb_cnt <= 4'd0; w_v <= 1'b0;
        st_cols <= 0; st_drop <= 0; st_wmax <= 0;
        c_clr <= 9'd256; c_we <= 1'b0; f_look <= 2'd0; f_miss <= 1'b0; f_drain <= 1'b0; st_hits <= 0; st_short <= 0;
    end else begin
        c_we <= 1'b0;
        if (c_clr != 9'd0) begin c_we <= 1'b1; c_wa <= c_clr[7:0] - 8'd1; c_wt <= 15'd0; c_clr <= c_clr - 9'd1; end
        // the scan-out, as the core
        if (ce_pix) begin
            color <= scan_out[11:0];
            scan_pos <= scan_pos + 10'd1;
        end
        if (ce && ce_pix && hpulse) begin
            V <= V + 9'd1;
            scan_pos <= 10'd44;
            scan_toggle <= ~scan_toggle;
            // a new line: what the last one had not drawn is dropped
            st_drop <= st_drop + (q_v ? 1 : 0) + (f_busy ? 1 : 0) + (w_v ? 1 : 0);
            if (!sc_done || q_v || f_busy || w_v) st_short <= st_short + 1;   // (docs/11: st_drop missed the slots not scanned)
            q_v <= 1'b0; f_busy <= 1'b0; f_wait <= 1'b0; w_v <= 1'b0;
            if (f_busy && f_miss) f_drain <= 1'b1;    // (its answer still comes: waited for before the next ask)
            f_look <= 2'd0; f_miss <= 1'b0;
            sc_st <= 2'd0; sc_slot <= 8'd0; sc_span <= 4'd0; sc_done <= 1'b0;
            count <= 10'd0;
        end else begin
            if (vpulse) V <= 9'd126;

            // the scanner: count addresses the object RAM (GA21 makes it {high, count}); q64 follows a clock later
            if (!sc_done) begin
                case (sc_st)
                2'd0: begin count <= {sc_slot, 2'b00}; sc_st <= 2'd1; end
                2'd1: sc_st <= 2'd2;
                2'd2: begin obj_data <= obj_in; sc_span <= 4'd0; sc_st <= 2'd3; end
                2'd3: if (!q_v) begin
                    // one span (slot) of the entry, the core's arithmetic
                    sc_end_v = ( 4'd1 << obj_width ) - 1;
                    height_px = 9'd16 << obj_height;
                    width = 4'd1 << obj_width;
                    rel_y = VE + obj_org_y + ( 9'd16 << obj_height );
                    row_y = obj_flipy ? (height_px - rel_y - 9'd1) : rel_y;
                    if (rel_y < height_px) begin
                        code = obj_code + row_y[8:4] + ( ( obj_flipx ? ( width - sc_span - 16'd1 ) : sc_span ) * 16'd8 );
                        q_addr <= REGION_SPRITE.base_addr[24:0] + { code[15:0], row_y[3:0], 3'b000 };
                        q_x <= obj_org_x + ( 10'd16 * sc_span );
                        q_flip <= obj_flipx; q_color <= obj_color; q_pri <= obj_pri;
                        q_v <= 1'b1;
                    end
                    if (sc_slot + 8'd1 >= SLOTS) sc_done <= 1'b1;
                    sc_slot <= sc_slot + 8'd1;
                    if (sc_span == sc_end_v) sc_st <= 2'd0;
                    else sc_span <= sc_span + 4'd1;
                end
                endcase
            end

            // the fetcher: one column at a time, the next asked for as soon as the last one's data is in; the
            // line buffer takes 8 clocks a column, from a holding stage (w_*) so the two overlap
            if (w_v && lb_cnt == 0) begin
                linebuf_flip <= w_flip; linebuf_color <= w_color; linebuf_prio <= w_pri; linebuf_x <= w_x;
                lb_bits <= w_bits; linebuf_write <= 1'b1; lb_cnt <= 4'd9; w_v <= 1'b0;
                st_cols <= st_cols + 1;
            end
            if (f_drain) begin
                if (data_rdy) f_drain <= 1'b0;          // the cut-off read's answer is in: the PSRAM channel is free
            end else if (!f_busy && q_v) begin
                f_busy <= 1'b1; f_wait <= 1'b0; q_v <= 1'b0;
                f_addr <= q_addr; f_x <= q_x; f_flip <= q_flip; f_color <= q_color; f_pri <= q_pri;
                c_ra <= q_addr[10:3]; f_look <= 2'd1; f_miss <= 1'b0; f_t <= 16'd0;
            end else if (f_busy && f_look != 2'd0) begin
                f_t <= f_t + 16'd1;
                if (f_look == 2'd1) f_look <= 2'd2;     // the RAMs take c_ra at this edge
                else if (c_hit) begin
                    if (!w_v || lb_cnt == 0) begin
                        w_bits <= c_dq; w_x <= f_x; w_flip <= f_flip; w_color <= f_color; w_pri <= f_pri; w_v <= 1'b1;
                        f_busy <= 1'b0; f_look <= 2'd0; st_hits <= st_hits + 1;
                    end
                end else begin                          // a miss: the PSRAM, as before
                    f_look <= 2'd0; f_miss <= 1'b1;
                    sdr_addr <= f_addr; sdr_req <= 1'b1;
                end
            end else if (f_busy) begin
                f_t <= f_t + 16'd1;
                if (!f_wait) f_wait <= 1'b1;            // data_rdy clears with the request: look from the next clock
                else if (data_rdy && (!w_v || lb_cnt == 0)) begin
                    w_bits <= sdr_data; w_x <= f_x; w_flip <= f_flip; w_color <= f_color; w_pri <= f_pri; w_v <= 1'b1;
                    f_busy <= 1'b0; f_miss <= 1'b0;
                    if (c_clr == 9'd0) begin c_we <= 1'b1; c_wa <= f_addr[10:3]; c_wt <= {1'b1, f_addr[24:11]}; c_wd <= sdr_data; end
                    if (f_t > st_wmax) st_wmax <= f_t;
                end
            end
        end
    end
end

'''
new = new.replace('__HIT__', "1'b0" if nocache else "c_clr == 9'd0 && c_tq == {1'b1, f_addr[24:11]}")
s = s[:a] + new + s[b:]
old_ports = "    input dbg_solid_sprites\n);"
if s.count(old_ports) != 1: raise SystemExit("ga22_cart_patch: the port list's end not found")
s = s.replace(old_ports, "    input dbg_solid_sprites,\n\n    // (cart, fit 10) the fetcher's counts for the window's registers 10-12\n    output [15:0] dg_cols, output [15:0] dg_hits, output [15:0] dg_short\n);")
old_lb = ".bitplanes(dbg_solid_sprites ? 64'hffff_ffff_ffff_ffff : sdr_data),"
if s.count(old_lb) != 1: raise SystemExit("ga22_cart_patch: the line buffer's bitplanes not found")
s = s.replace(old_lb, ".bitplanes(dbg_solid_sprites ? 64'hffff_ffff_ffff_ffff : lb_bits),   // (cart) the fetched column, held")
old_inst = "double_linebuf line_buffer("
if s.count(old_inst) != 1: raise SystemExit("ga22_cart_patch: the line buffer not found")
s = s.replace(old_inst, "reg [63:0] lb_bits;   // (cart) the line buffer's bits, from the fetcher's holding stage\n\n" + old_inst)
# the slot machine's own registers are gone; obj_data stays (declared above the block)
sys.stdout.write("// GENERATED by R-Type Leo MD-FX fpga/ga22_cart_patch.py from MiSTer's rtl/ga22.sv (GPL-2.0); see that script\n" + s)
