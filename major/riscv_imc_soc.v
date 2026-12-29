// ============================================================
// RV32IMC SoC — Top Level (Major Project)
//
// Includes:
//   • Single-cycle RV32IMC CPU (with C-decoder pre-stage)
//   • M-extension (MUL/DIV/REM)
//   • SoC bus / address decoder
//   • UART peripheral
//   • GPIO peripheral (LEDs, switches, keys)
//   • Instruction ROM  (initialized from program.hex)
//   • Data RAM
// ============================================================
`include "../minor/alu.v"
`include "../minor/reg_file.v"
`include "../minor/imm_gen.v"
`include "../minor/control_unit.v"
`include "../minor/branch_unit.v"
`include "../minor/instr_mem.v"
`include "../minor/data_mem.v"
`include "c_decoder.v"
`include "mext_unit.v"
`include "uart.v"
`include "gpio.v"
`include "soc_bus.v"

module riscv_imc_soc (
    input         FPGA_CLK1_50,    // DE10-Nano 50 MHz
    input  [ 1:0] KEY,             // Push buttons (active-low)
    input  [ 9:0] SW,              // Slide switches
    output [ 7:0] LED,             // User LEDs
    output        UART_TX,
    input         UART_RX,
    inout  [ 7:0] GPIO_0           // Arduino header (first 8 pins)
);

// ---- Reset: hold low for 4 cycles after power-on ----
reg [3:0] rst_cnt = 4'b0;
wire rst_n = rst_cnt[3];
always @(posedge FPGA_CLK1_50)
    if (!rst_n) rst_cnt <= rst_cnt + 1;

wire clk = FPGA_CLK1_50;

// ================================================================
//  FETCH + C-DECODER
// ================================================================
reg  [31:0] pc;
wire [31:0] raw_instr, expanded_instr;
wire        is_compressed;

instr_mem imem (.pc(pc), .instr(raw_instr));

c_decoder cdec (
    .raw_instr    (raw_instr),
    .instr        (expanded_instr),
    .is_compressed(is_compressed)
);

// PC increment: +2 for compressed, +4 for 32-bit
wire [31:0] pc_inc = is_compressed ? 32'd2 : 32'd4;

// ================================================================
//  DECODE
// ================================================================
wire [31:0] instr  = expanded_instr;
wire [ 6:0] opcode = instr[ 6: 0];
wire [ 4:0] rd     = instr[11: 7];
wire [ 2:0] funct3 = instr[14:12];
wire [ 4:0] rs1    = instr[19:15];
wire [ 4:0] rs2    = instr[24:20];
wire [ 6:0] funct7 = instr[31:25];

// Detect M-extension (opcode = R-type, funct7 = 0000001)
wire is_mext = (opcode == 7'b0110011) && (funct7 == 7'b0000001);

// ================================================================
//  CONTROL UNIT
// ================================================================
wire        reg_write, mem_read, mem_write, mem_to_reg;
wire        alu_src, branch, jal, jalr, lui, auipc;
wire [ 2:0] imm_sel;
wire [ 3:0] alu_ctrl;

