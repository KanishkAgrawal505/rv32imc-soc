// ============================================================
// RV32I Single-Cycle CPU — DE10-Nano
// SINGLE FILE — paste this into Quartus as one file
// Top-level entity: de10_nano_top
//
// Controls:
//   KEY[1]   = Reset (active-low)
//   KEY[0]   = Single-step (one instruction per press) when SW[9]=1
//   SW[9]    = 0: free-run  |  1: single-step
//   SW[8]    = 0: show register on LEDs  |  1: show PC on LEDs
//   SW[4:0]  = which register to show (x0–x31)
//   LED[7:0] = selected value (binary)
// ============================================================

// ============================================================
// TOP LEVEL — DE10-Nano wrapper
// ============================================================
module de10_nano_top (
    input        FPGA_CLK1_50,
    input  [1:0] KEY,
    input  [9:0] SW,
    output [7:0] LED
);

// ---- Power-on reset (hold reset for 8 cycles) ----
reg [3:0] por_cnt = 4'b0;
wire rst_n = KEY[1] & por_cnt[3];
always @(posedge FPGA_CLK1_50)
    if (!por_cnt[3]) por_cnt <= por_cnt + 1;

// ---- KEY[0] single-step edge detector ----
reg [2:0] key_sync;
always @(posedge FPGA_CLK1_50)
    key_sync <= {key_sync[1:0], KEY[0]};
wire step_pulse = key_sync[2] & ~key_sync[1];

// ---- Clock select ----
wire cpu_clk = SW[9] ? step_pulse : FPGA_CLK1_50;

// ---- CPU instance ----
wire [31:0] dbg_pc, dbg_alu_result;
wire [31:0] reg_out;

riscv_sc cpu (
    .clk          (cpu_clk),
    .rst_n        (rst_n),
    .reg_sel      (SW[4:0]),
    .dbg_pc       (dbg_pc),
    .dbg_alu_result(dbg_alu_result),
    .dbg_reg_out  (reg_out)
);

// ---- LED mux ----
assign LED = SW[8] ? dbg_pc[9:2] : reg_out[7:0];

endmodule


// ============================================================
// RISC-V SINGLE-CYCLE CPU — all logic in one module
// ============================================================
module riscv_sc (
    input         clk,
    input         rst_n,
    input  [4:0]  reg_sel,       // which register to display
    output [31:0] dbg_pc,
    output [31:0] dbg_alu_result,
    output [31:0] dbg_reg_out    // value of reg_sel register
);

// ============================================================
// INSTRUCTION MEMORY — 4KB ROM, initialized from program.hex
// ============================================================
reg [31:0] imem [0:1023];
initial begin : init_imem
    integer i;
    for (i = 0; i < 1024; i = i + 1)
        imem[i] = 32'h00000013; // NOP
    $readmemh("program.hex", imem);
end

// ============================================================
// DATA MEMORY — 4KB RAM
// ============================================================
reg [31:0] dmem [0:1023];
initial begin : init_dmem
    integer j;
    for (j = 0; j < 1024; j = j + 1)
        dmem[j] = 32'b0;
end

// ============================================================
// REGISTER FILE — 32 x 32-bit, x0 hardwired to 0
// ============================================================
reg [31:0] regs [0:31];
initial begin : init_regs
    integer k;
    for (k = 0; k < 32; k = k + 1)
        regs[k] = 32'b0;
end

// ============================================================
// PROGRAM COUNTER
// ============================================================
reg [31:0] pc;
always @(posedge clk or negedge rst_n)
    if (!rst_n) pc <= 32'b0;
    else        pc <= pc_next;

// ============================================================
// FETCH
// ============================================================
wire [31:0] instr = imem[pc[11:2]];

// ============================================================
// DECODE FIELDS
// ============================================================
wire [6:0] opcode = instr[6:0];
wire [4:0] rd     = instr[11:7];
wire [2:0] funct3 = instr[14:12];
wire [4:0] rs1    = instr[19:15];
wire [4:0] rs2    = instr[24:20];
wire [6:0] funct7 = instr[31:25];

