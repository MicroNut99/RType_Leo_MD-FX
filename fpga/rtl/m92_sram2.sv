// R-Type Leo MD-FX, core 0x02xx (docs/32): the M92 core's RAMs in the EverDrive PRO's SRAM, every access with margin
// on the console's pins whatever the fit's routing.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz, 25 ns).
//
// Why (docs/32): fits 10b-19 gave the SRAM one access a clock - the read's data taken 25 ns after the address left its
// flip-flop, where the fits' own pin reports have 28-32 ns (address out + the chip's 10 ns + the data's setup), and the
// write enable, the byte enables and the address all changing on the same edge (the chip writes for as long as WE is
// low: a word could land at an address the pins pass through). Whether a build worked was a matter of its routing.
// Here:
//   a read   is 2 clocks on the pins (50 ns): the address out, the data taken at the end of the second clock -
//            ~28 ns needed, ~22 ns to spare;
//   a write  is 3 clocks: the address and the data out with the chip deselected (OE and WE off), WE (with CE and the
//            byte enables, krikzz's top.sv makes them from the same signals) low for the whole second clock, off again
//            in the third; the address and the data change only after that - ~20 ns before WE falls, ~18 ns after it
//            rises, a 25 ns pulse less the enables' skew (~4 ns).
// No port waits on a deadline it might miss: GA23's video RAM has a fixed place in every pixel (its reads come every 6
// clocks, from ce_pix); the CPU and GA21 are held (their clock enables, cpu_ready / buf_ready, as MiSTer's core holds
// the CPU for its ROM) until their word is there; the picture writer (a FIFO) and the console (the window) wait.
//
// The pixel's 6 clocks (ph 0 = the clock after ce_pix, when GA23's new video address stands):
//   ph 1-2       GA23's read (taken at the end of ph 2: GA23 uses it at its next ce_pix, the end of ph 5), or
//   ph 1-3       GA23's write (the CPU's word through GA23's cycle 6)
//   from ph 3/4  the others, an access only if it ends by ph 0: two reads (3-4, 5-0), or one write (3-5 or 4-0)
//
//   CPU0/CPU1  the V33's work RAM, 32 K words                SRAM words 0x00000-0x07FFF
//   VRAM       GA23's video RAM, 32 K words                  SRAM words 0x08000-0x0FFFF
//   BUFRAM     GA21's sprite / palette buffer, 8 K words     SRAM words 0x10000-0x11FFF
//   then the picture writer's buffers (m92_writer.sv), the console's reads (m92_window.sv)
module m92_sram2 (
    input clk,
    input reset,
    input ce_pix,                        // GA23's clock enable: its video address changes at the end of this clock

    // the V33 (cpu_rd: a read of the work RAM in progress, cpu_we: its write's byte enables)
    input [14:0] cpu_addr, input cpu_rd, input [1:0] cpu_we, input [15:0] cpu_din, output reg [15:0] cpu_q,
    output cpu_ready,                    // 0: hold the CPU (its word is not in cpu_q yet, or its last write not done)
    // GA23
    input [14:0] vram_addr, input vram_we, input [15:0] vram_din, output reg [15:0] vram_q,
    // GA21's buffer: buf_live while GA21 copies or the CPU is at the buffer; buf_we a write
    input [12:0] buf_addr, input buf_live, input buf_we, input [15:0] buf_din, output reg [15:0] buf_q,
    output buf_ready,                    // 0: hold GA21 (and the CPU at the buffer) - buf_q is not for buf_addr yet

    input [17:0] w_addr, input [15:0] w_data, input w_req, output w_ack, input [1:0] w_be,   // w_ack: taken this clock
    input [17:0] c_addr, input c_req, output reg [15:0] c_data, output reg c_ack,

    // the pins (through map_m92 and krikzz's top.sv: CE = OE | WE, LB / UB = OE | the byte's WE)
    output reg [17:0] sram_a,
    output reg [15:0] sram_dq_o,
    output reg sram_oe,                  // the chip's OE (and with it CE and both byte enables)
    output reg sram_we_n,
    output reg [1:0] sram_be_n,          // {UB, LB}, with sram_we_n
    input [15:0] sram_dq_i,

    output reg [31:0] st_n [5] /*verilator public*/,        // accesses: cpu, vram, buf, writer, console
    output reg [31:0] st_hold [2] /*verilator public*/,     // clocks the CPU / GA21 were held
    output reg [7:0] st_hmax [2] /*verilator public*/,      // the longest hold
    output reg [31:0] st_wfull /*verilator public*/         // clocks the writer's word waited
);

