// R-Type Leo MD-FX bench: the parts of MiSTer's M92 core the cart leaves out, same ports as the core's files.
// sound: the sound board (V35, YM2151, GA20) - on the cart the music is MD+ and the effects the 32X's; the latch the
//   main CPU writes is kept and logged (cmd / cmd_wr, read by the bench). The board's answers, as MAME's sound CPU
//   gives them (R-Type Leo MD-FX docs/03): 0x00 once at its start; to each command 0x20 ("stop") 0x00 and 0x13 in
//   turn. Gun Force II never gets an answer (MAME, 25 minutes of play), so the same model is right for it.
// cheatengine_32_16: MiSTer's menu cheats, data passed through.  eeprom_28C64: only Major Title 2 / Skins Game.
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
always @(posedge clk_sys) begin
    cmd_wr <= 1'b0;
    pwr <= latch_wr;
    if (reset) begin reply_rdy <= 1'b0; boot_done <= 1'b0; toggle <= 1'b0; end
    else begin
        if (!boot_done) begin reply <= 8'h00; reply_rdy <= 1'b1; boot_done <= 1'b1; end
        if (latch_rd) reply_rdy <= 1'b0;
        if (latch_wr & ~pwr) begin
            cmd <= latch_din; cmd_wr <= 1'b1;
            if (latch_din == 8'h20) begin reply <= toggle ? 8'h13 : 8'h00; toggle <= ~toggle; reply_rdy <= 1'b1; end
        end
    end
    sample <= 16'd0;
end
assign latch_dout = reply;
assign latch_rdy = reply_rdy;
assign sdr_addr = 25'd0;
assign sdr_req = 1'b0;
endmodule

module cheatengine_32_16 #(parameter ADDR_WIDTH = 16, parameter MAX_CODES = 32) (
    input clk, input reset, input enable, output available, input [128:0] code,
    input [ADDR_WIDTH - 1:0] addr_in, input [15:0] data_in, output [15:0] data_out);
assign available = 1'b0;
assign data_out = data_in;
endmodule

module eeprom_28C64 #(parameter WRITE_CYCLES=0) (
    input clk, input reset, input ce, input wr, input rd, input [12:0] addr, input [7:0] data, output [7:0] q,
    output ready, output reg modified, input ioctl_download, input ioctl_wr, input [12:0] ioctl_addr,
    input [7:0] ioctl_dout, input ioctl_upload, output [7:0] ioctl_din, input ioctl_rd);
assign q = 8'hff; assign ready = 1'b1; assign ioctl_din = 8'hff;
always @(posedge clk) modified <= 1'b0;
endmodule
