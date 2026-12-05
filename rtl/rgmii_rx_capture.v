// rgmii_rx_capture.v : RGMII RX byte capture (M3b). Runs in the NET_RX_CLK domain.
module rgmii_rx_capture (
    input  wire        rx_clk,        // NET_RX_CLK, 125 MHz from PHY
    input  wire        rst_async,     // active high, from CLOCK0_50 domain
    input  wire [3:0]  rxd_pad,       // NET_RX_DATA[3:0]
    input  wire        rxctl_pad,     // NET_RX_CTRL
    output reg  [31:0] ts,            // free-running counter (for later sensor fusion)
    output reg  [15:0] snap_frames,   // frame count, snapshot
    output reg  [31:0] snap_bytes,    // DV-high byte count, snapshot
    output reg  [15:0] snap_errs,     // error byte count, snapshot
    output reg  [63:0] snap_hdr,      // first 8 bytes seen (preamble + SFD), snapshot
    output reg         snap_tog,       // toggles on every snapshot

    //mac pins
    output wire [7:0]  mac_d,     // byte stream, one per rx_clk
    output wire        mac_dv,
    output wire        mac_er,
    output wire        mac_rst   // synchronised reset, rx_clk domain

);
    // Reset synchroniser in the rx_clk domain
    reg [2:0] rsp;
    always @(posedge rx_clk or posedge rst_async)
        if (rst_async) rsp <= 3'b000;
        else           rsp <= {rsp[1:0], 1'b1};
    wire rst = ~rsp[2];

    // DDR input (GPIO IP). Assumed: dout[4:0] = rising sample, dout[9:5] = falling sample.
    wire [9:0] dout;
    rx_gpio u_gpio (.ck(rx_clk), .dout(dout), .pad_in({rxctl_pad, rxd_pad}));
    wire [4:0] r = dout[4:0];
    wire [4:0] f = dout[9:5];

    // Byte stream, one byte per rx_clk cycle
    reg [7:0] byte_q;
    reg       dv_q, err_q;
    always @(posedge rx_clk) begin
        byte_q <= {f[3:0], r[3:0]};
        dv_q   <= r[4];
        err_q  <= f[4] ^ r[4];
    end
    
    assign mac_d = byte_q;
    assign mac_dv = dv_q;  
    assign mac_er = err_q;  
    assign mac_rst = rst;


    reg        dv_d;
    reg [2:0]  hcnt;
    reg        hdr_done;
    reg [63:0] hdr_r;
    reg [15:0] frames, errs;
    reg [31:0] bytes;
    reg [23:0] snap_cnt;

    always @(posedge rx_clk) begin
        if (rst) begin
            ts <= 0; dv_d <= 0; hcnt <= 0; hdr_done <= 0; hdr_r <= 0;
            frames <= 0; errs <= 0; bytes <= 0; snap_cnt <= 0;
            snap_frames <= 0; snap_bytes <= 0; snap_errs <= 0; snap_hdr <= 0; snap_tog <= 0;
        end else begin
            ts    <= ts + 1;
            dv_d  <= dv_q;

            if (dv_q & ~dv_d) frames <= frames + 1;     // frame start
            if (dv_q) begin
                bytes <= bytes + 1;
                if (err_q) errs <= errs + 1;
                if (!hdr_done) begin                    // first 8 bytes overall
                    hdr_r    <= {hdr_r[55:0], byte_q};
                    hcnt     <= hcnt + 1;
                    if (hcnt == 3'd7) hdr_done <= 1'b1;
                end
            end

            // Snapshot every 2^24 cycles (~134 ms)
            snap_cnt <= snap_cnt + 1;
            if (&snap_cnt) begin
                snap_frames <= frames;
                snap_bytes  <= bytes;
                snap_errs   <= errs;
                snap_hdr    <= hdr_r;
                snap_tog    <= ~snap_tog;
            end
        end
    end
endmodule