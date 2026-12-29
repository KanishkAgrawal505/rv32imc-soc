// ============================================================
// Instruction Memory (ROM) — 4 KB = 1024 × 32-bit words
// Initialized from a hex file at synthesis/simulation time
// ============================================================
module instr_mem #(
    parameter MEM_DEPTH = 1024,           // number of 32-bit words
    parameter INIT_FILE = "program.hex"   // $readmemh file
)(
    input  [31:0] pc,
    output [31:0] instr
);

reg [31:0] mem [0:MEM_DEPTH-1];

integer i;
initial begin
    for (i = 0; i < MEM_DEPTH; i = i + 1)
        mem[i] = 32'h0000_0013; // default: NOP (ADDI x0,x0,0)
    $readmemh(INIT_FILE, mem);
end

// Halfword-aligned fetch, so 32-bit instructions may straddle two words
wire [31:0] word      = mem[pc[31:2]];
wire [31:0] next_word = mem[pc[31:2] + 1'b1];
assign instr = pc[1] ? {next_word[15:0], word[31:16]} : word;

endmodule