// Pass a fake funct7 to control unit when M-ext (so it doesn't misfire)
control_unit cu (
    .opcode    (opcode),
    .funct3    (funct3),
    .funct7    (is_mext ? 7'b0 : funct7),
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

// ================================================================
//  REGISTER FILE + IMMEDIATE GEN
// ================================================================
wire [31:0] rf_rd1, rf_rd2, rf_wd;

reg_file rf (
    .clk(clk), .we(reg_write),
    .rs1(rs1), .rs2(rs2), .rd(rd),
    .wd(rf_wd), .rd1(rf_rd1), .rd2(rf_rd2)
);

wire [31:0] imm;
imm_gen igen (.instr(instr), .imm_sel(imm_sel), .imm(imm));

// ================================================================
//  ALU + M-EXT
// ================================================================
wire [31:0] alu_a    = auipc ? pc    : rf_rd1;
wire [31:0] alu_b    = alu_src ? imm : rf_rd2;
wire [31:0] alu_result;
wire        alu_zero;

alu alu_inst (.a(alu_a), .b(alu_b), .alu_ctrl(alu_ctrl),
              .result(alu_result), .zero(alu_zero));

wire [31:0] mext_result;
mext_unit mext (.rs1(rf_rd1), .rs2(rf_rd2),
                .funct3(funct3), .result(mext_result));

// Select ALU or M-ext result
wire [31:0] exec_result = is_mext ? mext_result : alu_result;

// ================================================================
//  SoC BUS + PERIPHERALS
// ================================================================
wire [31:0] cpu_rdata;

wire [31:0] uart_addr, uart_wdata, gpio_addr, gpio_wdata;
wire        uart_we, uart_re, gpio_we, gpio_re;
wire [31:0] uart_rdata, gpio_rdata;

wire [31:0] dram_addr, dram_wdata, dram_rdata;
wire        dram_read, dram_write;
wire [ 2:0] dram_funct3;

soc_bus bus (
    .clk(clk), .rst_n(rst_n),
    .cpu_addr(exec_result), .cpu_wdata(rf_rd2),
    .cpu_mem_read(mem_read), .cpu_mem_write(mem_write),
    .funct3(funct3), .cpu_rdata(cpu_rdata),
    .uart_addr(uart_addr), .uart_wdata(uart_wdata),
    .uart_we(uart_we),     .uart_re(uart_re),
    .uart_rdata(uart_rdata),
    .gpio_addr(gpio_addr), .gpio_wdata(gpio_wdata),
    .gpio_we(gpio_we),     .gpio_re(gpio_re),
    .gpio_rdata(gpio_rdata),
    .dram_addr(dram_addr), .dram_wdata(dram_wdata),
    .dram_read(dram_read), .dram_write(dram_write),
    .dram_funct3(dram_funct3), .dram_rdata(dram_rdata)
);

data_mem dmem (
    .clk(clk), .addr(dram_addr), .wdata(dram_wdata),
    .mem_read(dram_read), .mem_write(dram_write),
    .funct3(dram_funct3), .rdata(dram_rdata)
);

uart #(.BAUD_DIV(5208)) uart0 (
    .clk(clk), .rst_n(rst_n),
    .addr(uart_addr), .wdata(uart_wdata),
    .we(uart_we),     .re(uart_re),
    .rdata(uart_rdata),
    .uart_tx(UART_TX), .uart_rx(UART_RX)
);

gpio gpio0 (
    .clk(clk), .rst_n(rst_n),
    .addr(gpio_addr), .wdata(gpio_wdata),
    .we(gpio_we),     .re(gpio_re),
    .rdata(gpio_rdata),
    .led(LED), .sw(SW), .key(KEY),
    .gpio_pins(GPIO_0)
);

// ================================================================
//  WRITE-BACK
// ================================================================
wire [31:0] pc_plus_inc = pc + pc_inc;

assign rf_wd = (jal | jalr) ? pc_plus_inc :
               mem_to_reg   ? cpu_rdata   :
                               exec_result;

// ================================================================
//  BRANCH + PC NEXT
// ================================================================
wire branch_taken;
branch_unit bu (
    .rs1(rf_rd1), .rs2(rf_rd2),
    .funct3(funct3), .branch(branch),
    .branch_taken(branch_taken)
);

wire [31:0] branch_target = pc + imm;
wire [31:0] jalr_target   = (rf_rd1 + imm) & ~32'h1;
wire [31:0] jal_target    = pc + imm;

wire [31:0] pc_next =
    jalr         ? jalr_target   :
    jal          ? jal_target    :
    branch_taken ? branch_target :
                   pc_plus_inc;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= 32'h0;
    else        pc <= pc_next;
end

endmodule
