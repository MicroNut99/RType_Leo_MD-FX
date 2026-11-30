// map_m92.sv - R-Type Leo MD-FX / Gun Force II CD-FX: the cart core. As Mega Man X CD32X's map_mmx (and Gate of Thunder's
// map_ssf_got): krikzz's map_ssf (mega-ed-pub, MIT) instantiated UNCHANGED, every output his until the core is on.
// On: the load port's key 'M92K' (bank 26 + 0x41000, word 0xFF); started: a read of bank 26 + 0x40080 (m92_window.sv).
// Once started the M92 core (fpga/rtl/m92_cart_top.sv, on its own 40 MHz clock from a PLL) has both PSRAM chips and the
// SRAM: the 68000 and the SH2s must not read the cart's ROM from then on (docs/05) - only the window.
// MIT for this file (as krikzz's mega-ed-pub beside which it sits); the M92 core's files are GPL-2.0.
module map_m92(
	input  MapIn mai,
	output MapOut mout
);
	wire clk = mai.clk;                       // 50 MHz
	CpuBus cpu;
	assign cpu = mai.cpu;
	SSTBus sst;
	assign sst = mai.sst;

	MapOut mout_ssf;
	map_ssf ssf_inst(mai, mout_ssf);

	// ---- the banks, as map_ssf has them (map_mmx's copy)
	reg [4:0] bank[8];
	wire ssf_regs_ce = !cpu.tim & {cpu.addr[7:4], 4'd0} == 8'hF0;
	wire ssf_regs_we;
	sync_edge sync_inst(.clk(clk), .ce(ssf_regs_ce & !cpu.we_lo), .sync(ssf_regs_we));
	always @(posedge clk)
	if (mai.map_rst) begin
		bank[0] <= 0; bank[1] <= 1; bank[2] <= 2; bank[3] <= 3;
		bank[4] <= 4; bank[5] <= 5; bank[6] <= 6; bank[7] <= 7;
	end else if (sst.act) begin
		if (sst.we_map & sst.addr < 8) bank[sst.addr[2:0]] <= sst.dato;
	end else if (ssf_regs_we) begin
		if (cpu.addr[3:0] == 0 & cpu.data[15]) bank[0][4:0] <= cpu.data[4:0];
		if (cpu.addr[3:0] != 0) bank[cpu.addr[3:1]][4:0] <= cpu.data[4:0];
	end
	wire [23:0] rom_addr = {bank[cpu.addr[21:19]], cpu.addr[18:0]};

	// ---- the core's clock: 40 MHz (50 x 4 / 5)
	wire clk40, pll_locked;
	wire [4:0] clk40_v;
	altpll #(
		.bandwidth_type("AUTO"), .clk0_divide_by(5), .clk0_duty_cycle(50), .clk0_multiply_by(4), .clk0_phase_shift("0"),
		.clk1_divide_by(5), .clk1_duty_cycle(60), .clk1_multiply_by(4), .clk1_phase_shift("2500"),
		.compensate_clock("CLK0"), .inclk0_input_frequency(20000), .intended_device_family("Cyclone IV E"),
		.lpm_type("altpll"), .operation_mode("NORMAL"), .pll_type("AUTO"),
		.port_clk0("PORT_USED"), .port_clk1("PORT_USED"), .port_clk2("PORT_UNUSED"), .port_clk3("PORT_UNUSED"),
		.port_clk4("PORT_UNUSED"), .port_clk5("PORT_UNUSED"), .port_locked("PORT_USED"), .port_inclk0("PORT_USED"),
		.width_clock(5)
	) pll_inst (.inclk({1'b0, clk}), .clk(clk40_v), .locked(pll_locked));
	assign clk40 = clk40_v[0];
	// (fit 13, docs/22) THE SRAM'S WRITE PULSE. Until fit 11 the write enable, the address and the data all left
	// flip-flops on the same edge: measured at the pins (report_datasheet), the enable could fall before the address
	// had settled and rise after it had gone. Fit 12 gated the enables to the middle of the clock (6.25-18.75 ns): the
	// game's RAM test failed every time - krikzz's top.sv makes CE, WE and the byte enables from the same signals, and
	// they reach their pins 3.85 ns apart, so the chip saw a write of 8.65 ns (measured, we2.tcl). Fit 13: the gate
	// from 2.5 to 17.5 ns (the PLL's second output, 2.5 ns late, 60 % high): CE low 10.5-25.5, WE low 14.35-29.55,
	// all three low for 11.15 ns; the address stands from 10.4 to 30.9 ns.
	wire clk40q = clk40_v[1];
	reg wg_p = 1'b0, wg_n = 1'b0;
	always @(posedge clk40q) wg_p <= ~wg_p;
	always @(negedge clk40q) wg_n <= wg_p;
	wire wgate = wg_p ^ wg_n;

	// the cart's reset into the core's clock
	reg [2:0] rst_s;
	always @(posedge clk40) rst_s <= {rst_s[1:0], mai.map_rst | mai.sys_rst | !pll_locked};

	// ---- the core
	wire [15:0] w_do; wire w_ours, w_armed, w_on;
	wire [1:0] gr;
	// the 68000 or an SH2 reading the cart's ROM (not the window): the chip's pins are the mapper's from two clocks of
	// 40 MHz on (gr: 50 ns), the core reads its word again (m92_psram.sv). Their code is in RAM once the core runs (docs/07): this is the interrupts'
	// jump table, MD+'s registers and the like - a few reads a frame.
	wire sys0 = mout_ssf.rom0.oe | mout_ssf.rom0.we_lo | mout_ssf.rom0.we_hi;
	wire sys1 = (mout_ssf.rom1.oe | mout_ssf.rom1.we_lo | mout_ssf.rom1.we_hi) & !w_ours;
	wire [17:0] sr_a; wire [15:0] sr_dq; wire sr_oe_d, sr_we_n; wire [1:0] sr_be_n;
	wire [22:0] p0_a, p1_a; wire p0_oe, p1_oe;
	m92_cart_top m92(
		.clk_sys(clk40), .reset(rst_s[2]),
		.bus_addr(rom_addr), .bus_ce(!cpu.ce_lo), .bus_oe(!cpu.oe), .bus_we(!cpu.we_lo | !cpu.we_hi), .bus_data(cpu.data),
		.map_do(w_do), .ours(w_ours), .armed(w_armed), .on(w_on),
		.ce_pix(), .R(), .G(), .B(), .HSync(), .VSync(), .HBlank(), .VBlank(), .snd_cmd(), .snd_wr(),
		.sram_a(sr_a), .sram_dq_o(sr_dq), .sram_dq_oe(sr_oe_d), .sram_we_n(sr_we_n), .sram_be_n(sr_be_n), .sram_dq_i(mai.sram_do),
		.ps0_addr(p0_a), .ps0_oe(p0_oe), .ps0_dato(mai.rom0_do),
		.ps1_addr(p1_a), .ps1_oe(p1_oe), .ps1_dato(mai.rom1_do),
		.ps_steal({sys1, sys0}), .ps_grant(gr)
	);


	MemCtrl c_rom0, c_rom1, c_sram;
	always_comb begin
		c_rom0.addr = p0_a; c_rom0.dati = 16'd0; c_rom0.oe = p0_oe; c_rom0.we_lo = 1'b0; c_rom0.we_hi = 1'b0;
		c_rom1.addr = p1_a; c_rom1.dati = 16'd0; c_rom1.oe = p1_oe; c_rom1.we_lo = 1'b0; c_rom1.we_hi = 1'b0;
		c_sram.addr = {4'd0, sr_a, 1'b0}; c_sram.dati = sr_dq; c_sram.oe = sr_we_n;
		c_sram.we_lo = !sr_we_n & !sr_be_n[0] & wgate; c_sram.we_hi = !sr_we_n & !sr_be_n[1] & wgate;
	end

	always_comb begin
		mout = mout_ssf;
		if (w_ours) mout.map_do = w_do;
		if (w_on) begin
			mout.rom0 = gr[0] ? mout_ssf.rom0 : c_rom0;
			mout.rom1 = gr[1] ? mout_ssf.rom1 : c_rom1;
			mout.sram = c_sram;
		end
	end
endmodule
