// R-Type Leo MD-FX bench: the parts of MiSTer's M92 core the cart leaves out, same ports as the core's files.
// (the sound board: fpga/rtl/m92_sound_cart.sv, the cart's own)
// cheatengine_32_16: MiSTer's menu cheats, data passed through.  eeprom_28C64: only Major Title 2 / Skins Game.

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
