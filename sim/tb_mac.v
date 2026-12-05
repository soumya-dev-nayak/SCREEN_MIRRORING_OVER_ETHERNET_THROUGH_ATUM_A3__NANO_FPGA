`timescale 1ns/1ps
module tb_mac;
    reg clk = 0; always #4 clk = ~clk;
    reg rst = 1;
    reg [7:0] din = 0; reg dv = 0, er = 0;
    wire [7:0] d_data; wire d_valid, d_sof, f_end, f_good;
    wire [15:0] cg, cb;

    mac_rx dut(clk, rst, din, dv, er, d_data, d_valid, d_sof, f_end, f_good, cg, cb);

    function [31:0] crc8(input [31:0] c, input [7:0] b);
        integer i; reg [31:0] x;
        begin x = c ^ {24'd0,b};
            for (i=0;i<8;i=i+1) x = x[0] ? (x>>1)^32'hEDB88320 : (x>>1);
            crc8 = x; end
    endfunction

    integer errors = 0, out_cnt = 0, sof_cnt = 0;
    always @(posedge clk) begin
        if (d_valid) out_cnt <= out_cnt + 1;
        if (d_sof)   sof_cnt <= sof_cnt + 1;
    end

    task b(input [7:0] v, input e); begin
        @(posedge clk); din <= v; dv <= 1; er <= e; end endtask

    // total = bytes after SFD incl. 4 FCS. corrupt: 0 none, 1 flip data bit, 2 PHY error
    task send(input integer total, input integer corrupt);
        integer i; reg [31:0] c; reg [7:0] v;
        begin
            c = 32'hFFFFFFFF;
            repeat (7) b(8'h55, 0);
            b(8'hD5, 0);
            for (i = 0; i < total-4; i = i + 1) begin
                v = i + 8'h10; c = crc8(c, v);
                b((corrupt==1 && i==10) ? v ^ 8'h01 : v, (corrupt==2 && i==5));
            end
            c = ~c;
            for (i = 0; i < 4; i = i + 1) b(c >> (8*i), 0);   // FCS, LSB first
            @(posedge clk); dv <= 0; er <= 0;
            repeat (12) @(posedge clk);                       // IFG
        end
    endtask

    task check(input integer eg, input integer eb, input integer eo, input [255:0] name);
        begin
            if (cg !== eg || cb !== eb || out_cnt !== eo) begin
                errors = errors + 1;
                $display("FAIL %0s: good=%0d(exp %0d) bad=%0d(exp %0d) out=%0d(exp %0d)",
                         name, cg, eg, cb, eb, out_cnt, eo);
            end else $display("ok   %0s", name);
        end
    endtask

    initial begin
        // independent CRC sanity: "123456789" -> 0xCBF43926
        begin : sanity
            reg [31:0] c; integer k; reg [71:0] s;
            s = "123456789"; c = 32'hFFFFFFFF;
            for (k = 8; k >= 0; k = k - 1) c = crc8(c, s[k*8 +: 8]);
            if (~c !== 32'hCBF43926) begin errors = errors+1; $display("FAIL crc sanity %h", ~c); end
            else $display("ok   crc sanity");
        end

        repeat (5) @(posedge clk); rst <= 0;
        send(64, 0);   check(1, 0, 60,  "good 64");
        send(1518, 0); check(2, 0, 60+1514, "good 1518");
        send(64, 1);   check(2, 1, 60+1514+60, "bad crc");       // payload still streamed
        send(64, 2);   check(2, 2, 60+1514+120, "phy error");
        send(40, 0);   check(2, 3, 60+1514+120+36, "runt");
        send(64, 0);   check(3, 3, 60+1514+120+36+60, "good after bad");
        if (sof_cnt !== 6) begin errors = errors+1; $display("FAIL sof count %0d", sof_cnt); end

        if (errors == 0) $display("TB_MAC PASS"); else $display("TB_MAC FAIL (%0d)", errors);
        $finish;
    end
endmodule