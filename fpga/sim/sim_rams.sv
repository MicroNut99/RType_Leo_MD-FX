// R-Type Leo MD-FX bench: behavioural models of the M92 core's block RAMs, for Verilator (the core's rtl/dpramv.sv and
// rtl/objram.sv instantiate Altera's altsyncram). Same module names and ports; the same read timing as the altsyncram
// settings the core uses: address registered; outdata_reg "CLOCK0" one more register (singleport_ram), "UNREGISTERED"
// none (singleport_unreg_ram, objram). Written for this bench; the core itself is MiSTer's (GPL-2.0), fetched, not here.
`timescale 1ns / 1ps
module dualport_ram #(parameter width = 8, parameter widthad = 10) (
    input wire clock_a, input wire wren_a, input wire [widthad-1:0] address_a, input wire [width-1:0] data_a, output reg [width-1:0] q_a,
    input wire clock_b, input wire wren_b, input wire [widthad-1:0] address_b, input wire [width-1:0] data_b, output reg [width-1:0] q_b);
reg [width-1:0] ram[(2**widthad)-1:0];
always @(posedge clock_a) begin if (wren_a) begin ram[address_a] <= data_a; q_a <= data_a; end else q_a <= ram[address_a]; end
always @(posedge clock_b) begin if (wren_b) begin ram[address_b] <= data_b; q_b <= data_b; end else q_b <= ram[address_b]; end
endmodule

`ifdef RAMSTAT
// RAMSTAT: every new address or write on the RAMs the cart moves to its SRAM, reported to the bench (tb.cpp)
import "DPI-C" function void ramstat(input int id, input int we, input int addr);
`endif
module singleport_ram #(parameter width = 8, parameter widthad = 10, parameter name = "NONE") (
    input wire clock, input wire wren, input wire [widthad-1:0] address, input wire [width-1:0] data, output reg [width-1:0] q);
reg [width-1:0] ram[(2**widthad)-1:0];
`ifdef RAMSTAT
localparam int ID = name == "CPU0" ? 0 : name == "CPU1" ? 1 : name == "BUFRAM" ? 2 : name == "VRAM" ? 3 : name == "PALRAM" ? 4 : 5;
reg [widthad-1:0] pa; reg pw;
always @(posedge clock) begin pa <= address; if (wren || address != pa) ramstat(ID, wren, int'(address)); end
`endif
reg [width-1:0] r1;
always @(posedge clock) begin
    if (wren) begin ram[address] <= data; r1 <= data; end else r1 <= ram[address];
    q <= r1;
end
endmodule

module singleport_unreg_ram #(parameter width = 8, parameter widthad = 10, parameter name = "NONE") (
    input wire clock, input wire wren, input wire [widthad-1:0] address, input wire [width-1:0] data, output wire [width-1:0] q);
reg [width-1:0] ram[(2**widthad)-1:0];
`ifdef RAMSTAT
localparam int ID = name == "CPU0" ? 0 : name == "CPU1" ? 1 : name == "BUFRAM" ? 2 : name == "VRAM" ? 3 : name == "PALRAM" ? 4 : 5;
reg [widthad-1:0] pa;
always @(posedge clock) begin pa <= address; if (wren || address != pa) ramstat(ID, wren, int'(address)); end
`endif
reg [widthad-1:0] ar;
always @(posedge clock) begin if (wren) ram[address] <= data; ar <= address; end
assign q = ram[ar];
endmodule

module objram(input clk, input [10:0] addr, input we, input [15:0] data, output [15:0] q, output [63:0] q64);
reg [63:0] ram[511:0];
reg [8:0] ar;
wire [1:0] col = addr[1:0];
always @(posedge clk) begin
    if (we) ram[addr[10:2]][col*16 +: 16] <= data;
    ar <= addr[10:2];
end
assign q64 = ram[ar];
assign q = col == 2'd0 ? q64[15:0] : col == 2'd1 ? q64[31:16] : col == 2'd2 ? q64[47:32] : q64[63:48];
endmodule
