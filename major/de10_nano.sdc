# ============================================================
# Timing Constraints (SDC) — DE10-Nano RV32IMC SoC
# ============================================================

# 50 MHz system clock (20 ns period)
create_clock -name {clk} -period 20.000 -waveform {0.000 10.000} [get_ports {FPGA_CLK1_50}]

# Input/Output delay budgets
set_input_delay  -clock clk  3.0 [get_ports {SW[*] KEY[*] UART_RX GPIO_0[*]}]
set_output_delay -clock clk  3.0 [get_ports {LED[*] UART_TX GPIO_0[*]}]

# Cut paths from async reset to all registers (it's synchronously qualified)
set_false_path -from [get_registers {rst_cnt[*]}]
