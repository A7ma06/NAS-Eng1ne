# With the board programmed: hold CPU RESET, run this, wait 2 seconds, let go.
set ila [get_hw_ilas hw_ila_1]
set_property CONTROL.TRIGGER_POSITION 32 $ila
set_property TRIGGER_COMPARE_VALUE eq1'b1 [get_hw_probes accept_event -of_objects $ila]
run_hw_ila $ila
wait_on_hw_ila $ila
display_hw_ila_data [upload_hw_ila_data $ila]
set csv [file join [get_property DIRECTORY [current_project]] capture.csv]
write_hw_ila_data -force -csv_file $csv [current_hw_ila_data]
puts "Saved $csv"
