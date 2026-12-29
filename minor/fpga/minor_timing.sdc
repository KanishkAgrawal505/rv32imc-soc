# ============================================================
# Timing Constraints — Minor Project (de10_nano_top)
# ============================================================

# 50 MHz main clock
create_clock -name {clk50} -period 20.000 [get_ports {FPGA_CLK1_50}]

# Single-step path (combinational from KEY[0]) — relax timing
set_false_path -from [get_ports {KEY[*]}]
set_false_path -from [get_ports {SW[*]}]
set_false_path -to   [get_ports {LED[*]}]
