// ============================================================
// GPIO Peripheral — DE10-Nano
//
// Register Map (base address set by SoC):
//   +0x00  LED_OUT   [R/W]  bit[7:0]  → 8 user LEDs
//   +0x04  SW_IN     [R]    bit[9:0]  ← 10 slide switches
//   +0x08  KEY_IN    [R]    bit[1:0]  ← 2 push-buttons (active-low)
//   +0x0C  DIR       [R/W]  bit[7:0]  1=output, 0=input (for GPIO pins)
//   +0x10  GPIO_OUT  [R/W]  bit[7:0]  GPIO output data
//   +0x14  GPIO_IN   [R]    bit[7:0]  GPIO input data (synchronized)
// ============================================================
module gpio (
    input         clk,
    input         rst_n,
    // Memory-mapped bus
    input  [31:0] addr,
    input  [31:0] wdata,
    input         we,
    input         re,
    output reg [31:0] rdata,
    // DE10-Nano physical signals
    output reg [ 7:0] led,
    input      [ 9:0] sw,
    input      [ 1:0] key,
    // Expansion GPIO (bidirectional)
    inout      [ 7:0] gpio_pins
);

// ---- Synchronize inputs ----
reg [9:0] sw_s1,  sw_s2;
reg [1:0] key_s1, key_s2;
reg [7:0] gpio_in_s1, gpio_in_s2;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        {sw_s2,  sw_s1}        <= 20'b0;
        {key_s2, key_s1}       <= 4'b0;
        {gpio_in_s2, gpio_in_s1} <= 16'b0;
    end else begin
        sw_s1  <= sw;    sw_s2  <= sw_s1;
        key_s1 <= key;   key_s2 <= key_s1;
        gpio_in_s1 <= gpio_pins; gpio_in_s2 <= gpio_in_s1;
    end
end

// ---- GPIO direction and output registers ----
reg [7:0] gpio_dir;   // 1 = drive output
reg [7:0] gpio_out_r;

// Tri-state drive
genvar gi;
generate
    for (gi = 0; gi < 8; gi = gi + 1) begin : gpio_tris
        assign gpio_pins[gi] = gpio_dir[gi] ? gpio_out_r[gi] : 1'bz;
    end
endgenerate

// ---- Register Write ----
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        led        <= 8'b0;
        gpio_dir   <= 8'b0;
        gpio_out_r <= 8'b0;
    end else if (we) begin
        case (addr[4:2])
            3'd0: led        <= wdata[7:0];
            3'd3: gpio_dir   <= wdata[7:0];
            3'd4: gpio_out_r <= wdata[7:0];
            default: ;
        endcase
    end
end

// ---- Register Read ----
always @(*) begin
    rdata = 32'b0;
    if (re) begin
        case (addr[4:2])
            3'd0: rdata = {24'b0, led};
            3'd1: rdata = {22'b0, sw_s2};
            3'd2: rdata = {30'b0, key_s2};
            3'd3: rdata = {24'b0, gpio_dir};
            3'd4: rdata = {24'b0, gpio_out_r};
            3'd5: rdata = {24'b0, gpio_in_s2};
            default: rdata = 32'b0;
        endcase
    end
end

endmodule
