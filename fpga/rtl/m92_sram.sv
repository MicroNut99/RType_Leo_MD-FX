// R-Type Leo MD-FX: the M92 core's three big RAMs in the EverDrive PRO's SRAM (512 KB, 16-bit, 10 ns), one access
// a clk_sys (40 MHz, 25 ns: address and data from flip-flops, the read taken on the next edge).
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves).
//
// The core's RAMs answer a new address on the next clock (rtl/dpramv.sv); here a port's new address or write becomes
// a request, the requests take turns (one SRAM access a clock), and the port's q changes when its access has run:
// a clock or more later than the block RAM did. The bench (fpga/sim) checks that the pictures stay the same.
//
//   CPU0/CPU1  the V33's work RAM, 32 K words (both bytes in one word)      SRAM words 0x00000-0x07FFF
//   VRAM       GA23's video RAM, 32 K words                                 SRAM words 0x08000-0x0FFFF
//   BUFRAM     GA21's sprite / palette buffer, 8 K words                    SRAM words 0x10000-0x11FFF
// Two more ports, served in the clocks the core's three leave free (the core uses about one in eight): the picture
// writer's (m92_writer.sv, its words held until taken: w_ack) and the console's (the 32X's reads through the window:
// a word asked for, c_ack with its data a clock after its turn).
module m92_sram #(
    // each port's deadline: the clocks its data may take (the earliest deadline goes first, ties CPU, buffer, VRAM)
    parameter [7:0] D_CPU = 8'd1,      // the CPU takes its data 2 clocks after its address when it catches up
    parameter [7:0] D_BUF = 8'd1,      // GA21's copy: a word every 9 MHz clock (4-5 clocks: served within one)
    parameter [7:0] D_VRAM = 8'd4      // GA23: an address a pixel (6 clocks), the data wanted at the next
) (
    input clk,
    input reset,

    input [14:0] cpu_addr, input [1:0] cpu_we, input [15:0] cpu_din, output reg [15:0] cpu_q,
    input cpu_live,                      // the CPU reading memory the RAM answers (the core's read mux): writes ask by cpu_we
    input [14:0] vram_addr, input vram_we, input [15:0] vram_din, output reg [15:0] vram_q,
    input [12:0] buf_addr, input buf_we, input [15:0] buf_din, output reg [15:0] buf_q,
    input buf_live,                      // GA21 copying, or the CPU at the buffer: otherwise nobody reads buf_q

    input [17:0] w_addr, input [15:0] w_data, input w_req, output w_ack,    // w_ack: taken this clock
    input [1:0] w_be,                    // (docs/08) the writer's byte enables {UB, LB}: 2'b11 the picture, a poke one byte
    input [17:0] c_addr, input c_req, output reg [15:0] c_data, output reg c_ack,

    output reg [17:0] sram_a,
    output reg [15:0] sram_dq_o,
    output reg sram_dq_oe,
    output reg sram_we_n,
    output reg [1:0] sram_be_n,          // {UB, LB}
    input [15:0] sram_dq_i,

    output reg [31:0] st_req [3] /*verilator public*/,     // requests a port made
    output reg [31:0] st_wait [3] /*verilator public*/,    // clocks requests waited for their turn, summed
    output reg [7:0]  st_wmax [3] /*verilator public*/,    // the longest wait
    output reg [31:0] st_lost /*verilator public*/         // a write overtaken by the next request before its turn (must stay 0)
);

// a port's request, held until its turn
reg        p_pend [3];
reg        p_wr [3];
reg [1:0]  p_be [3];
reg [17:0] p_a [3];
reg [15:0] p_d [3];
reg [7:0]  p_age [3];
reg        p_reread [3];

reg [14:0] l_cpu_a; reg [1:0] l_cpu_we; reg [15:0] l_cpu_d;
reg [14:0] l_vram_a; reg l_vram_we; reg [15:0] l_vram_d;
reg [12:0] l_buf_a; reg l_buf_we; reg [15:0] l_buf_d;

