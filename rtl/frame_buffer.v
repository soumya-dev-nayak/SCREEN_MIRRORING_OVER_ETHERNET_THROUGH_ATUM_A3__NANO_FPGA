// ============================================================================
// frame_buffer.v - simple dual-port RAM, separate write and read clocks
//   Write: wclk (clk125, Ethernet side / boot pattern)
//   Read : rclk (148.5 MHz, HDMI pixel side)
//   480 x 270 x 24 bit = 3.1 Mbit  -> fits in the A3's 6.89 Mbit M20K
//
// No initial contents file: the frame is filled at boot by pat_gen.v.
// ============================================================================
module frame_buffer (
    input  wire        wclk,
    input  wire        we,
    input  wire [16:0] waddr,
    input  wire [23:0] wdata,

    input  wire        rclk,
    input  wire [16:0] raddr,
    output reg  [23:0] rdata
);

(* ram_style = "M20K, no_rw_check" *)
reg [23:0] mem [0:129599];

always @(posedge wclk) begin
    if (we)
        mem[waddr] <= wdata;
end

always @(posedge rclk) begin
    rdata <= mem[raddr];
end

endmodule
