// ============================================================
// RV32C Compressed Instruction Decoder
//
// Detects 16-bit compressed instructions (bits[1:0] != 2'b11)
// and expands them to 32-bit RV32I equivalents before they
// reach the main decoder. Transparent for 32-bit instructions.
//
// Supported RVC subsets: C.ADDI, C.MV, C.ADD, C.LW, C.SW,
//   C.LWSP, C.SWSP, C.LI, C.LUI, C.J, C.JAL, C.JR, C.JALR,
//   C.BEQZ, C.BNEZ, C.ADDI4SPN, C.ADDI16SP, C.SLLI,
//   C.SRLI, C.SRAI, C.ANDI, C.SUB, C.XOR, C.OR, C.AND
// ============================================================
module c_decoder (
    input  [31:0] raw_instr,   // raw 32-bit fetch (may contain a 16-bit instr)
    output [31:0] instr,       // expanded 32-bit instruction
    output        is_compressed // 1 = was a 16-bit instruction (PC += 2)
);

wire [15:0] ci = raw_instr[15:0];   // compressed instruction word

// compressed if bits[1:0] != 11
assign is_compressed = (ci[1:0] != 2'b11);

// ---- Decode fields common in RVC ----
wire [2:0] funct3  = ci[15:13];
wire [1:0] op      = ci[1:0];

// CL/CS/CB/CJ register mappings (x8–x15)
wire [4:0] rdc   = {2'b01, ci[ 4: 2]};   // rd' / rs2' (bits 4:2)
wire [4:0] rs1c  = {2'b01, ci[ 9: 7]};   // rs1' (bits 9:7)

// CI / CSS / CR source/dest
wire [4:0] rd_ci  = ci[11: 7];
wire [4:0] rs2_ci = ci[ 6: 2];

// ---- Immediate reconstruction ----
// CL/CS offset (LW/SW): zero-extended, word-aligned
wire [31:0] imm_cls = {25'b0, ci[5], ci[12:10], ci[6], 2'b00};

// CSS store offset (SWSP)
wire [31:0] imm_css = {24'b0, ci[8:7], ci[12:9], 2'b00};

// CISP (LWSP)
wire [31:0] imm_cisp= {24'b0, ci[3:2], ci[12], ci[6:4], 2'b00};

// CI signed imm (ADDI, LI, SLLI, SRLI, SRAI)
wire [31:0] imm_ci  = {{26{ci[12]}}, ci[12], ci[6:2]};

// CIB signed imm (ADDI16SP)
wire [31:0] imm_cib = {{22{ci[12]}}, ci[12], ci[4:3], ci[5], ci[2], ci[6], 4'b0};

// CIW imm (ADDI4SPN): zero-extended, byte-scaled
wire [31:0] imm_ciw = {22'b0, ci[10:7], ci[12:11], ci[5], ci[6], 2'b00};

// CJ signed offset
wire [31:0] imm_cj  = {{20{ci[12]}}, ci[12], ci[8], ci[10:9], ci[6],
                         ci[7], ci[2], ci[11], ci[5:3], 1'b0};

// CB signed offset
wire [31:0] imm_cb  = {{23{ci[12]}}, ci[12], ci[6:5], ci[2], ci[11:10], ci[4:3], 1'b0};

// ---- Expansion logic ----
reg [31:0] expanded;

always @(*) begin
    expanded = 32'h0000_0013; // default NOP

    case (op)
        // ---- Quadrant 00 ----
        2'b00: case (funct3)
            3'b000: // C.ADDI4SPN → addi rdc, x2, imm
                expanded = {imm_ciw[11:0], 5'd2, 3'b000, rdc, 7'b0010011};

            3'b010: // C.LW → lw rdc, imm(rs1c)
                expanded = {imm_cls[11:0], rs1c, 3'b010, rdc, 7'b0000011};

            3'b110: // C.SW → sw rs2c, imm(rs1c)
                expanded = {imm_cls[11:5], rdc, rs1c, 3'b010,
                             imm_cls[4:0], 7'b0100011};

            default: expanded = 32'h0000_0013;
        endcase

        // ---- Quadrant 01 ----
        2'b01: case (funct3)
            3'b000: // C.ADDI → addi rd, rd, imm
                expanded = {imm_ci[11:0], rd_ci, 3'b000, rd_ci, 7'b0010011};

            3'b001: // C.JAL → jal x1, offset  (RV32 only)
                expanded = {imm_cj[20], imm_cj[10:1], imm_cj[11],
                             imm_cj[19:12], 5'd1, 7'b1101111};

            3'b010: // C.LI → addi rd, x0, imm
                expanded = {imm_ci[11:0], 5'd0, 3'b000, rd_ci, 7'b0010011};

            3'b011: begin
                if (rd_ci == 5'd2) // C.ADDI16SP → addi x2, x2, imm
                    expanded = {imm_cib[11:0], 5'd2, 3'b000, 5'd2, 7'b0010011};
                else               // C.LUI → lui rd, imm
                    expanded = {imm_ci[19:0] + 20'h0, rd_ci, 7'b0110111};
                    // Note: C.LUI imm is bits[17:12] of U-imm
            end

            3'b100: begin
                case (ci[11:10])
                    2'b00: // C.SRLI → srli rs1c, rs1c, shamt
                        expanded = {7'b0000000, imm_ci[4:0], rs1c, 3'b101, rs1c, 7'b0010011};
                    2'b01: // C.SRAI → srai rs1c, rs1c, shamt
                        expanded = {7'b0100000, imm_ci[4:0], rs1c, 3'b101, rs1c, 7'b0010011};
                    2'b10: // C.ANDI → andi rs1c, rs1c, imm
                        expanded = {imm_ci[11:0], rs1c, 3'b111, rs1c, 7'b0010011};
                    2'b11: begin
                        case (ci[6:5])
                            2'b00: expanded = {7'b0100000, rdc, rs1c, 3'b000, rs1c, 7'b0110011}; // C.SUB
                            2'b01: expanded = {7'b0000000, rdc, rs1c, 3'b100, rs1c, 7'b0110011}; // C.XOR
                            2'b10: expanded = {7'b0000000, rdc, rs1c, 3'b110, rs1c, 7'b0110011}; // C.OR
                            2'b11: expanded = {7'b0000000, rdc, rs1c, 3'b111, rs1c, 7'b0110011}; // C.AND
                        endcase
                    end
                endcase
            end

            3'b101: // C.J → jal x0, offset
                expanded = {imm_cj[20], imm_cj[10:1], imm_cj[11],
                             imm_cj[19:12], 5'd0, 7'b1101111};

            3'b110: // C.BEQZ → beq rs1c, x0, offset
                expanded = {imm_cb[12], imm_cb[10:5], 5'd0, rs1c,
                             3'b000, imm_cb[4:1], imm_cb[11], 7'b1100011};

            3'b111: // C.BNEZ → bne rs1c, x0, offset
                expanded = {imm_cb[12], imm_cb[10:5], 5'd0, rs1c,
                             3'b001, imm_cb[4:1], imm_cb[11], 7'b1100011};

            default: expanded = 32'h0000_0013;
        endcase

        // ---- Quadrant 10 ----
        2'b10: case (funct3)
            3'b000: // C.SLLI → slli rd, rd, shamt
                expanded = {7'b0000000, imm_ci[4:0], rd_ci, 3'b001, rd_ci, 7'b0010011};

            3'b010: // C.LWSP → lw rd, imm(x2)
                expanded = {imm_cisp[11:0], 5'd2, 3'b010, rd_ci, 7'b0000011};

            3'b100: begin
                if (ci[12] == 0) begin
                    if (rs2_ci == 5'd0) // C.JR → jalr x0, rs1, 0
                        expanded = {12'd0, rd_ci, 3'b000, 5'd0, 7'b1100111};
                    else               // C.MV → add rd, x0, rs2
                        expanded = {7'b0000000, rs2_ci, 5'd0, 3'b000, rd_ci, 7'b0110011};
                end else begin
                    if (rs2_ci == 5'd0) // C.JALR → jalr x1, rs1, 0
                        expanded = {12'd0, rd_ci, 3'b000, 5'd1, 7'b1100111};
                    else               // C.ADD → add rd, rd, rs2
                        expanded = {7'b0000000, rs2_ci, rd_ci, 3'b000, rd_ci, 7'b0110011};
                end
            end

            3'b110: // C.SWSP → sw rs2, imm(x2)
                expanded = {imm_css[11:5], rs2_ci, 5'd2, 3'b010,
                             imm_css[4:0], 7'b0100011};

            default: expanded = 32'h0000_0013;
        endcase

        default: expanded = 32'h0000_0013;
    endcase
end

// Output: pass through 32-bit instruction unchanged,
// or substitute expanded compressed instruction
assign instr = is_compressed ? expanded : raw_instr;

endmodule
