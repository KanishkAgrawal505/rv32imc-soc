// ============================================================
// Data Memory — 4 KB, supports byte / half / word access
// funct3 encoding mirrors RISC-V load/store funct3:
//   000 = byte (LB/SB)   100 = byte unsigned (LBU)
//   001 = half (LH/SH)   101 = half unsigned (LHU)
//   010 = word (LW/SW)
// ============================================================
module data_mem #(
    parameter MEM_DEPTH = 1024   // 4 KB (word-addressed)
)(
    input         clk,
    input  [31:0] addr,
    input  [31:0] wdata,
    input         mem_read,
    input         mem_write,
    input  [ 2:0] funct3,
    output reg [31:0] rdata
);

reg [31:0] mem [0:MEM_DEPTH-1];

integer i;
initial begin
    for (i = 0; i < MEM_DEPTH; i = i + 1)
        mem[i] = 32'b0;
end

wire [ 9:0] word_addr = addr[11:2];   // offset inside the 4 KB RAM
wire [ 1:0] byte_off  = addr[1:0];

// ---- Synchronous Write ----
always @(posedge clk) begin
    if (mem_write) begin
        case (funct3)
            3'b010: mem[word_addr] <= wdata;  // SW
            3'b001: begin                      // SH
                case (byte_off)
                    2'b00: mem[word_addr][15: 0] <= wdata[15:0];
                    2'b10: mem[word_addr][31:16] <= wdata[15:0];
                    default: ;
                endcase
            end
            3'b000: begin                      // SB
                case (byte_off)
                    2'b00: mem[word_addr][ 7: 0] <= wdata[7:0];
                    2'b01: mem[word_addr][15: 8] <= wdata[7:0];
                    2'b10: mem[word_addr][23:16] <= wdata[7:0];
                    2'b11: mem[word_addr][31:24] <= wdata[7:0];
                endcase
            end
            default: ;
        endcase
    end
end

// ---- Asynchronous (Combinational) Read ----
always @(*) begin
    rdata = 32'b0;
    if (mem_read) begin
        case (funct3)
            3'b010: rdata = mem[word_addr];   // LW
            3'b001: begin                      // LH (sign-extend)
                case (byte_off)
                    2'b00: rdata = {{16{mem[word_addr][15]}}, mem[word_addr][15: 0]};
                    2'b10: rdata = {{16{mem[word_addr][31]}}, mem[word_addr][31:16]};
                    default: rdata = 32'b0;
                endcase
            end
            3'b101: begin                      // LHU (zero-extend)
                case (byte_off)
                    2'b00: rdata = {16'b0, mem[word_addr][15: 0]};
                    2'b10: rdata = {16'b0, mem[word_addr][31:16]};
                    default: rdata = 32'b0;
                endcase
            end
            3'b000: begin                      // LB (sign-extend)
                case (byte_off)
                    2'b00: rdata = {{24{mem[word_addr][ 7]}}, mem[word_addr][ 7: 0]};
                    2'b01: rdata = {{24{mem[word_addr][15]}}, mem[word_addr][15: 8]};
                    2'b10: rdata = {{24{mem[word_addr][23]}}, mem[word_addr][23:16]};
                    2'b11: rdata = {{24{mem[word_addr][31]}}, mem[word_addr][31:24]};
                endcase
            end
            3'b100: begin                      // LBU (zero-extend)
                case (byte_off)
                    2'b00: rdata = {24'b0, mem[word_addr][ 7: 0]};
                    2'b01: rdata = {24'b0, mem[word_addr][15: 8]};
                    2'b10: rdata = {24'b0, mem[word_addr][23:16]};
                    2'b11: rdata = {24'b0, mem[word_addr][31:24]};
                endcase
            end
            default: rdata = 32'b0;
        endcase
    end
end

endmodule