// ---- the pixel's phase
reg [2:0] ph;
always_ff @(posedge clk) ph <= ce_pix ? 3'd0 : (ph == 3'd5 ? 3'd0 : ph + 3'd1);

// ---- the requests
// the CPU: one access at a time; a read is wanted while cpu_rd and cpu_q is not for cpu_addr; a write once per bus
// cycle (cpu_we held through it: taken once, again only after it falls or the address changes)
reg [14:0] q_a; reg q_ok;                // cpu_q holds the word at q_a
reg cw_done; reg [14:0] cw_a; reg [15:0] cw_d; reg [1:0] cw_be;   // the last write taken (address, data, enables)
reg cw_pend; reg [14:0] cw_pa; reg [15:0] cw_pd; reg [1:0] cw_pbe;   // a write taken, not yet in the SRAM
wire c_rd_want = cpu_rd && !(q_ok && q_a == cpu_addr);
// (the CPU's data can still change while its strobe is down: a write is new whenever what it writes changes; a
// change while it waits in the buffer replaces it there)
wire c_wr_new = (|cpu_we) && !(cw_done && cw_a == cpu_addr && cw_d == cpu_din && cw_be == cpu_we);
wire c_wr_merge = c_wr_new && cw_pend && cw_pa == cpu_addr;
wire c_acc = c_wr_new && (!cw_pend || c_wr_merge);    // a CPU write taken this clock
reg c_rd_issued;                         // the CPU's read is on the pins
reg c_drop, b_drop;                      // ... a write to its word came meanwhile: its data is old, not taken
// buffer
reg [12:0] bq_a; reg bq_ok;
reg bw_done; reg [12:0] bw_a; reg [15:0] bw_d;
reg bw_pend; reg [12:0] bw_pa; reg [15:0] bw_pd;
wire b_rd_want = buf_live && !buf_we && !(bq_ok && bq_a == buf_addr);
wire b_wr_new = buf_we && !(bw_done && bw_a == buf_addr && bw_d == buf_din);
wire b_wr_merge = b_wr_new && bw_pend && bw_pa == buf_addr;
wire b_acc = b_wr_new && (!bw_pend || b_wr_merge);    // a buffer write taken this clock
reg b_rd_issued;
// the console's read taken (c_req stays up until c_ack)
reg con_busy;

assign cpu_ready = !(c_rd_want || c_rd_issued) && !(c_wr_new && cw_pend && !c_wr_merge) && !(cpu_rd && cw_pend);
assign buf_ready = !(b_rd_want || b_rd_issued) && !(b_wr_new && bw_pend && !b_wr_merge) && !(buf_live && !buf_we && bw_pend);