// the access in the SRAM this clock: whose, and a read or not
reg [1:0] f_port; reg f_read; reg f_valid;
reg f_con, c_busy;          // the console's read on the pins; its request taken (c_req stays up until c_ack)
`ifdef M92_RD_NEG
reg        rd_valid, rd_con, wq_valid;
reg [1:0]  rd_port, wq_port, wq_be;
reg [15:0] wq_d;
`endif

wire [17:0] a_cpu = {3'b000, cpu_addr};
wire [17:0] a_vram = {3'b001, vram_addr};
wire [17:0] a_buf = {5'b01000, buf_addr};

// new requests: an address other than the one q is for, or a write that is not the same write held on.
// The buffer's address follows the CPU's bus when nobody uses it: it asks only while buf_live.
reg [12:0] w_buf_a;      // the address buf_q is for (or will be)
reg [14:0] w_cpu_a;      // the address cpu_q is for (or will be)
wire n_cpu = (cpu_live & (cpu_addr != w_cpu_a)) | ((|cpu_we) & ~(cpu_we == l_cpu_we && cpu_addr == l_cpu_a && cpu_din == l_cpu_d));
wire n_vram = (vram_addr != l_vram_a) | (vram_we & ~(l_vram_we && vram_addr == l_vram_a && vram_din == l_vram_d));
wire n_buf = buf_live & ((buf_addr != w_buf_a) | (buf_we & ~(l_buf_we && buf_addr == l_buf_a && buf_din == l_buf_d)));

// each port's candidate this clock: a waiting request, or (none waiting, or a waiting read it replaces) the new one
// - so a request alone is served the clock it is seen, as the block RAM's own address register did
wire [2:0] n_new = {n_buf, n_vram, n_cpu};
wire [17:0] n_a [3];
assign n_a[0] = a_cpu; assign n_a[1] = a_vram; assign n_a[2] = a_buf;
wire [15:0] n_d [3];
assign n_d[0] = cpu_din; assign n_d[1] = vram_din; assign n_d[2] = buf_din;
wire [1:0] n_be [3];
assign n_be[0] = cpu_we; assign n_be[1] = {2{vram_we}}; assign n_be[2] = {2{buf_we}};
wire n_wr [3];
assign n_wr[0] = |cpu_we; assign n_wr[1] = vram_we; assign n_wr[2] = buf_we;

reg c_valid [3]; reg c_old [3];
always_comb begin
    for (int k = 0; k < 3; k++) begin
        c_old[k] = p_pend[k] && !(n_new[k] && !p_wr[k]);   // a waiting write goes first; a waiting read is replaced
        c_valid[k] = c_old[k] | n_new[k];
    end
end
reg [1:0] pick; reg pick_ok;
// (a re-read after a byte write is wanted only when the CPU reads that word again, 3 clocks on at the soonest: last)
wire [8:0] slack0 = (c_old[0] && p_reread[0] && !p_wr[0]) ? {1'b0, D_VRAM} :
                    {1'b0, D_CPU} - (c_old[0] ? {1'b0, p_age[0]} : 9'd0);
wire [8:0] slack1 = {1'b0, D_VRAM} - (c_old[1] ? {1'b0, p_age[1]} : 9'd0);
wire [8:0] slack2 = {1'b0, D_BUF} - (c_old[2] ? {1'b0, p_age[2]} : 9'd0);
always_comb begin
    pick_ok = c_valid[0] | c_valid[1] | c_valid[2];
    pick = 2'd0;
    if (c_valid[0] && (!c_valid[2] || $signed(slack0) <= $signed(slack2)) && (!c_valid[1] || $signed(slack0) <= $signed(slack1))) pick = 2'd0;
    else if (c_valid[2] && (!c_valid[1] || $signed(slack2) <= $signed(slack1))) pick = 2'd2;
    else if (c_valid[1]) pick = 2'd1;
end
wire        k_wr = c_old[pick] ? p_wr[pick] : n_wr[pick];
wire [17:0] k_a  = c_old[pick] ? p_a[pick] : n_a[pick];
wire [15:0] k_d  = c_old[pick] ? p_d[pick] : n_d[pick];
wire [1:0]  k_be = c_old[pick] ? p_be[pick] : n_be[pick];
wire        k_rr = c_old[pick] ? p_reread[pick] : (pick == 2'd0 && (|cpu_we) && !(&cpu_we));
wire [7:0]  k_age = c_old[pick] ? p_age[pick] : 8'd0;

// the writer's word goes in a clock the core and the console leave free
assign w_ack = !reset && w_req && !pick_ok && !(c_req && !c_busy);

integer i;
always_ff @(posedge clk) begin
    if (reset) begin
        for (i = 0; i < 3; i = i + 1) begin p_pend[i] <= 1'b0; p_reread[i] <= 1'b0; st_req[i] <= 0; st_wait[i] <= 0; st_wmax[i] <= 0; end
        st_lost <= 0;
`ifdef M92_RD_NEG
        rd_valid <= 1'b0; rd_con <= 1'b0; wq_valid <= 1'b0;
`endif
        f_valid <= 1'b0; sram_we_n <= 1'b1; sram_dq_oe <= 1'b0; c_ack <= 1'b0; f_con <= 1'b0; c_busy <= 1'b0;
        l_cpu_a <= 15'h7fff; l_vram_a <= 15'h7fff; l_buf_a <= 13'h1fff; w_buf_a <= 13'h1fff; w_cpu_a <= 15'h7fff;
    end else begin
`ifndef M92_RD_NEG
        // the read that ran last clock: its data is on the pins now
        if (f_valid && f_read) begin
            case (f_port)
            2'd0: cpu_q <= sram_dq_i;
            2'd1: vram_q <= sram_dq_i;
            default: buf_q <= sram_dq_i;
            endcase
        end
`else
        // (docs/34) the read that ran last clock: taken at the falling edge after this one (rd_*), its port told now
        rd_valid <= f_valid && f_read; rd_port <= f_port; rd_con <= f_con;
        wq_valid <= 1'b0;
`endif
        l_cpu_a <= cpu_addr; l_cpu_we <= cpu_we; l_cpu_d <= cpu_din;
        l_vram_a <= vram_addr; l_vram_we <= vram_we; l_vram_d <= vram_din;
        l_buf_a <= buf_addr; l_buf_we <= buf_we; l_buf_d <= buf_din;
        if (n_buf) w_buf_a <= buf_addr;
        if (n_cpu) w_cpu_a <= cpu_addr;

        for (i = 0; i < 3; i = i + 1) begin
            if (n_new[i]) st_req[i] <= st_req[i] + 1;
            if (p_pend[i] && p_age[i] != 8'hff) p_age[i] <= p_age[i] + 8'd1;
            if (pick_ok && pick == i) begin
                // served: what is left - the new request if the waiting one went first, a re-read, or nothing
                if (c_old[i] && n_new[i]) begin
                    p_pend[i] <= 1'b1; p_wr[i] <= n_wr[i]; p_be[i] <= n_be[i]; p_a[i] <= n_a[i]; p_d[i] <= n_d[i]; p_age[i] <= 0;
                    p_reread[i] <= (i == 0) && (|cpu_we) && !(&cpu_we);
                end else if (k_wr && k_rr) begin
                    p_pend[i] <= 1'b1; p_wr[i] <= 1'b0; p_reread[i] <= 1'b1; p_a[i] <= k_a; p_age[i] <= 0;   // the re-read (p_reread with !p_wr)
                end else p_pend[i] <= 1'b0;
            end else if (n_new[i]) begin
                if (c_old[i]) st_lost <= st_lost + 1;      // a waiting write overtaken (must stay 0)
                p_pend[i] <= 1'b1; p_wr[i] <= n_wr[i]; p_be[i] <= n_be[i]; p_a[i] <= n_a[i]; p_d[i] <= n_d[i]; p_age[i] <= 0;
                p_reread[i] <= (i == 0) && (|cpu_we) && !(&cpu_we);
            end
        end

        // this clock's access
        f_valid <= pick_ok;
        f_port <= pick;
        sram_we_n <= 1'b1; sram_dq_oe <= 1'b0;
        c_ack <= 1'b0; f_con <= 1'b0;
`ifndef M92_RD_NEG
        if (f_con) begin c_data <= sram_dq_i; c_ack <= 1'b1; end
`else
        if (f_con) c_ack <= 1'b1;                          // (docs/34: c_data taken at the falling edge, before c_ack is seen)
`endif
        if (!pick_ok) begin
            // a free clock: the console's read, else the writer's word
            if (c_req && !c_busy) begin sram_a <= c_addr; sram_be_n <= 2'b00; f_con <= 1'b1; c_busy <= 1'b1; end
            else if (w_req) begin
                sram_a <= w_addr; sram_we_n <= 1'b0; sram_dq_oe <= 1'b1; sram_dq_o <= w_data; sram_be_n <= ~w_be;
                if (w_addr[17:15] == 3'd0) w_cpu_a <= 15'h7fff;   // (a poke into the CPU's RAM: its held word read again)
            end
        end
        if (!c_req) c_busy <= 1'b0;
        if (pick_ok) begin
            st_wait[pick] <= st_wait[pick] + k_age;
            if (k_age > st_wmax[pick]) st_wmax[pick] <= k_age;
            sram_a <= k_a;
            if (k_wr) begin
                sram_we_n <= 1'b0; sram_dq_oe <= 1'b1; sram_dq_o <= k_d; sram_be_n <= ~k_be;
                f_read <= 1'b0;
`ifndef M92_RD_NEG
                case (pick)
                2'd0: begin if (k_be[0]) cpu_q[7:0] <= k_d[7:0]; if (k_be[1]) cpu_q[15:8] <= k_d[15:8]; end
                2'd1: vram_q <= k_d;
                default: buf_q <= k_d;
                endcase
`else
                wq_valid <= 1'b1; wq_port <= pick; wq_d <= k_d; wq_be <= k_be;     // (docs/34: q at the falling edge)
`endif
            end else begin
                sram_be_n <= 2'b00; f_read <= 1'b1;
            end
        end
    end
end
`ifdef M92_RD_NEG
// (docs/34, fit 21) The SRAM's reads taken at the falling edge: an address goes out at a rising edge (sram_a, from a
// flip-flop) and its data is taken a clock and a half later instead of a clock - 37.5 ns for the pins, the chip and the
// board in place of 25 (the slow model gave 28-34 ns, so the read's margin depended on each build's routing). The
// ports' q change at that falling edge instead of the rising edge before it: the core samples them at rising edges
// only, so it sees each word at the same clock as before (the bench: every frame equal). A write's q (as before: at
// once) moves to the falling edge after it, too, so one edge drives each q. The pins and the writes are unchanged.
always_ff @(negedge clk) begin
    if (rd_valid) begin
        case (rd_port)
        2'd0: cpu_q <= sram_dq_i;
        2'd1: vram_q <= sram_dq_i;
        default: buf_q <= sram_dq_i;
        endcase
    end
    if (rd_con) c_data <= sram_dq_i;
    if (wq_valid) begin
        case (wq_port)
        2'd0: begin if (wq_be[0]) cpu_q[7:0] <= wq_d[7:0]; if (wq_be[1]) cpu_q[15:8] <= wq_d[15:8]; end
        2'd1: vram_q <= wq_d;
        default: buf_q <= wq_d;
        endcase
    end
end
`endif
endmodule
