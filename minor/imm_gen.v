// ============================================================
// Immediate Generator — RV32I
// Decodes I / S / B / U / J type immediate fields
// ============================================================
module imm_gen (
    input  [31:0] instr,
    input  [ 2:0] imm_sel,  // selects immediate type
    output reg [31:0] imm
);

// imm_sel encodings
localparam IMM_I = 3'd0;
localparam IMM_S = 3'd1;
localparam IMM_B = 3'd2;
localparam IMM_U = 3'd3;
localparam IMM_J = 3'd4;

always @(*) begin
    case (imm_sel)
        IMM_I: imm = {{20{instr[31]}}, instr[31:20]};

        IMM_S: imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};

        IMM_B: imm = {{19{instr[31]}}, instr[31], instr[7],
                       instr[30:25], instr[11:8], 1'b0};

        IMM_U: imm = {instr[31:12], 12'b0};

        IMM_J: imm = {{11{instr[31]}}, instr[31], instr[19:12],
                       instr[20], instr[30:21], 1'b0};

        default: imm = 32'b0;
    endcase
end

endmodule
