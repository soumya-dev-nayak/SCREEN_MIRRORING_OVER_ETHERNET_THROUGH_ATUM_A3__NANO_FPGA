`timescale 1ns/1ps
module tb_udp;
    reg clk = 0; always #4 clk = ~clk;
    reg rst = 1;
    reg [7:0] d_data = 0;
    reg d_valid = 0, d_sof = 0, f_end = 0, f_good = 0;
    wire        we;
    wire [16:0] waddr;
    wire [23:0] wdata;
    wire [15:0] cnt_rows, cnt_rej;

    udp_rx dut (.clk(clk), .rst(rst), .d_data(d_data), .d_valid(d_valid), .d_sof(d_sof),
                .f_end(f_end), .f_good(f_good), .we(we), .waddr(waddr), .wdata(wdata),
                .cnt_rows(cnt_rows), .cnt_rej(cnt_rej));

    integer errors = 0, wr_total = 0, pkt_wr = 0;
    reg [15:0] exp_row = 0;
    reg first = 0;

    // Every write must land at row*480 + n and carry {n[7:0], row[7:0], A5}
    always @(posedge clk) if (we) begin
        if (waddr !== exp_row*480 + pkt_wr) begin
            errors = errors + 1;
            $display("FAIL addr: got %0d exp %0d", waddr, exp_row*480 + pkt_wr);
        end
        if (wdata !== {pkt_wr[7:0], exp_row[7:0], 8'hA5}) begin
            errors = errors + 1;
            $display("FAIL data: got %h", wdata);
        end
        pkt_wr   = pkt_wr + 1;
        wr_total = wr_total + 1;
    end

    task put(input [7:0] v);
        begin
            @(posedge clk);
            d_data <= v; d_valid <= 1'b1; d_sof <= first;
            first = 1'b0;
        end
    endtask

    task send(input [15:0] dport, input [15:0] row, input [15:0] ulen,
              input integer npix, input [7:0] proto, input good);
        integer k;
        begin
            exp_row = row; pkt_wr = 0; first = 1'b1;
            repeat (6) put(8'hFF);                         // dst MAC
            repeat (5) put(8'h00);                         // src MAC
            put(8'h11);
            put(8'h08); put(8'h00);                        // EtherType IPv4
            put(8'h45); put(8'h00);                        // ver/IHL, DSCP
            put(8'h05); put(8'hC8);                        // total length (not checked)
            put(8'h00); put(8'h01); put(8'h00); put(8'h00);// id, flags
            put(8'h80); put(proto);                        // TTL, protocol
            put(8'h00); put(8'h00);                        // IP checksum
            put(8'hA9); put(8'hFE); put(8'h3B); put(8'h13);// src 169.254.59.19
            put(8'hA9); put(8'hFE); put(8'hFF); put(8'hFF);// dst 169.254.255.255
            put(8'h13); put(8'h88);                        // UDP src port
            put(dport[15:8]); put(dport[7:0]);             // UDP dst port
            put(ulen[15:8]);  put(ulen[7:0]);              // UDP length
            put(8'h00); put(8'h00);                        // UDP checksum
            put(8'h00); put(8'h07);                        // fid
            put(row[15:8]); put(row[7:0]);                 // row
            for (k = 0; k < npix; k = k + 1) begin
                put(k[7:0]); put(row[7:0]); put(8'hA5);
            end
            @(posedge clk);                                // like mac_rx: f_end right after last byte
            d_valid <= 1'b0; d_sof <= 1'b0; d_data <= 8'h00;
            f_end <= 1'b1; f_good <= good;
            @(posedge clk);
            f_end <= 1'b0; f_good <= 1'b0;
            repeat (10) @(posedge clk);
        end
    endtask

    task check(input integer er, input integer ej, input integer ew, input [191:0] name);
        begin
            if (cnt_rows !== er || cnt_rej !== ej || wr_total !== ew) begin
                errors = errors + 1;
                $display("FAIL %0s: rows=%0d(exp %0d) rej=%0d(exp %0d) writes=%0d(exp %0d)",
                         name, cnt_rows, er, cnt_rej, ej, wr_total, ew);
            end else $display("ok   %0s", name);
        end
    endtask

    initial begin
        repeat (5) @(posedge clk); rst <= 1'b0;
        repeat (3) @(posedge clk);

        send(5000,   0, 1452, 480, 8'd17, 1); check(1, 0,  480, "good row 0");
        send(5000, 269, 1452, 480, 8'd17, 1); check(2, 0,  960, "good row 269");
        send(5001,  10, 1452, 480, 8'd17, 1); check(2, 1,  960, "wrong port");
        send(5000, 270, 1452, 480, 8'd17, 1); check(2, 2,  960, "row 270 rejected");
        send(5000,  10, 1451, 480, 8'd17, 1); check(2, 3,  960, "wrong udp length");
        send(5000,  10, 1452, 480, 8'd6,  1); check(2, 3,  960, "TCP ignored");
        send(5000,  20, 1452, 480, 8'd17, 0); check(2, 4, 1440, "bad CRC: written, not counted");
        send(5000,   5, 1452, 100, 8'd17, 1); check(2, 5, 1540, "short packet");
        send(5000, 100, 1452, 480, 8'd17, 1); check(3, 5, 2020, "good after bad");

        if (errors == 0) $display("TB_UDP PASS"); else $display("TB_UDP FAIL (%0d)", errors);
        $finish;
    end
endmodule