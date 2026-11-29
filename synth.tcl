# 1. Set the Standard Cell Library (UPDATE THIS PATH IN THE LAB)
set_db library /path/to/your/lab/foundry_standard_cell.lib

# 2. Read the RTL files (Do NOT include the testbench here)
read_hdl {apb_interface.v feedback_sync.v pwm_core.v dead_time_gen.v fault_ctrl.v pi_loop.v pwm_top.v}

# 3. Elaborate the top-level module
elaborate pwm_top

# 4. Read the timing constraints
read_sdc constraints.sdc

# 5. Synthesize (Generic -> Mapping -> Optimization)
syn_generic
syn_map
syn_opt

# 6. Generate Reports (Proof for the judges that you met timing/area)
report_timing > reports/timing.rpt
report_area   > reports/area.rpt
report_power  > reports/power.rpt

# 7. Export files for Physical Design (Innovus)
write_hdl > export/pwm_top_netlist.v
write_sdc > export/pwm_top_out.sdc

puts "================================================="
puts "Synthesis Complete! Check reports/timing.rpt"
puts "================================================="