# RV32IMC SoC (DE10-Nano)

Single-cycle RISC-V processor in Verilog, built as a B.Tech college project at SGSITS Indore.

Team: Adityaraj Panchal, Harshit Rathi, Kanishk Agrawal, Manas Kolte.

## Layout
- `minor/`: RV32I single-cycle CPU and testbench
- `minor/fpga/`: DE10-Nano wrapper, pin and timing files, board guide
- `minor/single_file/`: the CPU in one file
- `major/`: SoC with M and C extension units, UART (9600 baud), GPIO and bus

## Simulate (Icarus Verilog)
    cd minor
    iverilog -o sim alu.v reg_file.v imm_gen.v control_unit.v branch_unit.v instr_mem.v data_mem.v riscv_sc.v riscv_sc_tb.v
    vvp sim

The sample program computes Fibonacci terms (final x1 = 55, x2 = 89).

## Tests
    iverilog -o m tests/mext_unit_tb.v major/mext_unit.v && vvp m
    iverilog -o c tests/c_decoder_tb.v major/c_decoder.v && vvp c
    cd major && iverilog -o s ../tests/soc_tb.v riscv_imc_soc.v && vvp s

The SoC test runs a short mixed 16/32-bit program (`tests/soc_test.s`).
Warnings that the hex file is shorter than the memory are expected.

## Limitations
- Verified in simulation only; the current code has not been re-run on the board or re-timed.
- The tests do not cover every instruction, and UART is untested. This is not an ISA compliance run.
