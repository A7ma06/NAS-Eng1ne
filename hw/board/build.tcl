# Build the 48-order board test at 200 MHz for the Nexys Video.
#   vivado -mode batch -source hw/board/build.tcl
# Or in the Vivado GUI: Tools > Run Tcl Script.
set root [file normalize [file join [file dirname [info script]] .. ..]]
set out [file join $root build board_[clock format [clock seconds] -format %Y%m%d_%H%M%S]]
file mkdir $out

create_project board $out -part xc7a200tsbg484-1
foreach name {message_parser order_store order_manager bbo_engine market_top} {
    add_files -norecurse [file join $root hw rtl $name.sv]
}
add_files -norecurse [file join $root hw board replay48.sv]
add_files -norecurse [file join $root hw board board_top.sv]
add_files -fileset constrs_1 [file join $root hw board nexys_video.xdc]

# The ILA records the test as it runs on the board.
create_ip -name ila -vendor xilinx.com -library ip -module_name market_ila
set_property CONFIG.C_NUM_OF_PROBES 5 [get_ips market_ila]
set_property -dict [list CONFIG.C_DATA_DEPTH 2048 CONFIG.C_INPUT_PIPE_STAGES 2 \
    CONFIG.C_PROBE0_WIDTH 1 CONFIG.C_PROBE1_WIDTH 1 CONFIG.C_PROBE2_WIDTH 32 \
    CONFIG.C_PROBE3_WIDTH 32 CONFIG.C_PROBE4_WIDTH 140] [get_ips market_ila]
generate_target all [get_ips market_ila]

set_property top board_top [current_fileset]
update_compile_order -fileset sources_1
set_property strategy Performance_Explore [get_runs impl_1]
launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1
open_run impl_1

report_timing_summary -file [file join $out timing.rpt]
report_utilization -hierarchical -file [file join $out utilisation.rpt]
report_route_status -file [file join $out route.rpt]

set setup [get_property STATS.WNS [get_runs impl_1]]
set hold [get_property STATS.WHS [get_runs impl_1]]
puts "200 MHz board build | setup slack $setup ns | hold slack $hold ns"
if {$setup < 0 || $hold < 0} {error "Timing not met. Don't program the board."}

write_debug_probes -force [file join $out board.ltx]
write_bitstream -force [file join $out board.bit]
puts "Ready: board.bit and board.ltx in $out"
