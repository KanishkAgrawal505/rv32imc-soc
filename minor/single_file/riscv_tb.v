// ============================================================
// Testbench — FOR SIMULATION ONLY
// DO NOT add this file to Quartus
//
// Command to simulate:
//   iverilog -o sim riscv_top.v riscv_tb.v && vvp sim
// ============================================================
`timescale 1ns/1ps

module riscv_tb;

reg        clk, rst_n;
reg [4:0]  reg_sel;
wire [31:0] dbg_pc, dbg_alu_result, dbg_reg_out;

// Clock
initial clk = 0;
always #5 clk = ~clk;

// DUT
riscv_sc dut (
    .clk           (clk),
    .rst_n         (rst_n),
    .reg_sel       (reg_sel),
    .dbg_pc        (dbg_pc),
    .dbg_alu_result(dbg_alu_result),
    .dbg_reg_out   (dbg_reg_out)
);

// Waveform dump
initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, riscv_tb);
end

// Stimulus
initial begin
    rst_n   = 0;
    reg_sel = 5'd1; // watch x1
    @(posedge clk); #1;
    @(posedge clk); #1;
    rst_n = 1;

    repeat (200) begin
        @(posedge clk); #1;
        $display("PC=%08h  INSTR=%08h  ALU=%08h  x1=%08h",
                  dbg_pc, dut.instr, dbg_alu_result, dut.regs[1]);
    end

    $display("\n=== Final register values ===");
    $display("x1  = %0d (should be 55)", dut.regs[1]);
    $display("x2  = %0d (should be 89)", dut.regs[2]);
    $display("x10 = %0d (should be  0 counter done)", dut.regs[10]);
    $display("\n=== Simulation complete ===");
    $finish;
end

endmodule
// already has endmodule - need to check dmem
