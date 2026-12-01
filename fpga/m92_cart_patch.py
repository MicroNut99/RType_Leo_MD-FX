#!/usr/bin/env python3
"""m92_cart_patch.py <MiSTer M92 core>/rtl/m92.sv > m92_cart.sv
MiSTer's rtl/m92.sv (GPL-2.0, Martin Donlon) with what the cart changes, and nothing else:
  1. the CPU's work RAM (cpu_ram_0/1), GA21's buffer (bufram) and GA23's video RAM (vram) leave the FPGA's block RAM
     for the cart's SRAM: the four instances out, fpga/rtl/m92_sram.sv in, its pins new ports of the module;
  2. the high-score port (hs_*, a MiSTer menu feature) no longer reaches the work RAM;
  3. 'logic' for cpu_mem_in (assigned in an always_comb: Quartus takes a 'wire', Verilator does not), and the bench's
     view of the CPU's bus (verilator public, ignored by Quartus).
Each change is found by its exact text; the script stops if the core's file is not the one it was written for."""
import sys
args = [a for a in sys.argv[1:] if not a.startswith('--')]
plain = '--plain' in sys.argv     # --plain: only change 3 (the bench's reference build of the core as MiSTer has it)
s = open(args[0]).read()
def rep(old, new):
    global s
    if s.count(old) != 1: raise SystemExit(f"m92_cart_patch: not found once: {old[:60]!r}")
    s = s.replace(old, new)
if not plain:
  rep('''    input sprite_freeze
);''', '''    input sprite_freeze,

    // the main CPU's sound commands (the cart has no sound board: MD+ and the 32X play them)
    output [7:0] snd_cmd,
    output snd_wr,

    // the picture (m92_writer.sv): the core's colour, BGR555
    output [14:0] rgb15,

    // the cart's SRAM (m92_sram.sv), and its two other ports: the picture writer's and the console's
    input [17:0] sram_w_addr, input [15:0] sram_w_data, input sram_w_req, output sram_w_ack, input [1:0] sram_w_be,
    input [17:0] sram_c_addr, input sram_c_req, output [15:0] sram_c_data, output sram_c_ack,
    output [17:0] sram_a,
    output [15:0] sram_dq_o,
    output sram_oe,
    output sram_we_n,
    output [1:0] sram_be_n,
    input [15:0] sram_dq_i,

    // (fit 10) GA22's counts: columns drawn, from its column cache, lines cut short (16 bits, wrapping)
    output [15:0] dg_cols, output [15:0] dg_hits, output [15:0] dg_short
);''')
if not plain: rep('''    .dbg_solid_sprites(dbg_solid_sprites)
);''', '''    .dbg_solid_sprites(dbg_solid_sprites),
    .dg_cols(dg_cols), .dg_hits(dg_hits), .dg_short(dg_short)
);''')
if not plain: rep('''singleport_ram #(.widthad(15), .width(8), .name("CPU0")) cpu_ram_0(
    .clock(clk_sys),
    .address(hs_access ? hs_address[15:1] : cpu_mem_addr[15:1]),
    .q(cpu_ram_dout[7:0]),
    .wren(hs_access ? (hs_write & ~hs_address[0]) : (cpu_ram_memrq & MWR & ~cpu_mem_addr[0])),
    .data(hs_access ? hs_din : cpu_mem_out[7:0])
);

singleport_ram #(.widthad(15), .width(8), .name("CPU1")) cpu_ram_1(
    .clock(clk_sys),
    .address(hs_access ? hs_address[15:1] : cpu_mem_addr[15:1]),
    .q(cpu_ram_dout[15:8]),
    .wren(hs_access ? (hs_write & hs_address[0]) : (cpu_ram_memrq & MWR & ~cpu_n_ube)),
    .data(hs_access ? hs_din : cpu_mem_out[15:8])
);''', '''// (cart) cpu_ram_0 / cpu_ram_1: in the SRAM, m92_sram below''')
if not plain: rep('''singleport_unreg_ram #(.widthad(13), .width(16), .name("BUFRAM")) bufram(
    .clock(clk_sys),
    .address({bufram_cs, bufram_addr}),
    .q(bufram_q),
    .wren(bufram_we),
    .data(bufram_data)
);''', '''// (cart) bufram: in the SRAM, m92_sram below''')
if not plain: rep('''singleport_unreg_ram #(.widthad(15), .width(16), .name("VRAM")) vram
(
    .clock(clk_sys),
    .address(vram_addr),
    .q(vram_q),
    .wren(vram_we),
    .data(vram_data)
);''', '''// (cart) vram: in the SRAM, m92_sram below''')
if not plain: rep('''eeprom_28C64 eeprom(''', '''// (core 0x02xx, docs/34) the SRAM with margin on every pin: m92_sram2 - the CPU and GA21 held until their word is there
m92_sram2 cart_sram(
    .clk(clk_sys),
    .reset(~reset_n),
    .ce_pix(ce_pix),
    .cpu_addr(cpu_mem_addr[15:1]),
    .cpu_rd(MRD & ~(cpu_rom_memrq | buffer_memrq | pf_vram_memrq | eeprom_memrq | timer_memrq)),   // (the core's read mux: any memory read not decoded is the RAM's word)
    .cpu_we({cpu_ram_memrq & MWR & ~cpu_n_ube, cpu_ram_memrq & MWR & ~cpu_mem_addr[0]}),
    .cpu_din(cpu_mem_out),
    .cpu_q(cpu_ram_dout),
    .cpu_ready(sram_cpu_ready),
    .vram_addr(vram_addr),
    .vram_we(vram_we),
    .vram_din(vram_data),
    .vram_q(vram_q),
    .buf_addr({bufram_cs, bufram_addr}),
    .buf_live(dma_busy | (buffer_memrq & MRD)),
    .buf_we(bufram_we),
    .buf_din(bufram_data),
    .buf_q(bufram_q),
    .buf_ready(sram_buf_ready),
    .w_addr(sram_w_addr), .w_data(sram_w_data), .w_req(sram_w_req), .w_ack(sram_w_ack), .w_be(sram_w_be),
    .c_addr(sram_c_addr), .c_req(sram_c_req), .c_data(sram_c_data), .c_ack(sram_c_ack),
    .sram_a(sram_a),
    .sram_dq_o(sram_dq_o),
    .sram_oe(sram_oe),
    .sram_we_n(sram_we_n),
    .sram_be_n(sram_be_n),
    .sram_dq_i(sram_dq_i),
    .st_n(), .st_hold(), .st_hmax(), .st_wfull()
);

assign rgb15 = rgb_color[14:0];
assign snd_cmd = cpu_mem_out[7:0];
assign snd_wr = IOWR & (cpu_word_addr[7:0] == 8'h00);

eeprom_28C64 eeprom(''')
if not plain:
  # (core 0x02xx) the CPU waits for its RAM word as it waits for its ROM word (MiSTer's catch-up keeps its pace); GA21's
  # copy waits for its buffer word
  rep('''wire cpu_rom_ready;''', '''wire cpu_rom_ready_c, sram_cpu_ready, sram_buf_ready;
wire cpu_rom_ready = cpu_rom_ready_c & sram_cpu_ready & (~buffer_memrq | sram_buf_ready);''')
  rep('''    .rom_ready(cpu_rom_ready)''', '''    .rom_ready(cpu_rom_ready_c)''')
  rep('''    .ce(ce_9m),

    .reset(),''', '''    .ce(ce_9m & sram_buf_ready),

    .reset(),''')
