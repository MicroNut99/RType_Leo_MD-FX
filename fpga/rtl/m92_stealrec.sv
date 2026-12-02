// m92_stealrec.sv - R-Type Leo MD-FX core 0x0207 (docs/39): what takes a PSRAM chip from the core on the console.
//
// Core 0x0206 made every read of bank 26 the window's, and the console still counts ~80-100 words a second that the mapper
// interrupted (the status line's G) and still shows late tile rows - at the same game frames in two runs of the attract.
// The bench has no such reads. This records each one: the chip, how long krikzz's mapper held it (40 MHz clocks, from the
// core's second sample, as m92_psram.sv sees it), and the cart address on the bus then (map_m92.sv's bank + the CPU's
// address: bank 26 is the window, banks 0-15 chip 0, 16-30 chip 1). The window shows them in registers 10, 11, 13-15.
module m92_stealrec(
    input clk,
    input reset,
    input [1:0] steal,              // map_m92.sv {sys1, sys0}, not synchronised
    input [23:0] bus_addr,          // the cart address (the mapper's bank + the CPU's address)
    output reg [15:0] n0, output reg [15:0] n1,      // steals of chip 0 / chip 1 (16 bits, wrapping)
    output reg [15:0] n_short,                       // of them, held 3 clocks or less (a glitch, not a read)
    output reg [15:0] last_hi,                       // the last steal held 4+ clocks: its address 23-8
    output reg [15:0] last_lo                        // its address 7-1, its chip, its length (clocks, 255 at most)
);
reg [1:0] s1, s2, s3;
reg [7:0] len [2];
reg [23:0] a_at [2];
always_ff @(posedge clk) begin
    s1 <= steal; s2 <= s1; s3 <= s2;
    if (reset) begin
        n0 <= 16'd0; n1 <= 16'd0; n_short <= 16'd0; last_hi <= 16'd0; last_lo <= 16'd0;
    end else begin
        for (int c = 0; c < 2; c = c + 1) begin
            if (s2[c] && !s3[c]) begin
                // the steal's first clock for the core: the address has stood since the CPU's CE fell
                if (c == 0) n0 <= n0 + 16'd1; else n1 <= n1 + 16'd1;
                len[c] <= 8'd1; a_at[c] <= bus_addr;
            end else if (s2[c]) begin
                if (len[c] != 8'd255) len[c] <= len[c] + 8'd1;
            end else if (s3[c]) begin
                if (len[c] <= 8'd3) n_short <= n_short + 16'd1;
                else begin last_hi <= a_at[c][23:8]; last_lo <= {a_at[c][7:1], c[0], len[c]}; end
            end
        end
    end
end
endmodule
