# regs_locs.tcl (R-Type Leo MD-FX docs/33): run by quartus_sta in a built project; writes a set_location_assignment for
# every register at the place the fitter gave it - to build a new core with a known-good core's placement.
# quartus_sta -t regs_locs.tcl <project> <out.qsf>
set proj [lindex $quartus(args) 0]; set out [lindex $quartus(args) 1]
project_open $proj -revision $proj
create_timing_netlist
read_sdc
update_timing_netlist
set f [open $out w]
set n 0
foreach_in_collection r [get_registers -nowarn *] {
    if {[catch {get_node_info -location $r} loc]} continue
    if {$loc eq "" || ![string match "FF_*" $loc]} continue
    puts $f "set_location_assignment $loc -to \"[get_node_info -name $r]\""
    incr n
}
close $f
puts "regs_locs: $n registers placed"
project_close
