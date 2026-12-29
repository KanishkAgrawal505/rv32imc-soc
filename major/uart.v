// ============================================================
// UART Peripheral — 8N1, memory-mapped
//
// Register Map (base address set by SoC):
//   +0x00  TX_DATA  [W]  Write byte to transmit
//   +0x04  RX_DATA  [R]  Read received byte (clears ready)
//   +0x08  STATUS   [R]  bit0 = tx_ready, bit1 = rx_ready
//
// Baud rate = clk_freq / BAUD_DIV
// Default: 50 MHz / 5208 ≈ 9600 baud
// ============================================================
module uart #(
    parameter BAUD_DIV = 5208   // clk_freq / baud_rate
)(
    input         clk,
    input         rst_n,
    // Memory-mapped bus interface
    input  [31:0] addr,
    input  [31:0] wdata,
    input         we,
    input         re,
    output reg [31:0] rdata,
    // Physical pins
    output        uart_tx,
    input         uart_rx
);

// ----------------------------------------------------------------
// TX
// ----------------------------------------------------------------
reg        tx_busy;
reg [31:0] tx_div_cnt;
reg [ 9:0] tx_shift;     // {stop, data[7:0], start}
reg [ 3:0] tx_bit_cnt;
reg        tx_reg;

assign uart_tx = tx_reg;

// Write to TX_DATA triggers a transmission
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        tx_busy    <= 0;
        tx_div_cnt <= 0;
        tx_shift   <= 10'h3FF;
        tx_bit_cnt <= 0;
        tx_reg     <= 1;
    end else begin
        if (!tx_busy && we && addr[3:2] == 2'b00) begin
            // Load shift register: start(0) + data + stop(1)
            tx_shift   <= {1'b1, wdata[7:0], 1'b0};
            tx_busy    <= 1;
            tx_bit_cnt <= 0;
            tx_div_cnt <= 0;
        end else if (tx_busy) begin
            if (tx_div_cnt == BAUD_DIV - 1) begin
                tx_div_cnt <= 0;
                tx_reg     <= tx_shift[0];
                tx_shift   <= {1'b1, tx_shift[9:1]};
                tx_bit_cnt <= tx_bit_cnt + 1;
                if (tx_bit_cnt == 9)
                    tx_busy <= 0;
            end else begin
                tx_div_cnt <= tx_div_cnt + 1;
            end
        end else begin
            tx_reg <= 1;
        end
    end
end

// ----------------------------------------------------------------
// RX
// ----------------------------------------------------------------
// Double-flop synchronizer
reg rx_s1, rx_s2, rx_s3;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) {rx_s3, rx_s2, rx_s1} <= 3'b111;
    else        {rx_s3, rx_s2, rx_s1} <= {rx_s2, rx_s1, uart_rx};
end
wire rx_in = rx_s3;
wire rx_fall = (rx_s3 == 0) && (rx_s2 == 1); // falling edge detect

reg        rx_busy;
reg [31:0] rx_div_cnt;
reg [ 3:0] rx_bit_cnt;
reg [ 7:0] rx_shift;
reg [ 7:0] rx_data_reg;
reg        rx_ready;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rx_busy     <= 0;
        rx_div_cnt  <= 0;
        rx_bit_cnt  <= 0;
        rx_shift    <= 0;
        rx_data_reg <= 0;
        rx_ready    <= 0;
    end else begin
        // Start condition: falling edge on RX and not busy
        if (!rx_busy && rx_fall) begin
            rx_busy    <= 1;
            rx_div_cnt <= BAUD_DIV / 2; // sample in middle of bit
            rx_bit_cnt <= 0;
        end else if (rx_busy) begin
            if (rx_div_cnt == BAUD_DIV - 1) begin
                rx_div_cnt <= 0;
                if (rx_bit_cnt < 8) begin
                    rx_shift   <= {rx_in, rx_shift[7:1]}; // LSB first
                    rx_bit_cnt <= rx_bit_cnt + 1;
                end else begin
                    // Stop bit received
                    rx_busy     <= 0;
                    rx_data_reg <= rx_shift;
                    rx_ready    <= 1;
                end
            end else begin
                rx_div_cnt <= rx_div_cnt + 1;
            end
        end
        // Clear ready on read
        if (re && addr[3:2] == 2'b01)
            rx_ready <= 0;
    end
end

// ----------------------------------------------------------------
// Register read
// ----------------------------------------------------------------
always @(*) begin
    rdata = 32'b0;
    if (re) begin
        case (addr[3:2])
            2'b01: rdata = {24'b0, rx_data_reg};          // RX_DATA
            2'b10: rdata = {30'b0, rx_ready, ~tx_busy};   // STATUS
            default: rdata = 32'b0;
        endcase
    end
end

endmodule
