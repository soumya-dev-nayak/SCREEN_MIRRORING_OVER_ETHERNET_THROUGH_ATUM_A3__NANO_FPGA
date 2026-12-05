`timescale 1ns/1ps
module tb_rx;
    reg clk = 0; always #4 clk = ~clk;      // 125 MHz
    reg rst = 1;
    reg [3:0] d = 0; reg ctl = 0;
    wire [31:0] ts; wire [15:0] sf, se; wire [31:0] sb; wire [63:0] sh; wire st;

    rgmii_rx_capture dut (.rx_clk(clk), .rst_async(rst), .rxd_pad(d), .rxctl_pad(ctl),
        .ts(ts), .snap_frames(sf), .snap_bytes(sb), .snap_errs(se), .snap_hdr(sh), .snap_tog(st));

    // DDR drive: high nibble changes 1 ns after posedge (sampled at negedge),
    // low nibble changes 1 ns after negedge (sampled at next posedge).
    task send_byte(input [7:0] b, input dvv);
    begin
        @(posedge clk); #1 d = b[7:4]; ctl = dvv;
        @(negedge clk); #1 d = b[3:0]; ctl = dvv;
    end
    endtask

    integer i;
    initial begin
        #100 rst = 0;
        @(posedge clk);
        for (i = 0; i < 7; i = i + 1) send_byte(8'h55, 1'b1);   // preamble
        send_byte(8'hD5, 1'b1);                                  // SFD
        for (i = 0; i < 4; i = i + 1) send_byte(8'hA0 + i, 1'b1); // payload
        send_byte(8'h00, 1'b0);
        repeat (5) @(posedge clk);
        $display("frames=%0d bytes=%0d hdr=%h", dut.frames, dut.bytes, dut.hdr_r);
        if (dut.hdr_r == 64'h55555555555555D5 && dut.frames == 1)
            $display("PASS");
        else
            $display("FAIL");
        $finish;
    end
endmodule