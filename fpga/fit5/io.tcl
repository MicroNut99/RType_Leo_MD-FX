# the pins' timing of a built fit: quartus_sta -t io.tcl <out file>, in the project's folder (docs/21, 22)
project_open mega-pro
create_timing_netlist
read_sdc
update_timing_netlist
set f [lindex $quartus(args) 0]
report_datasheet -file $f
project_close
