# sram_locs.tcl (R-Type Leo MD-FX docs/29): run by quartus_sta in a built project; writes, for every register that drives an
# SRAM pin (SRM_*) or takes an SRAM data pin, a set_location_assignment at the place the fitter gave it - to put a new
# build's SRAM registers where fit 10b had them (the pins' timing then follows fit 10b's, not the seed's).
# quartus_sta -t sram_locs.tcl <project> <out.qsf>
set proj [lindex $quartus(args) 0]; set out [lindex $quartus(args) 1]
project_open $proj -revision $proj
create_timing_netlist
read_sdc
update_timing_netlist
set f [open $out w]
set seen [dict create]
proc emit {f k} {
    upvar seen seen
    set n [get_node_info -name $k]
    if {[dict exists $seen $n]} return
    dict set seen $n 1
    if {[catch {get_node_info -location $k} loc]} return
    if {$loc eq "" || [string match "PIN_*" $loc] || [string match "IOIBUF*" $loc] || [string match "IOOBUF*" $loc]} return
    puts $f "set_location_assignment $loc -to \"$n\""
}
foreach_in_collection p [get_ports {SRM_*}] {
    foreach_in_collection k [get_fanins $p] { emit $f $k }
    foreach_in_collection k [get_fanouts $p] { emit $f $k }
}
close $f
project_close
