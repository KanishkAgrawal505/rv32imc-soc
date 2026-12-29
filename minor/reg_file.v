// ============================================================
// Register File — 32 × 32-bit, x0 hardwired to 0
// One write port (WB stage), two read ports (ID stage)
// ============================================================
module reg_file (
    input         clk,
    input         we,          // write enable
    input  [ 4:0] rs1, rs2,   // read addresses
    input  [ 4:0] rd,          // write address
    input  [31:0] wd,          // write data
    output [31:0] rd1, rd2     // read data
);

reg [31:0] regs [0:31];

integer i;
initial begin
    for (i = 0; i < 32; i = i + 1)
        regs[i] = 32'b0;
end

// Synchronous write (x0 always stays 0)
always @(posedge clk) begin
    if (we && rd != 5'b0)
        regs[rd] <= wd;
end

// Asynchronous read; x0 always reads as 0
assign rd1 = (rs1 == 5'b0) ? 32'b0 : regs[rs1];
assign rd2 = (rs2 == 5'b0) ? 32'b0 : regs[rs2];

endmodule
