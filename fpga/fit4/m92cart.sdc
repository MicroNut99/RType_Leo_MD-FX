# R-Type Leo MD-FX fit 4: one clock, clk_sys 40 MHz (the core's clk_ram is clk_sys on the cart)
create_clock -name clk_sys -period 25.000 [get_ports clk_sys]
derive_clock_uncertainty
