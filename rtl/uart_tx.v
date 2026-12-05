// uart_tx.v : 8N1 UART transmitter. Present data+valid while ready=1.
module uart_tx #(
    parameter CLKS_PER_BIT = 434      // 50 MHz / 115200
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] data,
    input  wire       valid,
    output reg        ready,
    output reg        txd
);
    reg [9:0]  shreg;      // {stop, data[7:0], start}
    reg [15:0] cnt;
    reg [3:0]  bitn;

    always @(posedge clk) begin
        if (rst) begin
            txd <= 1'b1; ready <= 1'b1; cnt <= 16'd0; bitn <= 4'd0; shreg <= 10'h3FF;
        end else if (ready) begin
            if (valid) begin
                shreg <= {1'b1, data, 1'b0};
                cnt   <= 16'd0;
                bitn  <= 4'd0;
                ready <= 1'b0;
                txd   <= 1'b0;                 // start bit
            end
        end else begin
            if (cnt == CLKS_PER_BIT - 1) begin
                cnt <= 16'd0;
                if (bitn == 4'd9) begin
                    ready <= 1'b1;
                    txd   <= 1'b1;
                end else begin
                    bitn <= bitn + 4'd1;
                    txd  <= shreg[bitn + 4'd1];
                end
            end else begin
                cnt <= cnt + 16'd1;
            end
        end
    end
endmodule