// ============================================================
// REGISTER READ (async)
// ============================================================
wire [31:0] rv1 = (rs1 == 5'b0) ? 32'b0 : regs[rs1];
wire [31:0] rv2 = (rs2 == 5'b0) ? 32'b0 : regs[rs2];

// ============================================================
// IMMEDIATE GENERATOR
// ============================================================
reg [31:0] imm;
always @(*) begin
    case (opcode)
        // I-type: loads, ALU-imm, JALR
        7'b0000011, 7'b0010011, 7'b1100111:
            imm = {{20{instr[31]}}, instr[31:20]};
        // S-type: stores
        7'b0100011:
            imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
        // B-type: branches
        7'b1100011:
            imm = {{19{instr[31]}}, instr[31], instr[7],
                    instr[30:25], instr[11:8], 1'b0};
        // U-type: LUI, AUIPC
        7'b0110111, 7'b0010111:
            imm = {instr[31:12], 12'b0};
        // J-type: JAL
        7'b1101111:
            imm = {{11{instr[31]}}, instr[31], instr[19:12],
                    instr[20], instr[30:21], 1'b0};
        default:
            imm = 32'b0;
    endcase
end

// ============================================================
// CONTROL UNIT
// ============================================================
reg        reg_write, mem_read, mem_write, mem_to_reg;
reg        alu_src, branch, do_jal, do_jalr, do_lui, do_auipc;
reg [3:0]  alu_ctrl;

always @(*) begin
    // defaults
    reg_write  = 0; mem_read  = 0; mem_write = 0;
    mem_to_reg = 0; alu_src   = 0; branch    = 0;
    do_jal     = 0; do_jalr   = 0; do_lui    = 0; do_auipc = 0;
    alu_ctrl   = 4'b0000; // ADD

    case (opcode)
        // R-type
        7'b0110011: begin
            reg_write = 1;
            case ({funct7[5], funct3})
                4'b0_000: alu_ctrl = 4'b0000; // ADD
                4'b1_000: alu_ctrl = 4'b0001; // SUB
                4'b0_111: alu_ctrl = 4'b0010; // AND
                4'b0_110: alu_ctrl = 4'b0011; // OR
                4'b0_100: alu_ctrl = 4'b0100; // XOR
                4'b0_001: alu_ctrl = 4'b0101; // SLL
                4'b0_101: alu_ctrl = 4'b0110; // SRL
                4'b1_101: alu_ctrl = 4'b0111; // SRA
                4'b0_010: alu_ctrl = 4'b1000; // SLT
                4'b0_011: alu_ctrl = 4'b1001; // SLTU
                default:  alu_ctrl = 4'b0000;
            endcase
        end
        // I-type ALU
        7'b0010011: begin
            reg_write = 1; alu_src = 1;
            case (funct3)
                3'b000: alu_ctrl = 4'b0000; // ADDI
                3'b111: alu_ctrl = 4'b0010; // ANDI
                3'b110: alu_ctrl = 4'b0011; // ORI
                3'b100: alu_ctrl = 4'b0100; // XORI
                3'b001: alu_ctrl = 4'b0101; // SLLI
                3'b010: alu_ctrl = 4'b1000; // SLTI
                3'b011: alu_ctrl = 4'b1001; // SLTIU
                3'b101: alu_ctrl = funct7[5] ? 4'b0111 : 4'b0110; // SRAI/SRLI
                default: alu_ctrl = 4'b0000;
            endcase
        end
        // Load
        7'b0000011: begin
            reg_write = 1; mem_read = 1;
            mem_to_reg = 1; alu_src = 1;
            alu_ctrl = 4'b0000; // ADD (addr)
        end
        // Store
        7'b0100011: begin
            mem_write = 1; alu_src = 1;
            alu_ctrl = 4'b0000;
        end
        // Branch
        7'b1100011: begin
            branch = 1;
            case (funct3)
                3'b000, 3'b001: alu_ctrl = 4'b0001; // SUB (BEQ/BNE)
                3'b100, 3'b101: alu_ctrl = 4'b1000; // SLT (BLT/BGE)
                3'b110, 3'b111: alu_ctrl = 4'b1001; // SLTU (BLTU/BGEU)
                default:        alu_ctrl = 4'b0001;
            endcase
        end
        // JAL
        7'b1101111: begin reg_write = 1; do_jal  = 1; end
        // JALR
        7'b1100111: begin reg_write = 1; do_jalr = 1; alu_src = 1; alu_ctrl = 4'b0000; end
        // LUI
        7'b0110111: begin reg_write = 1; do_lui  = 1; alu_src = 1; alu_ctrl = 4'b1010; end
        // AUIPC
        7'b0010111: begin reg_write = 1; do_auipc= 1; alu_src = 1; alu_ctrl = 4'b0000; end
        default: ; // NOP
    endcase
end

// ============================================================
// ALU
// ============================================================
wire [31:0] alu_a   = do_auipc ? pc  : rv1;
wire [31:0] alu_b   = alu_src  ? imm : rv2;
reg  [31:0] alu_out;
wire        alu_zero = (alu_out == 32'b0);

always @(*) begin
    case (alu_ctrl)
        4'b0000: alu_out = alu_a + alu_b;
        4'b0001: alu_out = alu_a - alu_b;
        4'b0010: alu_out = alu_a & alu_b;
        4'b0011: alu_out = alu_a | alu_b;
        4'b0100: alu_out = alu_a ^ alu_b;
        4'b0101: alu_out = alu_a << alu_b[4:0];
        4'b0110: alu_out = alu_a >> alu_b[4:0];
        4'b0111: alu_out = $signed(alu_a) >>> alu_b[4:0];
        4'b1000: alu_out = ($signed(alu_a) < $signed(alu_b)) ? 32'd1 : 32'd0;
        4'b1001: alu_out = (alu_a < alu_b)                   ? 32'd1 : 32'd0;
        4'b1010: alu_out = alu_b; // PASSB (LUI)
        default: alu_out = 32'b0;
    endcase
end

// ============================================================
// BRANCH CONDITION
// ============================================================
reg branch_taken;
always @(*) begin
    branch_taken = 0;
    if (branch) begin
        case (funct3)
            3'b000: branch_taken =  alu_zero;            // BEQ
            3'b001: branch_taken = ~alu_zero;            // BNE
            3'b100: branch_taken =  alu_out[0];          // BLT
            3'b101: branch_taken = ~alu_out[0];          // BGE
            3'b110: branch_taken =  alu_out[0];          // BLTU
            3'b111: branch_taken = ~alu_out[0];          // BGEU
            default: branch_taken = 0;
        endcase
    end
end

// ============================================================
// DATA MEMORY READ/WRITE
// ============================================================
wire [31:0] mem_addr   = alu_out;
wire [29:0] word_addr  = mem_addr[11:2];
wire [1:0]  byte_off   = mem_addr[1:0];

// Synchronous write
always @(posedge clk) begin
    if (mem_write) begin
        case (funct3)
            3'b010: dmem[word_addr] <= rv2;  // SW
            3'b001: begin                     // SH
                case (byte_off)
                    2'b00: dmem[word_addr][15:0]  <= rv2[15:0];
                    2'b10: dmem[word_addr][31:16] <= rv2[15:0];
                    default: ;
                endcase
            end
            3'b000: begin                     // SB
                case (byte_off)
                    2'b00: dmem[word_addr][7:0]   <= rv2[7:0];
                    2'b01: dmem[word_addr][15:8]  <= rv2[7:0];
                    2'b10: dmem[word_addr][23:16] <= rv2[7:0];
                    2'b11: dmem[word_addr][31:24] <= rv2[7:0];
                endcase
            end
            default: ;
        endcase
    end
end

// Async read
reg [31:0] mem_rdata;
always @(*) begin
    mem_rdata = 32'b0;
    if (mem_read) begin
        case (funct3)
            3'b010: mem_rdata = dmem[word_addr]; // LW
            3'b001: mem_rdata = (byte_off[1]) ?  // LH
                {{16{dmem[word_addr][31]}}, dmem[word_addr][31:16]} :
                {{16{dmem[word_addr][15]}}, dmem[word_addr][15:0]};
            3'b101: mem_rdata = (byte_off[1]) ?  // LHU
                {16'b0, dmem[word_addr][31:16]} :
                {16'b0, dmem[word_addr][15:0]};
            3'b000: begin                         // LB
                case (byte_off)
                    2'b00: mem_rdata = {{24{dmem[word_addr][7]}},  dmem[word_addr][7:0]};
                    2'b01: mem_rdata = {{24{dmem[word_addr][15]}}, dmem[word_addr][15:8]};
                    2'b10: mem_rdata = {{24{dmem[word_addr][23]}}, dmem[word_addr][23:16]};
                    2'b11: mem_rdata = {{24{dmem[word_addr][31]}}, dmem[word_addr][31:24]};
                endcase
            end
            3'b100: begin                         // LBU
                case (byte_off)
                    2'b00: mem_rdata = {24'b0, dmem[word_addr][7:0]};
                    2'b01: mem_rdata = {24'b0, dmem[word_addr][15:8]};
                    2'b10: mem_rdata = {24'b0, dmem[word_addr][23:16]};
                    2'b11: mem_rdata = {24'b0, dmem[word_addr][31:24]};
                endcase
            end
            default: mem_rdata = 32'b0;
        endcase
    end
end

// ============================================================
// WRITE-BACK
// ============================================================
wire [31:0] pc_plus4 = pc + 32'd4;

wire [31:0] wb_data =
    (do_jal | do_jalr) ? pc_plus4  :
    mem_to_reg         ? mem_rdata :
                         alu_out;

// Synchronous register write
always @(posedge clk) begin
    if (reg_write && rd != 5'b0)
        regs[rd] <= wb_data;
end

// ============================================================
// PC NEXT
// ============================================================
wire [31:0] branch_target = pc + imm;
wire [31:0] jalr_target   = (rv1 + imm) & ~32'h1;
wire [31:0] jal_target    = pc + imm;

wire [31:0] pc_next =
    do_jalr      ? jalr_target   :
    do_jal       ? jal_target    :
    branch_taken ? branch_target :
                   pc_plus4;

// ============================================================
// DEBUG OUTPUTS
// ============================================================
assign dbg_pc        = pc;
assign dbg_alu_result= alu_out;
assign dbg_reg_out   = (reg_sel == 5'b0) ? 32'b0 : regs[reg_sel];

endmodule
