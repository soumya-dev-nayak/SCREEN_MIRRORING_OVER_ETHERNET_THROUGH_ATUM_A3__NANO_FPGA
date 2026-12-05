module eth_top #(
    parameter RESET_LOW_CYCLES  = 500_000,
    parameter RESET_WAIT_CYCLES = 12_500_000,
    parameter LOOP_PAUSE_CYCLES = 50_000_000,
    parameter CLKS_PER_BIT      = 434
)(
    input  wire        CLOCK0_50,
    input  wire [1:0]  KEY,
    input  wire [1:0]  SW,
    output wire [3:0]  LED,
    output wire        FPGA_UART_TX,

    // Ethernet PHY (DP83867, RGMII)
    input  wire        NET_RX_CLK,
    input  wire        NET_RX_CTRL,
    input  wire [3:0]  NET_RX_DATA,
    output wire        NET_TX_CLK,
    output wire        NET_TX_CTRL,
    output wire [3:0]  NET_TX_DATA,
    output wire        NET_MDC,
    inout  wire        NET_MDIO,
    output wire        NET_RESET_n,

    // HDMI (TFP410)
    inout  wire        HDMI_I2C_SCL,
    inout  wire        HDMI_I2C_SDA,
    output wire        HDMI_TX_HS,
    output wire        HDMI_TX_VS,
    output wire [23:0] HDMI_TX_D,
    output wire        HDMI_TX_DE,
    output wire        HDMI_TX_CLK_p,
    output wire        HDMI_ISEL,
    output wire        HDMI_PD_n
);
    wire clk = CLOCK0_50;

    // ---------------- declarations ----------------
    wire        mdio_o, mdio_oe, mdio_i;
    wire        found, ta_err_seen, report_go, report_busy;
    wire [4:0]  phy_addr;
    wire [15:0] r_bmcr, r_bmsr, r_id1, r_id2, r_sts, r_r32, r_r86;

    wire        rx_tog;
    wire [15:0] rxs_frames, rxs_errs;
    wire [31:0] rxs_bytes, rxs_ts;
    wire [63:0] rxs_hdr;
    wire [7:0]  mac_d;
    wire        mac_dv, mac_er, mac_rst;
    wire [7:0]  md_data;
    wire        md_valid, md_sof, md_end, md_good;
    wire [15:0] cnt_good, cnt_bad;
    wire        fb_we;
    wire [16:0] fb_waddr;
    wire [23:0] fb_wdata;
    wire [15:0] udp_rows, udp_rej;

    reg  [2:0]  tog_s = 3'b000;
    reg  [15:0] l_frames = 0, l_errs = 0, l_good = 0, l_bad = 0, l_rows = 0, l_rej = 0;
    reg  [31:0] l_bytes = 0;
    reg  [63:0] l_hdr = 0;
    reg         rx_tog_d = 1'b0;
    reg  [15:0] snap_good = 0, snap_bad = 0, snap_rows = 0, snap_rej = 0;

    // ---------------- reset: power-on delay + KEY[0] ----------------
    reg [15:0] por_cnt = 16'd0;
    wire       por_done = &por_cnt;
    always @(posedge clk) if (!por_done) por_cnt <= por_cnt + 16'd1;

    reg key0_s1 = 1'b1, key0_s2 = 1'b1;
    always @(posedge clk) begin key0_s1 <= KEY[0]; key0_s2 <= key0_s1; end

    reg rst = 1'b1;
    always @(posedge clk) rst <= !por_done || !key0_s2;

    // ---------------- PHY probe + report ----------------
    phy_probe #(
        .RESET_LOW_CYCLES (RESET_LOW_CYCLES),
        .RESET_WAIT_CYCLES(RESET_WAIT_CYCLES),
        .LOOP_PAUSE_CYCLES(LOOP_PAUSE_CYCLES)
    ) u_probe (
        .clk(clk), .rst(rst),
        .phy_reset_n(NET_RESET_n),
        .mdc(NET_MDC), .mdio_o(mdio_o), .mdio_oe(mdio_oe), .mdio_i(mdio_i),
        .found(found), .phy_addr(phy_addr),
        .r_bmcr(r_bmcr), .r_bmsr(r_bmsr), .r_id1(r_id1), .r_id2(r_id2),
        .r_sts(r_sts), .r_r32(r_r32), .r_r86(r_r86),
        .ta_err_seen(ta_err_seen),
        .report_go(report_go), .report_busy(report_busy)
    );

    assign NET_MDIO = mdio_oe ? mdio_o : 1'bz;
    assign mdio_i   = NET_MDIO;

    phy_report #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_report (
        .clk(clk), .rst(rst), .go(report_go),
        .found(found), .phy_addr(phy_addr),
        .id1(r_id1), .id2(r_id2), .bmcr(r_bmcr), .bmsr(r_bmsr),
        .sts(r_sts), .r32(r_r32), .r86(r_r86),
        .rx_frames(l_frames), .rx_bytes(l_bytes),
        .rx_errs(l_errs), .rx_hdr(l_hdr),
        .mac_good(l_good), .mac_bad(l_bad),
        .udp_rows(l_rows), .udp_rej(l_rej),
        .txd(FPGA_UART_TX), .busy(report_busy)
    );

    // ---------------- RGMII RX + MAC + UDP ----------------
    assign NET_TX_CLK  = 1'b0;
    assign NET_TX_CTRL = 1'b0;
    assign NET_TX_DATA = 4'b0000;

    rgmii_rx_capture u_rx (
        .rx_clk     (NET_RX_CLK),
        .rst_async  (rst),
        .rxd_pad    (NET_RX_DATA),
        .rxctl_pad  (NET_RX_CTRL),
        .ts         (rxs_ts),
        .snap_frames(rxs_frames),
        .snap_bytes (rxs_bytes),
        .snap_errs  (rxs_errs),
        .snap_hdr   (rxs_hdr),
        .snap_tog   (rx_tog),
        .mac_d      (mac_d),
        .mac_dv     (mac_dv),
        .mac_er     (mac_er),
        .mac_rst    (mac_rst)
    );

    mac_rx u_mac (
        .clk     (NET_RX_CLK),
        .rst     (mac_rst),
        .din     (mac_d),
        .dv      (mac_dv),
        .er      (mac_er),
        .d_data  (md_data),
        .d_valid (md_valid),
        .d_sof   (md_sof),
        .f_end   (md_end),
        .f_good  (md_good),
        .cnt_good(cnt_good),
        .cnt_bad (cnt_bad)
    );

    udp_rx u_udp (
        .clk     (NET_RX_CLK),
        .rst     (mac_rst),
        .d_data  (md_data),
        .d_valid (md_valid),
        .d_sof   (md_sof),
        .f_end   (md_end),
        .f_good  (md_good),
        .we      (fb_we),
        .waddr   (fb_waddr),
        .wdata   (fb_wdata),
        .cnt_rows(udp_rows),
        .cnt_rej (udp_rej)
    );

    // snapshots of the MAC/UDP counters (rx_clk domain, same toggle as the RX counters)
    always @(posedge NET_RX_CLK) begin
        rx_tog_d <= rx_tog;
        if (rx_tog ^ rx_tog_d) begin
            snap_good <= cnt_good;
            snap_bad  <= cnt_bad;
            snap_rows <= udp_rows;
            snap_rej  <= udp_rej;
        end
    end

    // cross to 50 MHz, frozen while a report is being printed
    always @(posedge clk) begin
        tog_s <= {tog_s[1:0], rx_tog};
        if ((tog_s[2] ^ tog_s[1]) && !report_busy) begin
            l_frames <= rxs_frames; l_bytes <= rxs_bytes;
            l_errs   <= rxs_errs;   l_hdr   <= rxs_hdr;
            l_good   <= snap_good;  l_bad   <= snap_bad;
            l_rows   <= snap_rows;  l_rej   <= snap_rej;
        end
    end

    // ---------------- HDMI output ----------------
    wire ninit_done;
    reset_release u_reset_release (.ninit_done(ninit_done));
    wire reset_n = ~ninit_done;

    wire i2c_rst_n;
    RESET_DELY u_RESET_DELY (.BUTTON(KEY[1]), .OSC_50(CLOCK0_50), .RESET_n(i2c_rst_n));

    assign HDMI_ISEL = reset_n;      // 1 = I2C mode
    assign HDMI_PD_n = 1'b1;

    wire [15:0] VEN_ID, DEV_ID;
    wire        tfp_ready;
    TFP410_I2C u_TFP410_I2C (
        .clk50       (CLOCK0_50),
        .reset_n     (i2c_rst_n),
        .i2c_clk     (HDMI_I2C_SCL),
        .i2c_dat     (HDMI_I2C_SDA),
        .SLAVE_ADDR_R(8'h78),
        .VEN_ID      (VEN_ID),
        .DEV_ID      (DEV_ID),
        .READY       (tfp_ready)
    );

    wire pclk, pll_locked;
    V_PLL u_V_PLL (.refclk(CLOCK0_50), .rst(1'b0), .outclk_0(pclk), .locked(pll_locked));

    wire       video_arst_n = pll_locked & reset_n;
    reg  [2:0] rst_pipe;
    always @(posedge pclk or negedge video_arst_n)
        if (!video_arst_n) rst_pipe <= 3'b000;
        else               rst_pipe <= {rst_pipe[1:0], 1'b1};
    wire video_rst_n = rst_pipe[2];

    reg [1:0] sw_sync;
    always @(posedge pclk) sw_sync <= {sw_sync[0], SW[0]};
    wire invert = sw_sync[1];

    wire        t0_de, t0_hs, t0_vs;
    wire [10:0] t0_x, t0_y;
    video_timing u_timing (.clk(pclk), .rst_n(video_rst_n),
                           .de(t0_de), .hs(t0_hs), .vs(t0_vs), .x(t0_x), .y(t0_y));

    wire [16:0] t1_addr;
    img_reader #(.IMG_W(480), .SHIFT(2)) u_reader (.clk(pclk), .x(t0_x), .y(t0_y), .addr(t1_addr));

    wire [23:0] t2_pix;
    frame_buffer u_frame_buffer (
        .wclk (NET_RX_CLK),
        .we   (fb_we),
        .waddr(fb_waddr),
        .wdata(fb_wdata),
        .rclk (pclk),
        .raddr(t1_addr),
        .rdata(t2_pix)
    );

    wire [23:0] t3_pix;
    pixel_proc u_proc (.clk(pclk), .invert(invert), .pix_in(t2_pix), .pix_out(t3_pix));

    wire t3_de, t3_hs, t3_vs;
    sync_delay #(.N(3), .W(3)) u_sync_delay (
        .clk (pclk),
        .din ({t0_de, t0_hs, t0_vs}),
        .dout({t3_de, t3_hs, t3_vs})
    );

    assign HDMI_TX_D     = t3_pix;
    assign HDMI_TX_DE    = t3_de;
    assign HDMI_TX_HS    = t3_hs;
    assign HDMI_TX_VS    = t3_vs;
    assign HDMI_TX_CLK_p = ~pclk;

    // ---------------- LEDs (assigned active-high, then inverted) ----------------
    reg [25:0] hb = 26'd0;
    always @(posedge clk) hb <= hb + 26'd1;

    wire id_match = (r_id1 == 16'h2000) && (r_id2[15:4] == 12'hA23);

    // LED[0] heartbeat, LED[1] PHY found, LED[2] ID match, LED[3] HDMI ready (PLL locked + TFP410 configured)
    wire [3:0] led_on = {pll_locked & tfp_ready, found && id_match, found, hb[25]};
    assign LED = ~led_on;

endmodule