P = '/*verilator public_flat_rd*/'
rep('wire [15:0] cpu_mem_in;', f'logic [15:0] cpu_mem_in {P};')
rep('wire [19:0] cpu_mem_addr;', f'wire [19:0] cpu_mem_addr {P};')
rep('wire [15:0] cpu_mem_out;', f'wire [15:0] cpu_mem_out {P};')
rep('wire cpu_n_dstb, cpu_busst0, cpu_busst1, cpu_n_bcyst;', f'wire cpu_n_dstb {P}, cpu_busst0 {P}, cpu_busst1 {P}, cpu_n_bcyst {P};')
rep('wire cpu_n_ube, cpu_r_w, cpu_m_io;', f'wire cpu_n_ube {P}, cpu_r_w {P}, cpu_m_io {P};')
rep('reg ce_1, ce_2;', f'reg ce_1 {P}, ce_2 {P};')
rep('reg [15:0] deferred_ce;', f'reg [15:0] deferred_ce {P};')
rep('wire dma_busy;', f'wire dma_busy {P};')
rep('wire objram_we;', f'wire objram_we {P};')
rep('wire ce_1_cpu = ce_1 & cpu_rom_ready;', f'wire ce_1_cpu {P} = ce_1 & cpu_rom_ready;')
sys.stdout.write("// GENERATED by R-Type Leo MD-FX fpga/m92_cart_patch.py from MiSTer's rtl/m92.sv (GPL-2.0); see that script\n" + s)
