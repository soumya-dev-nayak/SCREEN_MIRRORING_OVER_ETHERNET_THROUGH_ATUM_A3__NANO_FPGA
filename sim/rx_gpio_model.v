`timescale 1ns/1ps

module rx_gpio (
    input wire ck,
    output reg [9:0] dout, 
    input wire [4:0] pad_in
);

reg [4:0] f_hold;

always @(negedge ck) begin
    f_hold <= pad_in;
end

always @(posedge ck) begin
    dout <= {f_hold, pad_in};
end

endmodule