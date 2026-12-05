module phy_report #(
    parameter CLKS_PER_BIT = 434
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        go,
    input  wire        found,
    input  wire [4:0]  phy_addr,
    input  wire [15:0] id1, id2, bmcr, bmsr, sts, r32, r86,
    input  wire [15:0] rx_frames,
    input  wire [31:0] rx_bytes,
    input  wire [15:0] rx_errs,
    input  wire [63:0] rx_hdr,
    input  wire [15:0] mac_good,      
    input  wire [15:0] mac_bad,       
	 input  wire [15:0] udp_rows,
    input  wire [15:0] udp_rej,
    output wire        txd,
    output reg         busy
);
    localparam L1 = 71;               // PHY line
    localparam L2 = 48;               // RX line
    localparam L3 = 19;               // MAC line
    localparam L4 = 19;               // UDP line
    localparam MSG_LEN = L1 + L2 + L3 + L4;    // 157 bytes, still fits idx[7:0]

    function [7:0] hexc(input [3:0] n);
        hexc = (n < 4'd10) ? (8'h30 + {4'h0, n}) : (8'h37 + {4'h0, n});
    endfunction
    function [31:0] hexw(input [15:0] w);
        hexw = {hexc(w[15:12]), hexc(w[11:8]), hexc(w[7:4]), hexc(w[3:0])};
    endfunction

    wire [8*L1-1:0] msg1 = {
        "F=",     hexc({3'b000, found}),
        " PHY=",  hexc({3'b000, phy_addr[4]}), hexc(phy_addr[3:0]),
        " ID=",   hexw(id1), hexw(id2),
        " BMCR=", hexw(bmcr),
        " BMSR=", hexw(bmsr),
        " STS=",  hexw(sts),
        " R32=",  hexw(r32),
        " R86=",  hexw(r86),
        8'h0D, 8'h0A
    };
    wire [8*L2-1:0] msg2 = {
        "RX F=", hexw(rx_frames),
        " B=",   hexw(rx_bytes[31:16]), hexw(rx_bytes[15:0]),
        " E=",   hexw(rx_errs),
        " H=",   hexw(rx_hdr[63:48]), hexw(rx_hdr[47:32]),
                 hexw(rx_hdr[31:16]), hexw(rx_hdr[15:0]),
        8'h0D, 8'h0A
    };
    wire [8*L3-1:0] msg3 = {
        "MAC G=", hexw(mac_good),
        " B=",    hexw(mac_bad),
        8'h0D, 8'h0A
    };
	 
    wire [8*L4-1:0] msg4 = {
        "UDP R=", hexw(udp_rows),
        " X=",    hexw(udp_rej),
        8'h0D, 8'h0A
    };
	 
    wire [8*MSG_LEN-1:0] msg = {msg1, msg2, msg3, msg4};
	 
	 
    reg  [7:0] tx_data;
    reg        tx_valid;
    wire       tx_ready;
    reg  [7:0] idx;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .data(tx_data), .valid(tx_valid),
        .ready(tx_ready), .txd(txd)
    );

    always @(posedge clk) begin
        if (rst) begin
            busy <= 1'b0; idx <= 8'd0; tx_valid <= 1'b0; tx_data <= 8'd0;
        end else begin
            tx_valid <= 1'b0;
            if (!busy) begin
                if (go) begin busy <= 1'b1; idx <= 8'd0; end
            end else if (tx_ready && !tx_valid) begin
                if (idx == MSG_LEN) begin
                    busy <= 1'b0;
                end else begin
                    tx_data  <= msg[8*(MSG_LEN-1-idx) +: 8];
                    tx_valid <= 1'b1;
                    idx      <= idx + 8'd1;
                end
            end
        end
    end
endmodule