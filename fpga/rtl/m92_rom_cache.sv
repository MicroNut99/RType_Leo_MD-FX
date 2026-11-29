// R-Type Leo MD-FX: MiSTer's M92 rom_cache (rtl/rom_cache.sv, GPL-2.0, Martin Donlon) with its two arrays written as
// plain block-RAM patterns (each in an always block of its own, no reset, no enable around them) - fit 5 found Quartus
// had put the tag array (256 x 11 bits) in 2,816 flip-flops. The same behaviour clock for clock (the bench: docs/06).
import m92_pkg::*;

module rom_cache(
    input clk,
    input ce_1,
    input ce_2,
    input reset,

    input clk_ram,

    output reg [24:0]   sdr_addr,
    input [63:0]        sdr_data,
    output reg          sdr_req,
    input               sdr_rdy,

    input               n_bcyst,
    input               read,
    input [18:0]        rom_word_addr,
    output reg [15:0]   rom_data,
    output reg          rom_ready
);

localparam CACHE_WIDTH = 8;

wire [18-CACHE_WIDTH:0] tag = { version, rom_word_addr[18:CACHE_WIDTH+2] };
wire [CACHE_WIDTH-1:0] index = rom_word_addr[CACHE_WIDTH+1:2];

reg [1:0] version;
(* ramstyle = "M9K" *) reg [63:0] cache_data[2**CACHE_WIDTH];
(* ramstyle = "M9K" *) reg [18-CACHE_WIDTH:0] cache_tag[2**CACHE_WIDTH];

reg [63:0] cache_line;
reg [18-CACHE_WIDTH:0] cached_tag;

always_comb begin
    case(rom_word_addr[1:0])
    2'b00: rom_data = cache_line[15:0];
    2'b01: rom_data = cache_line[31:16];
    2'b10: rom_data = cache_line[47:32];
    2'b11: rom_data = cache_line[63:48];
    endcase
end

typedef enum { IDLE, CACHE_CHECK, SDR_WAIT } st_t;
st_t state = IDLE;
reg read_req, read_ack;
reg prev_reset;

wire tag_we = !reset && ce_2 && state == SDR_WAIT && read_req == read_ack;

// the arrays (block RAM)
always_ff @(posedge clk) begin
    if (tag_we) cache_tag[index] <= tag;
    cached_tag <= cache_tag[index];
end
always_ff @(posedge clk_ram) begin
    if (sdr_rdy) cache_data[index] <= sdr_data;
end
always_ff @(posedge clk) cache_line <= cache_data[index];

always_ff @(posedge clk) begin
    prev_reset <= reset;

    if (reset) begin
        rom_ready <= 1;
        state <= IDLE;
        if (~prev_reset) version <= version + 2'd1;
    end else if (ce_1 | ce_2) begin
        if (ce_1 & ~n_bcyst & read) begin
            state <= CACHE_CHECK;
        end else if (ce_2 && state == CACHE_CHECK) begin
            if (cached_tag == tag) begin
                state <= IDLE;
                rom_ready <= 1;
            end else begin
                sdr_addr <= { REGION_CPU_ROM.base_addr[24:20], rom_word_addr[18:2], 3'b000 };
                read_req <= ~read_req;
                rom_ready <= 0;
                state <= SDR_WAIT;
            end
        end else if (ce_2 && state == SDR_WAIT) begin
            if (read_req == read_ack) begin
                rom_ready <= 1;
                state <= IDLE;
            end
        end
    end
end

reg read_req_prev;
always_ff @(posedge clk_ram) begin
    sdr_req <= 0;
    read_req_prev <= read_req;
    if (sdr_rdy) read_ack <= read_req;
    if (read_req != read_req_prev) sdr_req <= 1;
end

endmodule
