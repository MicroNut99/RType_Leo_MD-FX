// R-Type Leo MD-FX: the M92 core as the cart has it - MiSTer's core (m92.sv through fpga/m92_cart_patch.py, GA22
// through fpga/ga22_cart_patch.py), its RAMs in the SRAM (m92_sram.sv, inside the patched m92), its ROMs in the two
// PSRAM chips (m92_psram.sv), the picture for the 32X (m92_writer.sv) and the window in bank 26 (m92_window.sv).
// One clock: clk_sys (40 MHz) is also the core's clk_ram. The core is held in reset until the window starts it.
// No sound board (MD+ and the 32X play the music and the effects): the sound commands go to the window's log.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves).
import m92_pkg::*;

module m92_cart_top (
    input clk_sys,
    input reset,                     // the cart's reset (the mapper's, in the menu)

    // the cart's bus (the bank applied: the byte address in the 16 MB space)
    input [23:0] bus_addr, input bus_ce, input bus_oe, input bus_we, input [15:0] bus_data,
    output [15:0] map_do, output ours, output armed, output on,

    // the core's picture as it comes out (the bench compares the 32X's picture with it)
    output ce_pix,
    output [7:0] R, output [7:0] G, output [7:0] B,
    output HSync, output VSync, output HBlank, output VBlank,
    output [7:0] snd_cmd,
    output snd_wr,

    output [17:0] sram_a, output [15:0] sram_dq_o, output sram_oe, output sram_we_n, output [1:0] sram_be_n,
    input [15:0] sram_dq_i,

    output [22:0] ps0_addr, output ps0_oe, input [15:0] ps0_dato,
    output [22:0] ps1_addr, output ps1_oe, input [15:0] ps1_dato,
    input [1:0] ps_steal,                // the 68000 or an SH2 reading chip c through krikzz's mapper (map_m92.sv)
    output [1:0] ps_grant                // ... and the chip's pins are the mapper's (two clocks later, until it is done)
);

wire [24:0] bg_a, sp_a, cpu_a;
wire bg_req, sp_req, cpu_req, bg_rdy, sp_rdy, cpu_rdy;
wire [31:0] bg_d; wire [63:0] sp_d, cpu_d;
wire [14:0] rgb15;
wire [17:0] w_addr, c_addr; wire [15:0] w_data, c_data; wire w_req, w_ack, c_req, c_ack;
wire [8:0] cfg_board; wire [23:0] cfg_dip; wire [7:0] cfg_top;
// (fit 18, docs/29) M92_GAME_BOARD (Quartus VERILOG_MACRO, the kit's .qsf) fixes the board byte - R-Type Leo's 9'h000, as
// the 68000 writes it - so the board's choices are constants; without it, fit 10b's
// (the load port's byte). Nothing else changes: the SRAM, PSRAM, writer and window logic are fit 10b's.
`ifdef M92_GAME_BOARD
wire [8:0] game_board = `M92_GAME_BOARD;
`else
wire [8:0] game_board = cfg_board;
`endif
wire [11:0] pad, pad2; wire pause, paused, srst; wire [14:0] poke_a; wire [1:0] poke_be; wire [7:0] poke_d; wire poke_req;
wire [1:0] lock, front; wire [15:0] front_frame, frames; wire [7:0] lost;

localparam [17:0] B0 = 18'h12000, B1 = 18'h1C400, B2 = 18'h26800;

reg [3:0] rs;                         // the core's reset: the cart's, or not started, or the window's (docs/08: 16 clocks)
reg [4:0] srst_n;
always_ff @(posedge clk_sys) begin
    if (srst) srst_n <= 5'd16; else if (srst_n != 0) srst_n <= srst_n - 5'd1;
    rs <= {rs[2:0], ~reset & on & (srst_n == 0) & ~srst};
