// mac_rx.v : M4. Preamble/SFD strip, CRC32 check, FCS removal, good/bad counters.
// Runs in the rx_clk domain, 1 byte per clock (1 Gbps RGMII).
module mac_rx (
    input  wire        clk,
    input  wire        rst,          // active high, synchronous
    input  wire [7:0]  din,
    input  wire        dv,
    input  wire        er,

    // payload stream (dest MAC .. last payload byte, FCS removed)
    output reg  [7:0]  d_data,
    output reg         d_valid,
    output reg         d_sof,        // with the first byte of the frame
    // verdict, one pulse AFTER the last payload byte (dv has fallen)
    output reg         f_end,
    output reg         f_good,       // valid only while f_end = 1

    output reg  [15:0] cnt_good,
    output reg  [15:0] cnt_bad       // bad CRC, PHY error, or runt (<64 bytes)
);
    localparam [1:0] IDLE = 0, PRE = 1, DATA = 2, SKIP = 3;
    localparam [31:0] RESIDUE = 32'hDEBB20E3;   // CRC register after good frame incl. FCS (not inverted)
	 
	 
    function [31:0] crc8(input [31:0] c, input [7:0] b);
        integer i; reg [31:0] x;
        begin
            x = c ^ {24'd0, b};
            for (i = 0; i < 8; i = i + 1)
                x = x[0] ? (x >> 1) ^ 32'hEDB88320 : (x >> 1);
            crc8 = x;
        end
    endfunction

    reg [1:0]  st;
    reg [31:0] crc, sh;                  // sh = last 4 bytes (FCS delay line)
    reg [15:0] len;
    reg        ferr;

    always @(posedge clk) begin
        if (rst) begin
            st <= IDLE; crc <= 32'hFFFFFFFF; sh <= 0; len <= 0; ferr <= 0;
            d_data <= 0; d_valid <= 0; d_sof <= 0; f_end <= 0; f_good <= 0;
            cnt_good <= 0; cnt_bad <= 0;
        end else begin
            d_valid <= 1'b0; d_sof <= 1'b0; f_end <= 1'b0;
            case (st)
                IDLE: if (dv) st <= (din == 8'h55) ? PRE : SKIP;

                PRE:  if (!dv)                 st <= IDLE;
                      else if (din == 8'hD5) begin
                          st <= DATA; crc <= 32'hFFFFFFFF; len <= 0; ferr <= 0;
                      end
                      else if (din != 8'h55)   st <= SKIP;

                DATA: if (dv) begin
                          crc  <= crc8(crc, din);
                          sh   <= {sh[23:0], din};
                          ferr <= ferr | er;
                          if (len != 16'hFFFF) len <= len + 1'b1;
                          if (len >= 16'd4) begin          // oldest byte is now payload
                              d_data  <= sh[31:24];
                              d_valid <= 1'b1;
                              d_sof   <= (len == 16'd4);
                          end
                      end else begin
                          f_end  <= 1'b1;
                          f_good <= (crc == RESIDUE) && !ferr && (len >= 16'd64);
                          if ((crc == RESIDUE) && !ferr && (len >= 16'd64))
                               cnt_good <= cnt_good + 1'b1;
                          else cnt_bad  <= cnt_bad  + 1'b1;
                          st <= IDLE;
                      end

                SKIP: if (!dv) st <= IDLE;                 // not a valid preamble, wait out frame
            endcase
        end
    end
endmodule