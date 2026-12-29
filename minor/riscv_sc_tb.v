// ============================================================
// Testbench — Single-Cycle RV32I CPU
// Run with: iverilog -o sim alu.v reg_file.v imm_gen.v control_unit.v branch_unit.v instr_mem.v data_mem.v riscv_sc.v riscv_sc_tb.v && vvp sim
// ============================================================
`timescale 1ns/1ps

module riscv_sc_tb;

reg  clk, rst_n;
wire [31:0] dbg_pc, dbg_instr, dbg_alu_result;

// ---- Clock: 10 ns period ----
initial clk = 0;
always  #5 clk = ~clk;

// ---- DUT ----
riscv_sc dut (
    .clk           (clk),
    .rst_n         (rst_n),
    .dbg_pc        (dbg_pc),
    .dbg_instr     (dbg_instr),
    .dbg_alu_result(dbg_alu_result)
);

// ---- Dump waveforms ----
initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, riscv_sc_tb);
end

// ---- Stimulus ----
initial begin
    rst_n = 0;
    @(posedge clk); #1;
    @(posedge clk); #1;
    rst_n = 1;

    // Run for 200 cycles, printing state each cycle
    repeat (200) begin
        @(posedge clk); #1;
        $display("PC=%08h  INSTR=%08h  ALU=%08h",
                  dbg_pc, dbg_instr, dbg_alu_result);
    end

    $display("\n=== Simulation complete ===");
    $finish;
end

// ---- Optional register dump ----
// Uncomment to dump all 32 registers at the end
// initial begin
//   #2050;
//   $display("--- Register file dump ---");
//   for (integer i = 0; i < 32; i = i + 1)
//       $display("x%0d = %08h", i, dut.rf.regs[i]);
// end

endmodule
