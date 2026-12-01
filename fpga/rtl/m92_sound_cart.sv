// R-Type Leo MD-FX: the M92 core's sound board as the cart has it - none. Same ports as MiSTer's rtl/sound.sv.
// The music is MD+'s and the effects the 32X's, so only the latches stay: the command the main CPU writes (kept for
// the bench: cmd / cmd_wr; the cart takes it from m92's snd_cmd / snd_wr ports) and the sound CPU's answers as MAME's
// sound CPU gives them (docs/03): 0x00 once at its start; to each command 0x20, 0x00 and 0x13 in turn. Written for this port (GPL-2.0-or-later).
module sound(
    input clk_sys, input reset, input [1:0] sample_attn, input paused,
    input latch_wr, input latch_rd, input [7:0] latch_din, output [7:0] latch_dout, output latch_rdy,
    input [19:0] rom_addr, input [7:0] rom_data, input rom_wr,
    input [7:0] secure_addr, input [7:0] secure_data, input secure_wr,
    output reg [15:0] sample,
    input clk_ram, output [24:0] sdr_addr, input [63:0] sdr_data, output sdr_req, input sdr_rdy
);
reg [7:0] cmd /*verilator public*/;
reg cmd_wr /*verilator public*/;
reg [7:0] reply;
reg reply_rdy, boot_done, toggle, pwr;
// (docs/36) the answer comes M92_SND_DELAY clocks (20,000: 0.5 ms) after the command, as a sound CPU's would. Given in the
// same clock (cores to 0x0203), the game at the end of the 4th demo (frame 10,732) sends 0xB7, fills its object table and
// loops for ever - MiSTer's core in the bench the same; given 0.5 ms later it goes on as MAME does.
`ifndef M92_SND_DELAY
`define M92_SND_DELAY 20000
`endif
reg [19:0] dly; reg [7:0] pend; reg pend_v;
always @(posedge clk_sys) begin
    cmd_wr <= 1'b0;
    pwr <= latch_wr;
    if (reset) begin reply_rdy <= 1'b0; boot_done <= 1'b0; toggle <= 1'b0; end
    else begin
        if (!boot_done) begin reply <= 8'h00; reply_rdy <= 1'b1; boot_done <= 1'b1; end
        if (latch_rd) reply_rdy <= 1'b0;
        if (latch_wr & ~pwr) begin
            cmd <= latch_din; cmd_wr <= 1'b1;
            if (latch_din == 8'h20) begin pend <= toggle ? 8'h13 : 8'h00; toggle <= ~toggle; pend_v <= 1'b1; dly <= 20'd`M92_SND_DELAY; end
        end
    end
    if (reset) pend_v <= 1'b0;
    else if (pend_v) begin if (dly != 0) dly <= dly - 20'd1; else begin reply <= pend; reply_rdy <= 1'b1; pend_v <= 1'b0; end end
    sample <= 16'd0;
end
assign latch_dout = reply;
assign latch_rdy = reply_rdy;
assign sdr_addr = 25'd0;
assign sdr_req = 1'b0;
endmodule
