// ============================================================
// Control Unit — RV32I Single-Cycle
// Decodes opcode + funct3 + funct7 into all control signals
// ============================================================
module control_unit (
    input  [ 6:0] opcode,
    input  [ 2:0] funct3,
    input  [ 6:0] funct7,
    // Datapath control outputs
    output reg        reg_write,   // enable RF write
    output reg        mem_read,    // enable data memory read
    output reg        mem_write,   // enable data memory write
    output reg        mem_to_reg,  // 0=ALU→RF, 1=MEM→RF
    output reg        alu_src,     // 0=rs2,  1=immediate
    output reg [ 2:0] imm_sel,     // immediate type
    output reg [ 3:0] alu_ctrl,    // ALU operation
    output reg        branch,      // conditional branch
    output reg        jal,         // JAL
    output reg        jalr,        // JALR
    output reg        lui,         // LUI
    output reg        auipc        // AUIPC
);

// Opcode constants
localparam OP_R      = 7'b0110011; // R-type
localparam OP_I_ALU  = 7'b0010011; // I-type ALU
localparam OP_LOAD   = 7'b0000011;
localparam OP_STORE  = 7'b0100011;
localparam OP_BRANCH = 7'b1100011;
localparam OP_JAL    = 7'b1101111;
localparam OP_JALR   = 7'b1100111;
localparam OP_LUI    = 7'b0110111;
localparam OP_AUIPC  = 7'b0010111;

// ALU control constants (must match alu.v)
localparam ALU_ADD  = 4'b0000;
localparam ALU_SUB  = 4'b0001;
localparam ALU_AND  = 4'b0010;
localparam ALU_OR   = 4'b0011;
localparam ALU_XOR  = 4'b0100;
localparam ALU_SLL  = 4'b0101;
localparam ALU_SRL  = 4'b0110;
localparam ALU_SRA  = 4'b0111;
localparam ALU_SLT  = 4'b1000;
localparam ALU_SLTU = 4'b1001;
localparam ALU_PASSB= 4'b1010;

// Immediate type constants (must match imm_gen.v)
localparam IMM_I = 3'd0;
localparam IMM_S = 3'd1;
localparam IMM_B = 3'd2;
localparam IMM_U = 3'd3;
localparam IMM_J = 3'd4;

always @(*) begin
    // Safe defaults
    reg_write  = 1'b0;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    mem_to_reg = 1'b0;
    alu_src    = 1'b0;
    imm_sel    = IMM_I;
    alu_ctrl   = ALU_ADD;
    branch     = 1'b0;
    jal        = 1'b0;
    jalr       = 1'b0;
    lui        = 1'b0;
    auipc      = 1'b0;

    case (opcode)
        // ---- R-type ----
        OP_R: begin
            reg_write = 1'b1;
            case ({funct7[5], funct3})
                4'b0_000: alu_ctrl = ALU_ADD;   // ADD
                4'b1_000: alu_ctrl = ALU_SUB;   // SUB
                4'b0_111: alu_ctrl = ALU_AND;
                4'b0_110: alu_ctrl = ALU_OR;
                4'b0_100: alu_ctrl = ALU_XOR;
                4'b0_001: alu_ctrl = ALU_SLL;
                4'b0_101: alu_ctrl = ALU_SRL;
                4'b1_101: alu_ctrl = ALU_SRA;
                4'b0_010: alu_ctrl = ALU_SLT;
                4'b0_011: alu_ctrl = ALU_SLTU;
                default : alu_ctrl = ALU_ADD;
            endcase
        end

        // ---- I-type ALU ----
        OP_I_ALU: begin
            reg_write = 1'b1;
            alu_src   = 1'b1;
            imm_sel   = IMM_I;
            case (funct3)
                3'b000: alu_ctrl = ALU_ADD;   // ADDI
                3'b111: alu_ctrl = ALU_AND;   // ANDI
                3'b110: alu_ctrl = ALU_OR;    // ORI
                3'b100: alu_ctrl = ALU_XOR;   // XORI
                3'b001: alu_ctrl = ALU_SLL;   // SLLI
                3'b010: alu_ctrl = ALU_SLT;   // SLTI
                3'b011: alu_ctrl = ALU_SLTU;  // SLTIU
                3'b101: alu_ctrl = funct7[5] ? ALU_SRA : ALU_SRL; // SRAI/SRLI
                default: alu_ctrl = ALU_ADD;
            endcase
        end

        // ---- Load ----
        OP_LOAD: begin
            reg_write  = 1'b1;
            mem_read   = 1'b1;
            mem_to_reg = 1'b1;
            alu_src    = 1'b1;
            imm_sel    = IMM_I;
            alu_ctrl   = ALU_ADD;
        end

        // ---- Store ----
        OP_STORE: begin
            mem_write = 1'b1;
            alu_src   = 1'b1;
            imm_sel   = IMM_S;
            alu_ctrl  = ALU_ADD;
        end

        // ---- Branch ----
        OP_BRANCH: begin
            branch  = 1'b1;
            imm_sel = IMM_B;
            case (funct3)
                3'b000: alu_ctrl = ALU_SUB;   // BEQ
                3'b001: alu_ctrl = ALU_SUB;   // BNE
                3'b100: alu_ctrl = ALU_SLT;   // BLT
                3'b101: alu_ctrl = ALU_SLT;   // BGE
                3'b110: alu_ctrl = ALU_SLTU;  // BLTU
                3'b111: alu_ctrl = ALU_SLTU;  // BGEU
                default: alu_ctrl = ALU_SUB;
            endcase
        end

        // ---- JAL ----
        OP_JAL: begin
            reg_write = 1'b1;
            jal       = 1'b1;
            imm_sel   = IMM_J;
        end

        // ---- JALR ----
        OP_JALR: begin
            reg_write = 1'b1;
            jalr      = 1'b1;
            alu_src   = 1'b1;
            imm_sel   = IMM_I;
            alu_ctrl  = ALU_ADD;
        end

        // ---- LUI ----
        OP_LUI: begin
            reg_write = 1'b1;
            lui       = 1'b1;
            imm_sel   = IMM_U;
            alu_ctrl  = ALU_PASSB;
            alu_src   = 1'b1;
        end

        // ---- AUIPC ----
        OP_AUIPC: begin
            reg_write = 1'b1;
            auipc     = 1'b1;
            imm_sel   = IMM_U;
            alu_ctrl  = ALU_ADD;
            alu_src   = 1'b1;
        end

        default: ; // NOP / unimplemented
    endcase
end

endmodule
