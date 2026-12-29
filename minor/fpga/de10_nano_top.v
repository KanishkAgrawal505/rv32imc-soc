// ============================================================
// DE10-Nano Top-Level Wrapper — RV32I Single-Cycle CPU
//
// ---- Hardware controls ----
//   SW[9]      : 0 = free-run at 50 MHz
//                1 = single-step mode (KEY[0] advances one cycle)
//   SW[8]      : 0 = show register value on LEDs
//                1 = show PC[9:2] on LEDs  (word address, 8 bits)
//   SW[4:0]    : register number to display (x0-x31)
//   KEY[0]     : single-step clock (press once = one instruction)
//   KEY[1]     : active-low reset
//
// ---- LED meaning ----
//   SW[8]=0 : LED[7:0] = regs[ SW[4:0] ][7:0]   (low byte of register)
//   SW[8]=1 : LED[7:0] = PC[9:2]                 (which instruction word)
// ============================================================


module de10_nano_top (
    input        FPGA_CLK1_50,
    input  [1:0] KEY,       // active-low push buttons
    input  [9:0] SW,        // slide switches
    output [7:0] LED        // user LEDs
);

// ----------------------------------------------------------------
// Reset — KEY[1] active-low, hold low for 8 cycles on power-up
// ----------------------------------------------------------------
reg [3:0] por_cnt = 4'b0;
wire      rst_n   = KEY[1] & por_cnt[3];

always @(posedge FPGA_CLK1_50)
    if (!por_cnt[3]) por_cnt <= por_cnt + 1;

// ----------------------------------------------------------------
// Single-step clock — debounced rising-edge detector on KEY[0]
// KEY[0] is active-low: released=1, pressed=0
// We want one clock pulse per button PRESS (1→0 edge)
// ----------------------------------------------------------------
reg [2:0] key_sync;
always @(posedge FPGA_CLK1_50)
    key_sync <= {key_sync[1:0], KEY[0]};

// key_sync[2]=old, key_sync[1]=new; falling edge = was 1, now 0
wire key_pressed = key_sync[2] & ~key_sync[1];

// Single-step pulse: one 50 MHz cycle wide
reg step_pulse;
always @(posedge FPGA_CLK1_50 or negedge rst_n)
    if (!rst_n) step_pulse <= 0;
    else        step_pulse <= key_pressed;

// Clock mux: SW[9]=1 → single-step, SW[9]=0 → 50 MHz free-run
// Use a clock-gating style register to avoid glitches
reg gated_clk;
always @(posedge FPGA_CLK1_50 or negedge rst_n) begin
    if (!rst_n)         gated_clk <= 0;
    else if (!SW[9])    gated_clk <= ~gated_clk;   // free-run toggle
    else                gated_clk <= step_pulse;    // single step
end

wire cpu_clk = SW[9] ? step_pulse : FPGA_CLK1_50;

// ----------------------------------------------------------------
// CPU instance
// ----------------------------------------------------------------
wire [31:0] dbg_pc, dbg_instr, dbg_alu_result;

riscv_sc cpu (
    .clk           (cpu_clk),
    .rst_n         (rst_n),
    .dbg_pc        (dbg_pc),
    .dbg_instr     (dbg_instr),
    .dbg_alu_result(dbg_alu_result)
);

// ----------------------------------------------------------------
// Register file readout — tap directly into reg_file
// SW[4:0] selects which register to display
// ----------------------------------------------------------------
wire [4:0]  reg_sel  = SW[4:0];
wire [31:0] reg_data = cpu.rf.regs[reg_sel];

// ----------------------------------------------------------------
// LED mux
//   SW[8]=0 → low byte of selected register
//   SW[8]=1 → PC word address (PC[9:2]), shows which instruction
// ----------------------------------------------------------------
assign LED = SW[8] ? dbg_pc[9:2]      // PC display mode
                   : reg_data[7:0];   // register display mode

endmodule
