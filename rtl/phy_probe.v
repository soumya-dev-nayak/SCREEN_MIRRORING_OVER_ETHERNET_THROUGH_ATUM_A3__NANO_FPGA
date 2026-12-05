// -----------------------------------------------------------------------------
// phy_probe.v : M1/M2 sequencer. READ-ONLY with respect to PHY configuration.
//
//   1. Hold NET_RESET_n low, release, wait for the PHY to come out of reset.
//   2. Scan MDIO addresses 0..31 reading reg 0x02; the first address whose read
//      has a valid turnaround (PHY drove TA bit 2 low) is "found".
//   3. Loop forever: read BMCR, BMSR (twice, link bit latches), PHYIDR1/2,
//      PHYSTS, then RGMIICTL (0x0032) and RGMIIDCTL (0x0086) through the
//      REGCR/ADDAR indirect window; request a UART report; pause; repeat.
//
//  The only MDIO *writes* are to REGCR (0x0D) and ADDAR (0x0E). They set up the
//  indirect-access window. Nothing is ever written to 0x0032 or 0x0086.
// -----------------------------------------------------------------------------
module phy_probe #(
    parameter RESET_LOW_CYCLES  = 500_000,      // 10 ms @ 50 MHz
    parameter RESET_WAIT_CYCLES = 12_500_000,   // 250 ms @ 50 MHz (verify vs datasheet)
    parameter LOOP_PAUSE_CYCLES = 50_000_000,   // 1 s between reports
    parameter MDC_HALF_DIV      = 16            // MDC = 50 MHz / 32 = 1.5625 MHz
)(
    input  wire        clk,
    input  wire        rst,                     // sync, active high
    output reg         phy_reset_n,
    output wire        mdc,
    output wire        mdio_o,
    output wire        mdio_oe,
    input  wire        mdio_i,

    output reg         found,
    output reg  [4:0]  phy_addr,
    output reg  [15:0] r_bmcr, r_bmsr, r_id1, r_id2, r_sts, r_r32, r_r86,
    output reg         ta_err_seen,
    output reg         report_go,
    input  wire        report_busy
);
    localparam NSTEPS = 14;

    localparam [3:0] S_RST_LOW  = 4'd0,
                     S_RST_WAIT = 4'd1,
                     S_SCAN_GO  = 4'd2,
                     S_SCAN_WT  = 4'd3,
                     S_STEP_GO  = 4'd4,
                     S_STEP_WT  = 4'd5,
                     S_REPORT   = 4'd6,
                     S_REP_ACK  = 4'd7,
                     S_REP_WT   = 4'd8,
                     S_PAUSE    = 4'd9;

    reg  [3:0]  st;
    reg  [31:0] cnt;
    reg  [5:0]  step;
    reg  [4:0]  scan_addr;

    reg         m_start, m_rw;
    reg  [4:0]  m_pa, m_ra;
    reg  [15:0] m_wd;
    wire [15:0] m_rd;
    wire        m_busy, m_done, m_ta_err;

    mdio_master #(.CLK_DIV(MDC_HALF_DIV)) u_mdio (
        .clk(clk), .rst(rst),
        .start(m_start), .rw(m_rw), .phy_addr(m_pa), .reg_addr(m_ra), .wdata(m_wd),
        .rdata(m_rd), .busy(m_busy), .done(m_done), .ta_err(m_ta_err),
        .mdc(mdc), .mdio_o(mdio_o), .mdio_oe(mdio_oe), .mdio_i(mdio_i)
    );

    // step program: {rw, reg[4:0], wdata[15:0]}   rw=1 read, 0 write
    function [21:0] prog(input [5:0] s);
        case (s)
            6'd0:  prog = {1'b1, 5'h00, 16'h0000};   // BMCR
            6'd1:  prog = {1'b1, 5'h01, 16'h0000};   // BMSR (dummy, clears latched link-down)
            6'd2:  prog = {1'b1, 5'h01, 16'h0000};   // BMSR
            6'd3:  prog = {1'b1, 5'h02, 16'h0000};   // PHYIDR1
            6'd4:  prog = {1'b1, 5'h03, 16'h0000};   // PHYIDR2
            6'd5:  prog = {1'b1, 5'h11, 16'h0000};   // PHYSTS
            6'd6:  prog = {1'b0, 5'h0D, 16'h001F};   // REGCR: address mode, DEVAD=0x1F
            6'd7:  prog = {1'b0, 5'h0E, 16'h0032};   // ADDAR: target = RGMIICTL
            6'd8:  prog = {1'b0, 5'h0D, 16'h401F};   // REGCR: data mode, DEVAD=0x1F
            6'd9:  prog = {1'b1, 5'h0E, 16'h0000};   // read ADDAR -> RGMIICTL
            6'd10: prog = {1'b0, 5'h0D, 16'h001F};
            6'd11: prog = {1'b0, 5'h0E, 16'h0086};   // ADDAR: target = RGMIIDCTL
            6'd12: prog = {1'b0, 5'h0D, 16'h401F};
            6'd13: prog = {1'b1, 5'h0E, 16'h0000};   // read ADDAR -> RGMIIDCTL
            default: prog = 22'd0;
        endcase
    endfunction

    wire [21:0] cur = prog(step);

    always @(posedge clk) begin
        if (rst) begin
            st <= S_RST_LOW; cnt <= 32'd0; step <= 6'd0; scan_addr <= 5'd0;
            phy_reset_n <= 1'b0;
            m_start <= 1'b0; m_rw <= 1'b1; m_pa <= 5'd0; m_ra <= 5'd0; m_wd <= 16'd0;
            found <= 1'b0; phy_addr <= 5'd0; ta_err_seen <= 1'b0; report_go <= 1'b0;
            r_bmcr <= 16'd0; r_bmsr <= 16'd0; r_id1 <= 16'd0; r_id2 <= 16'd0;
            r_sts <= 16'd0; r_r32 <= 16'd0; r_r86 <= 16'd0;
        end else begin
            m_start   <= 1'b0;
            report_go <= 1'b0;
            case (st)
                S_RST_LOW: begin
                    phy_reset_n <= 1'b0;
                    if (cnt == RESET_LOW_CYCLES - 1) begin
                        cnt <= 32'd0; phy_reset_n <= 1'b1; st <= S_RST_WAIT;
                    end else cnt <= cnt + 32'd1;
                end
                S_RST_WAIT: begin
                    if (cnt == RESET_WAIT_CYCLES - 1) begin
                        cnt <= 32'd0; scan_addr <= 5'd0; found <= 1'b0; st <= S_SCAN_GO;
                    end else cnt <= cnt + 32'd1;
                end
                S_SCAN_GO: begin
                    m_start <= 1'b1; m_rw <= 1'b1; m_pa <= scan_addr; m_ra <= 5'h02;
                    st <= S_SCAN_WT;
                end
                S_SCAN_WT: if (m_done) begin
                    if (!m_ta_err) begin
                        found <= 1'b1; phy_addr <= scan_addr; step <= 6'd0; st <= S_STEP_GO;
                    end else if (scan_addr == 5'd31) begin
                        found <= 1'b0; st <= S_REPORT;      // nobody answered
                    end else begin
                        scan_addr <= scan_addr + 5'd1; st <= S_SCAN_GO;
                    end
                end
                S_STEP_GO: begin
                    m_start <= 1'b1; m_rw <= cur[21]; m_ra <= cur[20:16]; m_wd <= cur[15:0];
                    m_pa <= phy_addr; st <= S_STEP_WT;
                end
                S_STEP_WT: if (m_done) begin
                    if (cur[21] && m_ta_err) ta_err_seen <= 1'b1;
                    case (step)
                        6'd0:  r_bmcr <= m_rd;
                        6'd2:  r_bmsr <= m_rd;
                        6'd3:  r_id1  <= m_rd;
                        6'd4:  r_id2  <= m_rd;
                        6'd5:  r_sts  <= m_rd;
                        6'd9:  r_r32  <= m_rd;
                        6'd13: r_r86  <= m_rd;
                        default: ;
                    endcase
                    if (step == NSTEPS - 1) st <= S_REPORT;
                    else begin step <= step + 6'd1; st <= S_STEP_GO; end
                end
                S_REPORT: if (!report_busy) begin report_go <= 1'b1; st <= S_REP_ACK; end
                S_REP_ACK: st <= S_REP_WT;
                S_REP_WT:  if (!report_busy) begin cnt <= 32'd0; st <= S_PAUSE; end
                S_PAUSE: begin
                    if (cnt == LOOP_PAUSE_CYCLES - 1) begin
                        cnt <= 32'd0;
                        if (found) begin step <= 6'd0; st <= S_STEP_GO; end
                        else begin scan_addr <= 5'd0; st <= S_SCAN_GO; end
                    end else cnt <= cnt + 32'd1;
                end
                default: st <= S_RST_LOW;
            endcase
        end
    end
endmodule
