// R-Type Leo MD-FX: the M92 core as the cart has it - MiSTer's core (m92.sv through fpga/m92_cart_patch.py, GA22
// through fpga/ga22_cart_patch.py), its RAMs in the SRAM (m92_sram.sv, inside the patched m92), its ROMs in the two
// PSRAM chips (m92_psram.sv). One clock: clk_sys (40 MHz) is also the core's clk_ram. No sound board (MD+ and the
// 32X play the music and the effects): the main CPU's sound commands come out on snd_cmd / snd_wr.
// Written for this port (GPL-2.0-or-later, as the MiSTer core it serves).
import m92_pkg::*;

module m92_cart_top (
    input clk_sys,
    input reset_n,
    input board_cfg_t board_cfg,

    output ce_pix,
    output [7:0] R, output [7:0] G, output [7:0] B,
    output HSync, output VSync, output HBlank, output VBlank,

    input [3:0] coin,
    input [3:0] start_buttons,
    input [9:0] p1_input,
    input [9:0] p2_input,
    input [23:0] dip_sw,
    input pause_rq,

    output [7:0] snd_cmd,
    output snd_wr,

    output [17:0] sram_a, output [15:0] sram_dq_o, output sram_dq_oe, output sram_we_n, output [1:0] sram_be_n,
    input [15:0] sram_dq_i,

    output [22:0] ps0_addr, output ps0_oe, input [15:0] ps0_dato,
    output [22:0] ps1_addr, output ps1_oe, input [15:0] ps1_dato
);

wire [24:0] bg_a, sp_a, cpu_a;
wire bg_req, sp_req, cpu_req, bg_rdy, sp_rdy, cpu_rdy;
wire [31:0] bg_d; wire [63:0] sp_d, cpu_d;

m92 core(
    .clk_sys(clk_sys), .clk_ram(clk_sys),
    .reset_n(reset_n), .ce_pix(ce_pix), .board_cfg(board_cfg), .z80_reset_n(1'b1),
    .R(R), .G(G), .B(B), .HSync(HSync), .VSync(VSync), .HBlank(HBlank), .VBlank(VBlank),
    .AUDIO_L(), .AUDIO_R(),
    .coin(coin), .start_buttons(start_buttons), .p1_input(p1_input), .p2_input(p2_input), .p3_input(10'd0), .p4_input(10'd0),
    .dip_sw(dip_sw), .pause_rq(pause_rq), .cpu_paused(), .cpu_turbo(1'b0), .sample_attn(2'd0),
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
    .sram_a(sram_a), .sram_dq_o(sram_dq_o), .sram_dq_oe(sram_dq_oe), .sram_we_n(sram_we_n), .sram_be_n(sram_be_n),
    .sram_dq_i(sram_dq_i)
);

m92_psram roms(
    .clk(clk_sys), .reset(~reset_n),
    .bg_addr(bg_a), .bg_req(bg_req), .bg_dout(bg_d), .bg_rdy(bg_rdy),
    .sp_addr(sp_a), .sp_req(sp_req), .sp_dout(sp_d), .sp_rdy(sp_rdy),
    .cpu_addr(cpu_a), .cpu_req(cpu_req), .cpu_dout(cpu_d), .cpu_rdy(cpu_rdy),
    .ps0_addr(ps0_addr), .ps0_oe(ps0_oe), .ps0_dato(ps0_dato),
    .ps1_addr(ps1_addr), .ps1_oe(ps1_oe), .ps1_dato(ps1_dato),
    .st_wait(), .st_wmax(), .st_n()
);

endmodule
