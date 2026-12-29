// ============================================================
// Branch Condition Unit
// Evaluates BEQ, BNE, BLT, BGE, BLTU, BGEU
// ============================================================
module branch_unit (
    input  [31:0] rs1, rs2,
    input  [ 2:0] funct3,
    input         branch,       // is this a branch instruction?
    output        branch_taken  // high = take the branch
);

wire eq   = (rs1 == rs2);
wire lt   = ($signed(rs1) < $signed(rs2));
wire ltu  = (rs1 < rs2);

reg  cond;
always @(*) begin
    case (funct3)
        3'b000: cond =  eq;   // BEQ
        3'b001: cond = ~eq;   // BNE
        3'b100: cond =  lt;   // BLT
        3'b101: cond = ~lt;   // BGE
        3'b110: cond =  ltu;  // BLTU
        3'b111: cond = ~ltu;  // BGEU
        default: cond = 1'b0;
    endcase
end

assign branch_taken = branch & cond;

endmodule
