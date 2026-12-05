// -----------------------------------------------------------------------------
// mdio_master.v : IEEE 802.3 Clause 22 MDIO master (one 32-bit-preamble frame
// per transaction). Read or write of one PHY register.
//
//  MDC frequency = clk / (2 * CLK_DIV)   (50 MHz, CLK_DIV=16 -> 1.5625 MHz)
//
//  Timing convention (all bits, index i = 0..63 within the frame):
//    * master changes MDIO on the MDC FALLING edge before bit i
//    * PHY samples (and, for read data, master samples) at the MDC RISING
//      edge of bit i. PHY-driven bits are launched after the previous rising
//      edge, so the master samples them just before the rising edge.
//
//  Frame: 32x'1' | ST=01 | OP (10 read, 01 write) | PHYAD[4:0] | REGAD[4:0]
//         | TA (read: Z,0 from PHY; write: 1,0 from master) | DATA[15:0]
// -----------------------------------------------------------------------------
module mdio_master #(
    parameter CLK_DIV = 16
)(
    input  wire        clk,
    input  wire        rst,        // synchronous, active high
    input  wire        start,      // 1-clk pulse, ignored while busy
    input  wire        rw,         // 1 = read, 0 = write
    input  wire [4:0]  phy_addr,
    input  wire [4:0]  reg_addr,
    input  wire [15:0] wdata,
    output reg  [15:0] rdata,
    output reg         busy,
    output reg         done,       // 1-clk pulse, rdata/ta_err valid
    output reg         ta_err,     // read only: PHY did not drive TA bit 2 low
    output reg         mdc,
    output reg         mdio_o,
    output reg         mdio_oe,
    input  wire        mdio_i
);
    // 2-flop synchronizer for the MDIO input
    reg mdio_s1, mdio_s2;
    always @(posedge clk) begin
        mdio_s1 <= mdio_i;
        mdio_s2 <= mdio_s1;
    end

    reg [31:0] frame;     // ST OP PHYAD REGAD TA DATA  (frame[31] sent first)
    reg        is_read;
    reg [6:0]  bit_idx;   // 0..63
    reg        phase;     // 0 = MDC low half, 1 = MDC high half
    reg [7:0]  div;

    wire tick = (div == CLK_DIV - 1);
    wire [6:0] nidx = bit_idx + 7'd1;   // next bit index (used at falling edge)

    always @(posedge clk) begin
        if (rst) begin
            busy <= 1'b0; done <= 1'b0; ta_err <= 1'b0;
            mdc <= 1'b0; mdio_o <= 1'b1; mdio_oe <= 1'b0;
            rdata <= 16'h0000; div <= 8'd0; phase <= 1'b0; bit_idx <= 7'd0;
            frame <= 32'd0; is_read <= 1'b0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                mdc <= 1'b0; mdio_oe <= 1'b0; div <= 8'd0; phase <= 1'b0;
                if (start) begin
                    is_read <= rw;
                    frame   <= {2'b01, (rw ? 2'b10 : 2'b01), phy_addr, reg_addr,
                                (rw ? 2'b00 : 2'b10), (rw ? 16'h0000 : wdata)};
                    bit_idx <= 7'd0;
                    rdata   <= 16'h0000;
                    ta_err  <= 1'b0;
                    mdio_o  <= 1'b1;     // preamble bit 0
                    mdio_oe <= 1'b1;
                    busy    <= 1'b1;
                end
            end else begin
                if (tick) begin
                    div <= 8'd0;
                    if (phase == 1'b0) begin
                        // ---- MDC rising edge for bit bit_idx ----
                        mdc   <= 1'b1;
                        phase <= 1'b1;
                        if (is_read) begin
                            if (bit_idx == 7'd47)       ta_err <= mdio_s2;  // TA2 must be 0
                            else if (bit_idx >= 7'd48)  rdata  <= {rdata[14:0], mdio_s2};
                        end
                    end else begin
                        // ---- MDC falling edge: end of bit bit_idx ----
                        mdc   <= 1'b0;
                        phase <= 1'b0;
                        if (bit_idx == 7'd63) begin
                            busy    <= 1'b0;
                            done    <= 1'b1;
                            mdio_oe <= 1'b0;
                        end else begin
                            bit_idx <= nidx;
                            mdio_o  <= (nidx < 7'd32) ? 1'b1 : frame[7'd63 - nidx];
                            // read: master releases the bus from TA bit 1 (idx 46)
                            mdio_oe <= (nidx < 7'd46) || !is_read;
                        end
                    end
                end else begin
                    div <= div + 8'd1;
                end
            end
        end
    end
endmodule
