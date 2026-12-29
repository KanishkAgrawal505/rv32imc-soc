// ============================================================
// SoC Bus / Address Decoder
//
// Memory Map:
//   0x0000_0000 – 0x0000_0FFF   Instruction ROM  (4 KB)
//   0x2000_0000 – 0x2000_0FFF   Data RAM         (4 KB)
//   0x4000_0000 – 0x4000_000F   UART             (16 B)
//   0x4001_0000 – 0x4001_001F   GPIO             (32 B)
// ============================================================
module soc_bus (
    input         clk,
    input         rst_n,
    // CPU side
    input  [31:0] cpu_addr,
    input  [31:0] cpu_wdata,
    input         cpu_mem_read,
    input         cpu_mem_write,
    input  [ 2:0] funct3,
    output reg [31:0] cpu_rdata,
    // UART peripheral
    output [31:0] uart_addr,
    output [31:0] uart_wdata,
    output        uart_we,
    output        uart_re,
    input  [31:0] uart_rdata,
    // GPIO peripheral
    output [31:0] gpio_addr,
    output [31:0] gpio_wdata,
    output        gpio_we,
    output        gpio_re,
    input  [31:0] gpio_rdata,
    // Data RAM
    output [31:0] dram_addr,
    output [31:0] dram_wdata,
    output        dram_read,
    output        dram_write,
    output [ 2:0] dram_funct3,
    input  [31:0] dram_rdata
);

// ---- Address decode ----
wire sel_dram = (cpu_addr[31:12] == 20'h20000);
wire sel_uart = (cpu_addr[31: 4] == 28'h4000000);
wire sel_gpio = (cpu_addr[31: 5] == 27'h2000800);

// ---- Connect to DRAM ----
assign dram_addr    = cpu_addr;
assign dram_wdata   = cpu_wdata;
assign dram_read    = cpu_mem_read  & sel_dram;
assign dram_write   = cpu_mem_write & sel_dram;
assign dram_funct3  = funct3;

// ---- Connect to UART ----
assign uart_addr  = cpu_addr;
assign uart_wdata = cpu_wdata;
assign uart_we    = cpu_mem_write & sel_uart;
assign uart_re    = cpu_mem_read  & sel_uart;

// ---- Connect to GPIO ----
assign gpio_addr  = cpu_addr;
assign gpio_wdata = cpu_wdata;
assign gpio_we    = cpu_mem_write & sel_gpio;
assign gpio_re    = cpu_mem_read  & sel_gpio;

// ---- Read MUX ----
always @(*) begin
    if      (sel_dram) cpu_rdata = dram_rdata;
    else if (sel_uart) cpu_rdata = uart_rdata;
    else if (sel_gpio) cpu_rdata = gpio_rdata;
    else               cpu_rdata = 32'hDEAD_BEEF; // unmapped
end

endmodule
