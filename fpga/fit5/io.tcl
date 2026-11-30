# the pins' timing of a built fit: quartus_sta -t io.tcl <out file>, in the project's folder (docs/21, 22)
project_open mega-pro
create_timing_netlist
read_sdc
update_timing_netlist
set f [lindex $quartus(args) 0]
report_datasheet -file $f
# the write gate's own paths (docs/22): when CE, WE and the byte enables reach their pins
set c40 [get_clocks {*pll_inst*clk\[0\]}]
set_output_delay -clock $c40 -max 0.0 [get_ports {SRM_WEn SRM_CEn SRM_LBn SRM_UBn}]
set_output_delay -clock $c40 -min 0.0 [get_ports {SRM_WEn SRM_CEn SRM_LBn SRM_UBn}]
update_timing_netlist
foreach r {*wg_p* *wg_n*} { foreach p {SRM_WEn SRM_CEn SRM_LBn SRM_UBn} {
  report_timing -setup -from [get_registers $r] -to [get_ports $p] -npaths 1 -detail summary -file $f -append
  report_timing -hold -from [get_registers $r] -to [get_ports $p] -npaths 1 -detail summary -file $f -append } }
report_timing -setup -from [get_registers {*cart_sram|sram_we_n*}] -to [get_ports SRM_WEn] -npaths 1 -detail summary -file $f -append
report_timing -hold -from [get_registers {*cart_sram|sram_we_n*}] -to [get_ports SRM_WEn] -npaths 1 -detail summary -file $f -append
project_close
