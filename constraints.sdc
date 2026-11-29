# Define the 100 MHz system clock (10.0 ns period)
create_clock -name sys_clk -period 10.0 [get_ports clk]

# Add a slight uncertainty to model clock jitter and skew
set_clock_uncertainty 0.5 [get_clocks sys_clk]

# Set I/O delays (Assume external signals take 2ns to arrive/leave)
set_input_delay 2.0 -clock sys_clk [all_inputs]
set_output_delay 2.0 -clock sys_clk [all_outputs]

# The reset is asynchronous, so we don't want the tool trying to optimize its timing path
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports fault_in]
set_false_path -from [get_ports over_current]