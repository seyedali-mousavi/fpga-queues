set_param general.maxThreads 4
read_verilog -sv scheduler.sv
synth_design -top output_scheduler -part xc7z010clg400-1 -mode out_of_context
create_clock -name fabric -period 10.000 [get_ports clk]
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -file scheduler_timing.rpt
report_utilization -file scheduler_utilization.rpt
puts "GATE_OOC setup=[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] hold=[get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]"