end
// (docs/08) a poke goes to the SRAM through the writer's port, ahead of the picture's next word
wire [17:0] pw_addr; wire [15:0] pw_data; wire pw_req, pw_ack;
assign w_addr = poke_req ? {3'd0, poke_a} : pw_addr;
assign w_data = poke_req ? {poke_d, poke_d} : pw_data;
assign w_req = poke_req | pw_req;
wire [1:0] w_be = poke_req ? poke_be : 2'b11;
assign pw_ack = w_ack & ~poke_req;
wire poke_ack = w_ack & poke_req;
wire core_rst_n = rs[3];

wire [15:0] dg_cols, dg_hits, dg_short;   // (fit 10, docs/11) GA22's counts (no longer in the window)
wire [15:0] ps_mm_all, ps_mm_bg, ps_steal_n;   // (docs/35) the window's registers 10-12 now: PSRAM words unsettled a clock
                                               // before they are taken (all / tile rows), the mapper's steals

m92 core(
    .clk_sys(clk_sys), .clk_ram(clk_sys),
    .reset_n(core_rst_n), .ce_pix(ce_pix), .board_cfg(board_cfg_t'(game_board)), .z80_reset_n(1'b1),
    .R(R), .G(G), .B(B), .HSync(HSync), .VSync(VSync), .HBlank(HBlank), .VBlank(VBlank),
    .AUDIO_L(), .AUDIO_R(),
    .coin({2'd0, pad2[11], pad[11]}), .start_buttons({2'd0, pad2[10], pad[10]}), .p1_input(pad[9:0]), .p2_input(pad2[9:0]), .p3_input(10'd0), .p4_input(10'd0),
    .dip_sw(cfg_dip), .pause_rq(pause), .cpu_paused(paused), .cpu_turbo(1'b0), .sample_attn(2'd0),
    .sdr_sprite_addr(sp_a), .sdr_sprite_dout(sp_d), .sdr_sprite_req(sp_req), .sdr_sprite_rdy(sp_rdy), .sdr_sprite_refresh(),
    .sdr_bg_addr(bg_a), .sdr_bg_dout(bg_d), .sdr_bg_req(bg_req), .sdr_bg_rdy(bg_rdy),
    .sdr_cpu_addr(cpu_a), .sdr_cpu_dout(cpu_d), .sdr_cpu_req(cpu_req), .sdr_cpu_rdy(cpu_rdy),
    .sdr_audio_addr(), .sdr_audio_dout(64'd0), .sdr_audio_req(), .sdr_audio_rdy(1'b0),
    .clk_bram(clk_sys), .bram_wr(1'b0), .bram_data(8'd0), .bram_addr(20'd0), .bram_cs(5'd0),
    .ioctl_download(1'b0), .ioctl_index(16'd0), .ioctl_wr(1'b0), .ioctl_addr(27'd0), .ioctl_dout(8'd0),
    .ioctl_upload(1'b0), .ioctl_upload_index(), .ioctl_din(), .ioctl_rd(1'b0), .ioctl_upload_req(),
    .hs_address(20'd0), .hs_din(8'd0), .hs_dout(), .hs_write(1'b0), .hs_read(1'b0),
    .dbg_en_layers(3'b111), .dbg_solid_sprites(1'b0), .en_sprites(1'b1), .en_audio_filters(1'b0), .sprite_freeze(1'b0),
    .snd_cmd(snd_cmd), .snd_wr(snd_wr),
    .rgb15(rgb15),
    .sram_w_addr(w_addr), .sram_w_data(w_data), .sram_w_req(w_req), .sram_w_ack(w_ack), .sram_w_be(w_be),
    .sram_c_addr(c_addr), .sram_c_req(c_req), .sram_c_data(c_data), .sram_c_ack(c_ack),
    .sram_a(sram_a), .sram_dq_o(sram_dq_o), .sram_oe(sram_oe), .sram_we_n(sram_we_n), .sram_be_n(sram_be_n),
    .sram_dq_i(sram_dq_i),
    .dg_cols(dg_cols), .dg_hits(dg_hits), .dg_short(dg_short)
);

wire fx_req, fx_rdy; wire [22:0] fx_addr; wire [15:0] fx_dout;   // (core 0x0209) the window's effects buffer
m92_psram roms(
    .clk(clk_sys), .reset(~core_rst_n),
    .bg_addr(bg_a), .bg_req(bg_req), .bg_dout(bg_d), .bg_rdy(bg_rdy),
    .sp_addr(sp_a), .sp_req(sp_req), .sp_dout(sp_d), .sp_rdy(sp_rdy),
    .cpu_addr(cpu_a), .cpu_req(cpu_req), .cpu_dout(cpu_d), .cpu_rdy(cpu_rdy),
    .ps0_addr(ps0_addr), .ps0_oe(ps0_oe), .ps0_dato(ps0_dato),
    .ps1_addr(ps1_addr), .ps1_oe(ps1_oe), .ps1_dato(ps1_dato),
    .steal(ps_steal), .grant(ps_grant),
    .fx_req(fx_req), .fx_addr(fx_addr), .fx_dout(fx_dout), .fx_rdy(fx_rdy),     // (core 0x0209, docs/42)
    .mm_all(ps_mm_all), .mm_bg(ps_mm_bg), .steal_n(ps_steal_n),
    .st_wait(), .st_wmax(), .st_n()
);

// the sound command's edge (the CPU's I/O write lasts several clocks)
reg snd_p; always_ff @(posedge clk_sys) snd_p <= snd_wr;

m92_writer #(.BASE0(B0), .BASE1(B1), .BASE2(B2)) writer(
    .clk(clk_sys), .reset(~core_rst_n), .top(cfg_top),
    .ce_pix(ce_pix), .rgb(rgb15), .hblank(HBlank), .vblank(VBlank),
    .w_addr(pw_addr), .w_data(pw_data), .w_req(pw_req), .w_ack(pw_ack),
    .lock(lock), .front(front), .front_frame(front_frame), .frames(frames), .lost(lost)
);

m92_window window(
    .clk(clk_sys), .reset(reset),
    .bus_addr(bus_addr), .bus_ce(bus_ce), .bus_oe(bus_oe), .bus_we(bus_we), .bus_data(bus_data),
    .map_do(map_do), .ours(ours), .armed(armed), .on(on), .cfg_board(cfg_board), .cfg_dip(cfg_dip), .cfg_top(cfg_top),
    .pad(pad), .pad2(pad2), .pause(pause), .paused(paused), .srst(srst),
    .poke_a(poke_a), .poke_be(poke_be), .poke_d(poke_d), .poke_req(poke_req), .poke_ack(poke_ack),
    .lock(lock), .front(front), .front_frame(front_frame), .frames(frames), .lost(lost),
    .snd_cmd(snd_cmd), .snd_wr(snd_wr & ~snd_p),
    .base0(B0), .base1(B1), .base2(B2),
    .c_addr(c_addr), .c_req(c_req), .c_data(c_data), .c_ack(c_ack),
    .fx_req(fx_req), .fx_addr(fx_addr), .fx_dout(fx_dout), .fx_rdy(fx_rdy),
`ifdef M92_STEALREC_OFF
    .dg_cols(ps_mm_all), .dg_hits(ps_mm_bg), .dg_short(ps_steal_n),
    .dg13(16'd0), .dg14(16'd0), .dg15(16'd0)
`else
    // (core 0x0207, docs/39) registers 10, 11: steals of chip 0 / 1; 12: words they interrupted (G); 13: steals of 3
    // clocks or less; 14, 15: the last longer one's address, chip and length (m92_stealrec.sv)
    .dg_cols(sr_n0), .dg_hits(sr_n1), .dg_short(ps_steal_n),
    .dg13(sr_short), .dg14(sr_hi), .dg15(sr_lo)
`endif
);

wire [15:0] sr_n0, sr_n1, sr_short, sr_hi, sr_lo;
m92_stealrec stealrec(
    .clk(clk_sys), .reset(~core_rst_n), .steal(ps_steal), .bus_addr(bus_addr),
    .n0(sr_n0), .n1(sr_n1), .n_short(sr_short), .last_hi(sr_hi), .last_lo(sr_lo)
);

endmodule
