// ============================================================
// RV32M Extension — MUL / MULH / MULHSU / MULHU
//                   DIV / DIVU / REM / REMU
// Single-cycle combinational (suitable for small FPGAs with
// DSP blocks; for timing-critical designs add pipelining)
// ============================================================
module mext_unit (
    input  [31:0] rs1, rs2,
    input  [ 2:0] funct3,
    output reg [31:0] result
);

// Signed/unsigned helpers
wire signed [31:0] s_rs1 = rs1;
wire signed [31:0] s_rs2 = rs2;

wire signed [63:0] mul_ss = s_rs1 * s_rs2;              // signed × signed
wire        [63:0] mul_uu = rs1   * rs2;                 // unsigned × unsigned
wire        [63:0] mul_su = {{32{rs1[31]}}, rs1} * {32'b0, rs2}; // MULHSU: rs1 signed, rs2 unsigned

// Division by zero and overflow handling
// RISC-V spec: divide by zero → quotient = -1 / 0xFFFFFFFF, rem = dividend
// Overflow (INT_MIN / -1) → quotient = INT_MIN, rem = 0
localparam INT_MIN = 32'h8000_0000;
wire div_by_zero  = (rs2 == 32'b0);
wire div_overflow = (rs1 == INT_MIN) && (rs2 == 32'hFFFF_FFFF);

// Kept separate so that no unsigned operand makes these unsigned
wire signed [31:0] quot_s = s_rs1 / s_rs2;
wire signed [31:0] rem_s  = s_rs1 % s_rs2;

wire [31:0] div_result_s = div_by_zero  ? 32'hFFFF_FFFF :
                           div_overflow ? INT_MIN : quot_s;

wire        [31:0] divu_result   = div_by_zero  ? 32'hFFFF_FFFF : (rs1 / rs2);

wire [31:0] rem_result_s = div_by_zero  ? rs1 :
                           div_overflow ? 32'd0 : rem_s;

wire        [31:0] remu_result   = div_by_zero  ? rs1           : (rs1 % rs2);

always @(*) begin
    case (funct3)
        3'b000: result = mul_ss[31: 0];            // MUL    (lower 32)
        3'b001: result = mul_ss[63:32];            // MULH   (upper 32, signed)
        3'b010: result = mul_su[63:32];            // MULHSU (upper 32, signed×unsigned)
        3'b011: result = mul_uu[63:32];            // MULHU  (upper 32, unsigned)
        3'b100: result = div_result_s;             // DIV
        3'b101: result = divu_result;              // DIVU
        3'b110: result = rem_result_s;             // REM
        3'b111: result = remu_result;              // REMU
        default: result = 32'b0;
    endcase
end

endmodule
