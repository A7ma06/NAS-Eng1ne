# Place and route the engine on a Nexys Video part and check its timing.
#   vivado -mode batch -source hw/vivado/timing.tcl
#   vivado -mode batch -source hw/vivado/timing.tcl -tclargs 180
# Or in the Vivado GUI: Tools > Run Tcl Script.
set mhz 200
if {[info exists argv] && [llength $argv]} {set mhz [lindex $argv 0]}

set root [file normalize [file join [file dirname [info script]] .. ..]]
set out [file join $root build "timing_${mhz}_[clock format [clock seconds] -format %Y%m%d_%H%M%S]"]
file mkdir $out

create_project engine $out -part xc7a200tsbg484-1
foreach name {message_parser order_store order_manager bbo_engine market_top} {
    add_files -norecurse [file join $root hw rtl $name.sv]
}
set_property top market_top [current_fileset]

# The clock buffer location gives Vivado a realistic clock delay.
set xdc [file join $out engine.xdc]
set f [open $xdc w]
puts $f "create_clock -name clk -period [format %.3f [expr {1000.0/$mhz}]] \[get_ports clk\]"
puts $f "set_property HD.CLK_SRC BUFGCTRL_X0Y0 \[get_ports clk\]"
close $f
add_files -fileset constrs_1 -norecurse $xdc

# Out of context: the engine is a block with no board pins.
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} -value {-mode out_of_context} -objects [get_runs synth_1]
set_property strategy Performance_Explore [get_runs impl_1]

launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1
open_run impl_1

report_timing_summary -file [file join $out timing.rpt]
report_utilization -file [file join $out utilisation.rpt]
report_route_status -file [file join $out route.rpt]

set setup [get_property STATS.WNS [get_runs impl_1]]
set hold [get_property STATS.WHS [get_runs impl_1]]
puts "$mhz MHz | setup slack $setup ns | hold slack $hold ns | reports in $out"
if {$setup < 0 || $hold < 0} {error "Timing not met at $mhz MHz"}
