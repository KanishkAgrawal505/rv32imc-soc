`timescale 1ns/1ps
module soc_tb;
  reg clk = 0; always #10 clk = ~clk;
  wire [7:0] led, gpio; wire tx;
  riscv_imc_soc dut(.FPGA_CLK1_50(clk), .KEY(2'b11), .SW(10'd0), .LED(led),
                    .UART_TX(tx), .UART_RX(1'b1), .GPIO_0(gpio));
  initial begin #1 $readmemh("../tests/soc_test.hex", dut.imem.mem);
    #5000;
    if (led === 8'd15) $display("PASS LED=%0d", led); else $display("FAIL LED=%0d pc=%h", led, dut.pc);
    $finish;
  end
endmodule
