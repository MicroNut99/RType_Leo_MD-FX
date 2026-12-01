// R-Type Leo MD-FX, core 0x02xx (docs/34): the M92 core's RAMs in the EverDrive PRO's SRAM, every access with margin
// on the console's pins whatever the fit's routing.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves). clk = clk_sys (40 MHz, 25 ns).
//
// Why (docs/34): fits 10b-19 gave the SRAM one access a clock - the read's data taken 25 ns after the address left its
// flip-flop, where the fits' own pin reports have 28-32 ns (address out + the chip's 10 ns + the data's setup), and the
// write enable, the byte enables and the address all changing on the same edge (the chip writes for as long as WE is
// low: a word could land at an address the pins pass through). Whether a build worked was a matter of its routing.
// Here:
//   a read   is 2 clocks on the pins (50 ns): the address out, the data taken at the end of the second clock -
//            ~28 ns needed, ~22 ns to spare;
//   a write  is 2 clocks: the address and the data out with the chip deselected (OE and WE off); WE (with CE and the
//            byte enables: krikzz's top.sv makes them from the same signals) from a falling-edge flip-flop, low from the
//            middle of the first clock to the middle of the second; the address and the data change only at the end of
//            the second - 12.5 ns on each side of a 25 ns pulse, where the chip needs 0 and the pins' skew is ~4 ns.
// No port waits on a deadline it might miss: GA23's video RAM has a fixed place in every pixel (its reads come every 6
// clocks, from ce_pix); the CPU and GA21 are held (their clock enables, cpu_ready / buf_ready, as MiSTer's core holds
// the CPU for its ROM) until their word is there; the CPU's writes never hold it (a FIFO); GA21's copy is read ahead.
//
// The pixel's 6 clocks (ph 0 = the clock after ce_pix, when GA23's new video address stands):
//   ph 1-2       GA23's read (taken at the end of ph 2: GA23 uses it at its next ce_pix, the end of ph 5) or write
//   from ph 3/4  the others, an access only if it ends by ph 0: two a pixel (3-4, 5-0)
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
    input [12:0] buf_addr, input buf_live, input buf_we, input [15:0] buf_din, output [15:0] buf_q,
    output buf_ready,                    // 0: hold GA21 (and the CPU at the buffer) - buf_q is not for buf_addr yet

    input [17:0] w_addr, input [15:0] w_data, input w_req, output w_ack, input [1:0] w_be,   // w_ack: taken this clock
    input [17:0] c_addr, input c_req, output reg [15:0] c_data, output reg c_ack,

    // the pins (through map_m92 and krikzz's top.sv: CE = OE | WE, LB / UB = OE | the byte's WE)
    output reg [17:0] sram_a,
    output reg [15:0] sram_dq_o,
    output reg sram_oe,                  // the chip's OE (and with it CE and both byte enables)
    output reg sram_we_n = 1'b1,         // (high from configuration on: no write before the first reset)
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
// The CPU is never held in a write: its strobe's length belongs to the V33's bus cycle, and holding the clock enables
// in the middle of one lost writes (docs/34, the buffer test at frame 262). MiSTer's block RAM is written in every clock
// of the strobe, so what stays is the strobe's last clock: the write is kept in pw (its data followed while it settles)
// and goes into a FIFO when the strobe ends or moves to another word. The CPU and GA21 are held only for reads (as
// MiSTer holds the CPU for its ROM); a read waits only for a write to its own word (the CPU) or to the buffer (GA21).
reg [17:0] f_a [4]; reg [15:0] f_d [4]; reg [1:0] f_be [4];
reg [2:0] f_wp, f_rp;                    // (one more bit than the index: full / empty)
wire [2:0] f_n = f_wp - f_rp;
wire f_empty = (f_n == 3'd0);
wire f_full = (f_n == 3'd4);

// the CPU
reg [14:0] q_a; reg q_ok;                // cpu_q holds the word at q_a
wire c_rd_want = cpu_rd && !(q_ok && q_a == cpu_addr);
reg c_rd_issued;                         // the CPU's read is on the pins
reg b_drop;                              // the buffer's word on the pins is old (a write to the buffer came meanwhile)
// the buffer (buf_live: GA21 copying or the CPU reading it). GA21's copy reads it word after word at 9 MHz (1,024
// palette words, then the sprite list up to 7 times: 4 words an entry, then a jump): read on demand, a word would cost
// it a wait of up to 5 clocks and its copy would run on into the picture (docs/34: the palette late in lines 0-2).
// So the buffer's reads are a stream: up to 4 words from s_base on, read ahead while the port is live; a word outside
// it starts the stream again there. Any write to the buffer empties it.
reg [12:0] s_base; reg [2:0] s_n; reg [1:0] s_head; reg [15:0] s_d [4];
wire [12:0] s_off = buf_addr - s_base;
wire s_hit = (s_off < {10'd0, s_n});
assign buf_q = s_d[s_head + s_off[1:0]];
wire b_rd_want = buf_live && !buf_we && !s_hit;
reg b_rd_issued; reg [12:0] b_fa;        // the stream's read on the pins, and its word
// the console's read taken (c_req stays up until c_ack)
reg con_busy;

// the write in its strobe (one source a clock: the CPU writes either its RAM or the buffer)
wire        p_on = (|cpu_we) || buf_we;
wire [17:0] p_a = (|cpu_we) ? {3'b000, cpu_addr} : {5'b01000, buf_addr};
wire [15:0] p_d = (|cpu_we) ? cpu_din : buf_din;
wire [1:0]  p_be = (|cpu_we) ? cpu_we : 2'b11;
reg pw; reg [17:0] pw_a; reg [15:0] pw_d; reg [1:0] pw_be;
wire pw_push = pw && !(p_on && p_a == pw_a && p_be == pw_be);   // its strobe ended or moved on: into the FIFO
reg f_pop;                               // the FIFO's first entry goes on the pins at the end of this clock
wire f_room = !f_full || f_pop;
wire p_stall = pw_push && !f_room && p_on;   // (the FIFO full and a new write: hold the CPU - never seen, docs/34)
// the CPU's read waits only for a write to its own word (in pw or the FIFO), not for the others
// (a FIFO slot holds a write if its place after f_rp is below f_n)
wire [1:0] f_k0 = 2'd0 - f_rp[1:0], f_k1 = 2'd1 - f_rp[1:0], f_k2 = 2'd2 - f_rp[1:0], f_k3 = 2'd3 - f_rp[1:0];
wire c_conf;
assign c_conf = (pw && pw_a == {3'b000, cpu_addr}) ||
                ({1'b0, f_k0} < f_n && f_a[0] == {3'b000, cpu_addr}) || ({1'b0, f_k1} < f_n && f_a[1] == {3'b000, cpu_addr}) ||
                ({1'b0, f_k2} < f_n && f_a[2] == {3'b000, cpu_addr}) || ({1'b0, f_k3} < f_n && f_a[3] == {3'b000, cpu_addr});
// the buffer's writes waiting (in pw or the FIFO): the buffer's reads wait for them, nothing else does
reg [2:0] f_bn;
wire pw_buf = pw && pw_a[17:13] == 5'b01000;
wire b_quiet = !pw_buf && f_bn == 3'd0;

assign cpu_ready = !(c_rd_want || c_rd_issued) && !p_stall;
assign buf_ready = !b_rd_want && !p_stall;   // (a read ahead on the pins holds nobody)

// ---- the access on the pins (declared here: the stream's next state below needs them)
localparam [2:0] K_NONE = 0, K_CPU = 1, K_VRAM = 2, K_BUF = 3, K_W = 4, K_CON = 5, K_FIFO = 6;
reg [2:0] kind;                          // the access on the pins this clock (K_NONE: none)
reg rd;                                  // ... a read
reg [1:0] left;                          // ... its clocks on the pins after this one
// an access issued at the end of this clock has the pins from the next (phase nph): it must end by ph 0
wire [2:0] nph = (ph == 3'd5) ? 3'd0 : ph + 3'd1;
wire fit = (nph == 3'd3) || (nph == 3'd4) || (nph == 3'd5);      // 3-4, 4-5, 5-0
wire done = (left == 2'd0);              // the pins are free at the end of this clock
reg [2:0] nk; reg nrd;
// the stream's next state: the word coming in now kept if it is the one after the stream's last (s_base + s_n: a
// move keeps that sum, a start again changes it), then the stream moved on to buf_addr, or started again there. (A write
// to the buffer empties it - in the registers below; a read is never chosen in a clock a write to the buffer is taken.)
wire s_store = done && rd && kind == K_BUF && !b_drop && !buf_we && b_fa == s_base + {10'd0, s_n} && s_n != 3'd4;
wire [2:0] s_n1 = s_n + {2'd0, s_store};
wire s_move = buf_live && !buf_we;
wire s_keep = s_off < {10'd0, s_n1};
wire [12:0] s_base_nx = s_move ? buf_addr : s_base;
wire [2:0]  s_n_nx = s_move ? (s_keep ? s_n1 - s_off[2:0] : 3'd0) : s_n1;
wire [1:0]  s_head_nx = (s_move && s_keep) ? s_head + s_off[1:0] : s_head;
wire b_ahead = s_move && s_n_nx != 3'd4;  // a word to read ahead (or the one buf_addr wants)
wire [12:0] b_next = s_base_nx + {10'd0, s_n_nx};
assign w_ack = !reset && done && (nk == K_W);   // the writer's word goes on the pins at the end of this clock

// the next access, chosen this clock (GA23's at ph 0: its address and write stand in the clock after ce_pix)
always_comb begin
    nk = K_NONE; nrd = 1'b0;
    if (ph == 3'd0) begin nk = K_VRAM; nrd = !vram_we; end
    else if (fit && c_req && !con_busy) begin nk = K_CON; nrd = 1'b1; end
    else if (fit && b_rd_want && b_quiet) begin nk = K_BUF; nrd = 1'b1; end             // GA21 (or the CPU) waits
    else if (fit && c_rd_want && !c_rd_issued && !c_conf) begin nk = K_CPU; nrd = 1'b1; end
    else if (fit && !f_empty) begin nk = K_FIFO; nrd = 1'b0; end
    else if (fit && b_ahead && b_quiet) begin nk = K_BUF; nrd = 1'b1; end               // the stream reads ahead
    else if (fit && w_req) begin nk = K_W; nrd = 1'b0; end
    f_pop = done && (nk == K_FIFO);
end

// WE from a flip-flop on the falling edge: low from the middle of a write's first clock to the middle of its second -
// the address and the data stand half a clock (12.5 ns) on each side of it, whatever the routing's few ns of skew
reg we_pre_n = 1'b1;
always_ff @(negedge clk) sram_we_n <= reset ? 1'b1 : we_pre_n;

integer i;
always_ff @(posedge clk) begin
    if (reset) begin
        sram_oe <= 1'b1; we_pre_n <= 1'b1; sram_be_n <= 2'b00; sram_a <= 18'd0; sram_dq_o <= 16'd0;
        kind <= K_NONE; left <= 2'd0; rd <= 1'b0; f_wp <= 3'd0; f_rp <= 3'd0;
        q_ok <= 1'b0; q_a <= 15'd0; b_drop <= 1'b0; c_rd_issued <= 1'b0; pw <= 1'b0; f_bn <= 3'd0;
        s_n <= 3'd0; s_base <= 13'd0; s_head <= 2'd0; b_fa <= 13'd0; b_rd_issued <= 1'b0;
        con_busy <= 1'b0; c_ack <= 1'b0;
        for (i = 0; i < 5; i = i + 1) st_n[i] <= 0;
        st_hold[0] <= 0; st_hold[1] <= 0; st_hmax[0] <= 0; st_hmax[1] <= 0; st_wfull <= 0;
    end else begin
        c_ack <= 1'b0;
        if (!cpu_ready) st_hold[0] <= st_hold[0] + 1;
        if (!buf_ready) st_hold[1] <= st_hold[1] + 1;
        if (w_req) st_wfull <= st_wfull + 1;

        // the write in its strobe (its data followed), into the FIFO when the strobe ends or moves on
        if (pw_push && f_room) begin
            f_a[f_wp[1:0]] <= pw_a; f_d[f_wp[1:0]] <= pw_d; f_be[f_wp[1:0]] <= pw_be; f_wp <= f_wp + 3'd1;
        end
        f_bn <= f_bn + {2'd0, pw_push && f_room && pw_buf} - {2'd0, f_pop && f_a[f_rp[1:0]][17:13] == 5'b01000};
        if (p_on && !p_stall) begin pw <= 1'b1; pw_a <= p_a; pw_d <= p_d; pw_be <= p_be; end
        else if (pw_push && f_room) pw <= 1'b0;
        // a write to the CPU's word: read it again (after the write); to the buffer: the stream emptied (its word on
        // the pins dropped)
        if ((|cpu_we) && q_a == cpu_addr) q_ok <= 1'b0;
        // the stream (its word coming in, its move)
        if (s_store) s_d[s_head + s_n[1:0]] <= sram_dq_i;
        s_base <= s_base_nx; s_n <= s_n_nx; s_head <= s_head_nx;
        if (buf_we || (done && nk == K_W && w_addr[17:13] == 5'b01000)) begin
            s_n <= 3'd0;
            if (b_rd_issued && !(done && kind == K_BUF)) b_drop <= 1'b1;
        end
        if (!c_req) con_busy <= 1'b0;

        if (!done) begin
            // the access goes on (its second clock: a write's WE rises in its middle)
            left <= left - 2'd1;
            we_pre_n <= 1'b1;
        end else begin
            // the access ends here: a read's data is taken at this edge (its address has stood two clocks)
            if (rd) case (kind)
                K_CPU:  begin cpu_q <= sram_dq_i; q_ok <= 1'b1; c_rd_issued <= 1'b0; end   // (no write can come while it runs)
                K_VRAM: vram_q <= sram_dq_i;
                K_BUF:  begin b_rd_issued <= 1'b0; b_drop <= 1'b0; end   // (its word: s_store above)
                K_CON:  begin c_data <= sram_dq_i; c_ack <= 1'b1; end
                default: ;
            endcase
            // ... and the next one starts (its address out; a write: the chip deselected, its data out, WE low from the
            // middle of this clock)
            kind <= nk; rd <= nrd; we_pre_n <= (nk == K_NONE) || nrd;
            left <= (nk == K_NONE) ? 2'd0 : 2'd1;
            sram_oe <= (nk == K_NONE) || nrd;
            case (nk)
            K_VRAM: begin
                sram_a <= {3'b001, vram_addr}; sram_be_n <= 2'b00; sram_dq_o <= vram_din;
                if (vram_we) vram_q <= vram_din;
                st_n[1] <= st_n[1] + 1;
            end
            K_CON: begin sram_a <= c_addr; sram_be_n <= 2'b00; con_busy <= 1'b1; st_n[4] <= st_n[4] + 1; end
            K_FIFO: begin
                sram_a <= f_a[f_rp[1:0]]; sram_be_n <= ~f_be[f_rp[1:0]]; sram_dq_o <= f_d[f_rp[1:0]]; f_rp <= f_rp + 3'd1;
                if (f_a[f_rp[1:0]][17:15] == 3'd0) st_n[0] <= st_n[0] + 1; else st_n[2] <= st_n[2] + 1;
            end
            K_CPU: begin
                sram_a <= {3'b000, cpu_addr}; sram_be_n <= 2'b00; c_rd_issued <= 1'b1; q_a <= cpu_addr; q_ok <= 1'b0;
                st_n[0] <= st_n[0] + 1;
            end
            K_BUF: begin
                sram_a <= {5'b01000, b_next}; sram_be_n <= 2'b00; b_rd_issued <= 1'b1; b_fa <= b_next;
                st_n[2] <= st_n[2] + 1;
            end
            K_W: begin
                sram_a <= w_addr; sram_be_n <= ~w_be; sram_dq_o <= w_data;
                if (w_addr[17:15] == 3'd0) q_ok <= 1'b0;          // a poke into the CPU's RAM: its word read again
                st_n[3] <= st_n[3] + 1;
            end
            default: sram_be_n <= 2'b00;
            endcase
        end
    end
end
endmodule