// ---- the access on the pins
localparam [2:0] K_NONE = 0, K_CPU = 1, K_VRAM = 2, K_BUF = 3, K_W = 4, K_CON = 5;
reg [2:0] kind;                          // the access on the pins this clock (K_NONE: none)
reg rd;                                  // ... a read
reg [1:0] left;                          // ... its clocks on the pins after this one
// an access issued at the end of this clock has the pins from the next (phase nph): it must end by ph 0
wire [2:0] nph = (ph == 3'd5) ? 3'd0 : ph + 3'd1;
wire fit_rd = (nph == 3'd3) || (nph == 3'd4) || (nph == 3'd5);   // 3-4, 4-5, 5-0
wire fit_wr = (nph == 3'd3) || (nph == 3'd4);                    // 3-5, 4-0
wire done = (left == 2'd0);              // the pins are free at the end of this clock
reg [2:0] nk; reg nrd;
assign w_ack = !reset && done && (nk == 3'd4);   // the writer's word goes on the pins at the end of this clock

// the next access, chosen this clock (GA23's at ph 0: its address and write stand in the clock after ce_pix)
always_comb begin
    nk = K_NONE; nrd = 1'b0;
    if (ph == 3'd0) begin nk = K_VRAM; nrd = !vram_we; end
    else if (fit_rd && c_req && !con_busy) begin nk = K_CON; nrd = 1'b1; end
    else if (fit_wr && cw_pend) begin nk = K_CPU; nrd = 1'b0; end
    else if (fit_rd && c_rd_want && !c_rd_issued && !cw_pend) begin nk = K_CPU; nrd = 1'b1; end
    else if (fit_wr && bw_pend) begin nk = K_BUF; nrd = 1'b0; end
    else if (fit_rd && b_rd_want && !b_rd_issued && !bw_pend) begin nk = K_BUF; nrd = 1'b1; end
    else if (fit_wr && w_req) begin nk = K_W; nrd = 1'b0; end
end

integer i;
always_ff @(posedge clk) begin
    if (reset) begin
        sram_oe <= 1'b1; sram_we_n <= 1'b1; sram_be_n <= 2'b00; sram_a <= 18'd0; sram_dq_o <= 16'd0;
        kind <= K_NONE; left <= 2'd0; rd <= 1'b0;
        q_ok <= 1'b0; q_a <= 15'd0; c_drop <= 1'b0; b_drop <= 1'b0; cw_done <= 1'b0; cw_pend <= 1'b0; c_rd_issued <= 1'b0;
        bq_ok <= 1'b0; bq_a <= 13'd0; bw_done <= 1'b0; bw_pend <= 1'b0; b_rd_issued <= 1'b0;
        con_busy <= 1'b0; c_ack <= 1'b0;
        for (i = 0; i < 5; i = i + 1) st_n[i] <= 0;
        st_hold[0] <= 0; st_hold[1] <= 0; st_hmax[0] <= 0; st_hmax[1] <= 0; st_wfull <= 0;
    end else begin
        c_ack <= 1'b0;
        if (!cpu_ready) st_hold[0] <= st_hold[0] + 1;
        if (!buf_ready) st_hold[1] <= st_hold[1] + 1;
        if (w_req) st_wfull <= st_wfull + 1;

        // the CPU's write into its one-word buffer (the CPU goes on; its next access waits for the buffer)
        if (c_acc) begin
            cw_pend <= 1'b1; cw_pa <= cpu_addr; cw_pbe <= cpu_we | (c_wr_merge ? cw_pbe : 2'b00);
            // (merged with a waiting write to the same word: each byte the newer write's if it has it, else the older's)
            cw_pd[7:0] <= (cpu_we[0] || !c_wr_merge) ? cpu_din[7:0] : cw_pd[7:0];
            cw_pd[15:8] <= (cpu_we[1] || !c_wr_merge) ? cpu_din[15:8] : cw_pd[15:8];
            cw_done <= 1'b1; cw_a <= cpu_addr; cw_d <= cpu_din; cw_be <= cpu_we;
            if (q_ok && q_a == cpu_addr) begin            // cpu_q follows the write, as the block RAM's q did
                if (cpu_we[0]) cpu_q[7:0] <= cpu_din[7:0];
                if (cpu_we[1]) cpu_q[15:8] <= cpu_din[15:8];
            end
            if (c_rd_issued && q_a == cpu_addr) c_drop <= 1'b1;
        end else if (!(|cpu_we)) cw_done <= 1'b0;
        if (b_acc) begin
            bw_pend <= 1'b1; bw_pa <= buf_addr; bw_pd <= buf_din; bw_done <= 1'b1; bw_a <= buf_addr; bw_d <= buf_din;
            // (GA21 asks the buffer for the word before the CPU's data strobe: a read of it may be on the pins - its
            // data is old and dropped; buf_q is the written word, whole, now)
            buf_q <= buf_din; bq_a <= buf_addr; bq_ok <= 1'b1;
            if (b_rd_issued) b_drop <= 1'b1;
        end else if (!buf_we) bw_done <= 1'b0;
        if (!c_req) con_busy <= 1'b0;

        if (!done) begin
            // the access goes on: a write's WE low in its second clock only
            left <= left - 2'd1;
            if (!rd) sram_we_n <= (left == 2'd2) ? 1'b0 : 1'b1;
        end else begin
            // the access ends here: a read's data is taken at this edge (its address has stood two clocks)
            if (rd) case (kind)
                K_CPU:  begin   // (a write to its word taken now or while it ran: the data is old - read again)
                    if (!c_drop && !(c_acc && cpu_addr == q_a)) cpu_q <= sram_dq_i;
                    q_ok <= !c_drop && !(c_acc && cpu_addr == q_a); c_rd_issued <= 1'b0; c_drop <= 1'b0; end
                K_VRAM: vram_q <= sram_dq_i;
                K_BUF:  begin if (!b_drop && !b_acc) begin buf_q <= sram_dq_i; bq_ok <= 1'b1; end b_rd_issued <= 1'b0; b_drop <= 1'b0; end
                K_CON:  begin c_data <= sram_dq_i; c_ack <= 1'b1; end
                default: ;
            endcase
            // ... and the next one starts (its address out; a write: the chip deselected, its data out)
            kind <= nk; rd <= nrd; sram_we_n <= 1'b1;
            left <= (nk == K_NONE) ? 2'd0 : (nrd ? 2'd1 : 2'd2);
            sram_oe <= (nk == K_NONE) || nrd;
            case (nk)
            K_VRAM: begin
                sram_a <= {3'b001, vram_addr}; sram_be_n <= 2'b00; sram_dq_o <= vram_din;
                if (vram_we) vram_q <= vram_din;
                st_n[1] <= st_n[1] + 1;
            end
            K_CON: begin sram_a <= c_addr; sram_be_n <= 2'b00; con_busy <= 1'b1; st_n[4] <= st_n[4] + 1; end
            K_CPU: begin
                if (nrd) begin sram_a <= {3'b000, cpu_addr}; sram_be_n <= 2'b00; c_rd_issued <= 1'b1; q_a <= cpu_addr; q_ok <= 1'b0; end
                else begin sram_a <= {3'b000, cw_pa}; sram_be_n <= ~cw_pbe; sram_dq_o <= cw_pd; cw_pend <= c_wr_merge; end   // (its word changed this clock: written again)
                st_n[0] <= st_n[0] + 1;
            end
            K_BUF: begin
                if (nrd) begin sram_a <= {5'b01000, buf_addr}; sram_be_n <= 2'b00; b_rd_issued <= 1'b1; bq_a <= buf_addr; bq_ok <= 1'b0; end
                else begin sram_a <= {5'b01000, bw_pa}; sram_be_n <= 2'b00; sram_dq_o <= bw_pd; bw_pend <= b_wr_merge; end
                st_n[2] <= st_n[2] + 1;
            end
            K_W: begin
                sram_a <= w_addr; sram_be_n <= ~w_be; sram_dq_o <= w_data;
                if (w_addr[17:15] == 3'd0) q_ok <= 1'b0;          // a poke into the CPU's RAM: its word read again
                if (w_addr[17:13] == 5'b01000) bq_ok <= 1'b0;
                st_n[3] <= st_n[3] + 1;
            end
            default: sram_be_n <= 2'b00;
            endcase
        end
    end
end
endmodule
