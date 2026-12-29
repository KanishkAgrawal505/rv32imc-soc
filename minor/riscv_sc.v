// ============================================================
// Top-Level: Single-Cycle RV32I CPU
//
// Datapath summary:
//   PC → InstrMem → Decode → RF/ImmGen → ALU → DataMem → RF
//
// All control signals come from control_unit.v
// Branch condition from branch_unit.v
// ============================================================

module riscv_sc (
    input  clk,
    input  rst_n,              // active-low reset
    // Debug / observation ports
    output [31:0] dbg_pc,
    output [31:0] dbg_instr,
    output [31:0] dbg_alu_result
);

// ----------------------------------------------------------------
// Program Counter
// ----------------------------------------------------------------
reg [31:0] pc;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= 32'h0000_0000;
    else        pc <= pc_next;
end

// ----------------------------------------------------------------
// Instruction Fetch
// ----------------------------------------------------------------
wire [31:0] instr;
instr_mem imem (.pc(pc), .instr(instr));

// ----------------------------------------------------------------
// Decode fields
// ----------------------------------------------------------------
wire [ 6:0] opcode = instr[ 6: 0];
wire [ 4:0] rd     = instr[11: 7];
wire [ 2:0] funct3 = instr[14:12];
wire [ 4:0] rs1    = instr[19:15];
wire [ 4:0] rs2    = instr[24:20];
wire [ 6:0] funct7 = instr[31:25];

// ----------------------------------------------------------------
// Control Unit
// ----------------------------------------------------------------
wire        reg_write, mem_read, mem_write, mem_to_reg;
wire        alu_src, branch, jal, jalr, lui, auipc;
wire [ 2:0] imm_sel;
wire [ 3:0] alu_ctrl;

control_unit cu (
    .opcode    (opcode),
    .funct3    (funct3),
    .funct7    (funct7),
    .reg_write (reg_write),
    .mem_read  (mem_read),
    .mem_write (mem_write),
    .mem_to_reg(mem_to_reg),
    .alu_src   (alu_src),
    .imm_sel   (imm_sel),
    .alu_ctrl  (alu_ctrl),
    .branch    (branch),
    .jal       (jal),
    .jalr      (jalr),
    .lui       (lui),
    .auipc     (auipc)
);

// ----------------------------------------------------------------
// Immediate Generator
// ----------------------------------------------------------------
wire [31:0] imm;
imm_gen igen (.instr(instr), .imm_sel(imm_sel), .imm(imm));

// ----------------------------------------------------------------
// Register File
// ----------------------------------------------------------------
wire [31:0] rf_rd1, rf_rd2, rf_wd;
wire        rf_we = reg_write;

reg_file rf (
    .clk (clk),
    .we  (rf_we),
    .rs1 (rs1),
    .rs2 (rs2),
    .rd  (rd),
    .wd  (rf_wd),
    .rd1 (rf_rd1),
    .rd2 (rf_rd2)
);

// ----------------------------------------------------------------
// ALU
// ----------------------------------------------------------------
// For AUIPC: ALU computes PC + IMM
// For JALR / R / I : ALU computes rs1 OP rs2/imm
// For LUI  : ALU passes imm (PASSB)
wire [31:0] alu_a = auipc ? pc       : rf_rd1;
wire [31:0] alu_b = alu_src ? imm    : rf_rd2;

wire [31:0] alu_result;
wire        alu_zero;

alu alu_inst (
    .a        (alu_a),
    .b        (alu_b),
    .alu_ctrl (alu_ctrl),
    .result   (alu_result),
    .zero     (alu_zero)
);

// ----------------------------------------------------------------
// Data Memory
// ----------------------------------------------------------------
wire [31:0] mem_rdata;

data_mem dmem (
    .clk       (clk),
    .addr      (alu_result),
    .wdata     (rf_rd2),
    .mem_read  (mem_read),
    .mem_write (mem_write),
    .funct3    (funct3),
    .rdata     (mem_rdata)
);

// ----------------------------------------------------------------
// Write-back mux
// ----------------------------------------------------------------
// Sources: ALU result | memory load | PC+4 (for JAL/JALR link)
wire [31:0] pc_plus4 = pc + 32'd4;

assign rf_wd = (jal | jalr)  ? pc_plus4   :
               mem_to_reg    ? mem_rdata  :
                               alu_result ;

// ----------------------------------------------------------------
// Branch Unit & PC Next
// ----------------------------------------------------------------
wire branch_taken;

branch_unit bu (
    .rs1         (rf_rd1),
    .rs2         (rf_rd2),
    .funct3      (funct3),
    .branch      (branch),
    .branch_taken(branch_taken)
);

wire [31:0] branch_target = pc + imm;                  // PC-relative branches
wire [31:0] jalr_target   = (rf_rd1 + imm) & ~32'h1;  // JALR: rs1+imm, clear bit0
wire [31:0] jal_target    = pc + imm;

wire [31:0] pc_next =
    jalr         ? jalr_target   :
    jal          ? jal_target    :
    branch_taken ? branch_target :
                   pc_plus4;

// ----------------------------------------------------------------
// Debug outputs
// ----------------------------------------------------------------
assign dbg_pc         = pc;
assign dbg_instr      = instr;
assign dbg_alu_result = alu_result;

endmodule
