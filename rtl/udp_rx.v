// udp_rx.v : M5. Parses Ethernet/IPv4/UDP from mac_rx payload, filters UDP port 5000,
// reads the 4-byte app header (fid, row), writes RGB pixels to the frame buffer.
// Runs in the NET_RX_CLK domain. Speculative writes; f_good only feeds the counters.
//
// Payload offsets (from dst MAC): 12-13 EtherType, 23 protocol, 36-37 UDP dst port,
// 38-39 UDP length, 42-43 fid, 44-45 row, 46..1485 RGB (480 px x 3 bytes).

module udp_rx #(
    parameter [15:0] UDP_PORT = 16'd5000,
    parameter        IMG_W    = 480,
    parameter        IMG_H    = 270
)(
    input  wire        clk,            // NET_RX_CLK
    input  wire        rst,            // use mac_rst (rx_clk domain)
    input  wire [7:0]  d_data,
    input  wire        d_valid,
    input  wire        d_sof,
    input  wire        f_end,
    input  wire        f_good,

    output reg         we,
    output reg  [16:0] waddr,
    output reg  [23:0] wdata,

    output reg  [15:0] cnt_rows,       // accepted rows
    output reg  [15:0] cnt_rej         // IPv4/UDP packets rejected
);
    localparam [10:0] RGB_START = 11'd46;
    localparam [10:0] RGB_END   = 11'd1485;
    localparam [10:0] FRAME_LEN = 11'd1486;   // RGB_END + 1

    reg  [10:0] idx;          // byte index, updated after each byte
    reg  [10:0] ix;           // byte index of the current byte (0 on SOF)
    reg  [7:0]  b_prev;
    reg         is_ip4, is_udp, port_ok, ihl_ok, pix_ok;
    reg  [15:0] len_udp, row;
    reg  [1:0]  pix_ph;
    reg  [7:0]  pr, pg;
    reg  [8:0]  col;

    always @(posedge clk) begin
        if (rst) begin
            idx <= 0; b_prev <= 0;
            is_ip4 <= 0; is_udp <= 0; port_ok <= 0; ihl_ok <= 0; pix_ok <= 0;
            len_udp <= 0; row <= 0; pix_ph <= 0; pr <= 0; pg <= 0; col <= 0;
            we <= 0; waddr <= 0; wdata <= 0;
            cnt_rows <= 0; cnt_rej <= 0;
        end else begin
            we <= 1'b0;

            // new frame: clear per-frame flags
            if (d_sof) begin
                is_ip4 <= 0; is_udp <= 0; port_ok <= 0; ihl_ok <= 0;
                pix_ok <= 0; pix_ph <= 0; col <= 0;
            end

            if (d_valid) begin
                // current byte index: 0 on SOF, otherwise the running count
                ix = d_sof ? 11'd0 : idx;
                idx <= (ix == 11'h7FF) ? ix : ix + 11'd1;

                case (ix)
                    11'd12: b_prev <= d_data;
                    11'd13: is_ip4 <= ({b_prev, d_data} == 16'h0800);
                    11'd14: ihl_ok <= (d_data == 8'h45);
                    11'd23: is_udp <= (d_data == 8'd17);
                    11'd36: b_prev <= d_data;
                    11'd37: port_ok <= ({b_prev, d_data} == UDP_PORT);
                    11'd38: len_udp[15:8] <= d_data;
                    11'd39: len_udp[7:0]  <= d_data;
                    11'd42: b_prev <= d_data;
                    11'd44: b_prev <= d_data;
                    11'd45: begin
                        row <= {b_prev, d_data};
                        // decided here, after row is captured on this same byte
                        pix_ok <= is_ip4 && is_udp && port_ok && ihl_ok
                                  && (len_udp == 16'd1452)
                                  && ({b_prev, d_data} < IMG_H);
                    end
                    default: ;
                endcase

                // pixel data
                if (ix >= RGB_START && ix <= RGB_END) begin
                    case (pix_ph)
                        2'd0: begin pr <= d_data; pix_ph <= 2'd1; end
                        2'd1: begin pg <= d_data; pix_ph <= 2'd2; end
                        2'd2: begin
                            pix_ph <= 2'd0;
                            if (pix_ok) begin
                                we    <= 1'b1;
                                waddr <= row[8:0] * IMG_W + col;
                                wdata <= {pr, pg, d_data};
                            end
                            col <= (col == IMG_W - 1) ? 9'd0 : col + 9'd1;
                        end
                    endcase
                end
            end

            // end of frame: count
            if (f_end) begin
                if (pix_ok && f_good && idx == FRAME_LEN)
                    cnt_rows <= cnt_rows + 1'b1;
                else if (is_ip4 && is_udp)
                    cnt_rej  <= cnt_rej + 1'b1;
            end
        end
    end
endmodule