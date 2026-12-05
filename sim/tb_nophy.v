
//To simulate this use this command below (the same dir applied)

//iverilog -g2012 -Wall -s tb_eth_top -o build/tb_nophy.vvp sim/tb_nophy.v sim/phy_model.v rtl/*.v
//vvp build/tb_nophy.vvp

`timescale 1ns/1ps
module tb_eth_top;
    reg clk = 0;  always #10 clk = ~clk;       // 50 MHz
    reg [1:0] key = 2'b11;
    wire [3:0] led;
    wire uart_tx;
    wire mdc, mdio, reset_n;
    pullup(mdio);

    eth_top #(.RESET_LOW_CYCLES(2000), .RESET_WAIT_CYCLES(4000),
              .LOOP_PAUSE_CYCLES(20000), .CLKS_PER_BIT(434)) dut (
        .CLOCK0_50(clk), .KEY(key), .LED(led), .FPGA_UART_TX(uart_tx),
        .NET_RX_CLK(1'b0), .NET_RX_CTRL(1'b0), .NET_RX_DATA(4'b0),
        .NET_TX_CLK(), .NET_TX_CTRL(), .NET_TX_DATA(),
        .NET_MDC(mdc), .NET_MDIO(mdio), .NET_RESET_n(reset_n));

    phy_model #(.ADDR(5'd3)) phy (.mdc(1'b0), .mdio(mdio));

    // UART receiver: print each completed line
    reg [7:0] ch; integer i; reg [8*100-1:0] line; integer n = 0; integer lines = 0;
    initial begin
        line = 0;
        forever begin
            @(negedge uart_tx);
            #(434*20*1.5);
            for (i = 0; i < 8; i = i + 1) begin ch[i] = uart_tx; #(434*20); end
            if (ch == 8'h0A) begin $display("[%0t] UART: %0s", $time, line); line = 0; lines = lines + 1; end
            else if (ch != 8'h0D) line = {line[8*99-1:0], ch};
        end
    end

    initial begin
        #60_000_000;
        $display("LED=%b reset_n=%b lines=%0d", led, reset_n, lines);
        $finish;
    end

//Uncomment this when want to see the waveforms of the design, otherwise while doing the VVP, it will not show the text output to verify in the terminal.
/*
    initial begin
        $dumpfile("tb_nophy.vcd");
        $dumpvars(0, tb_eth_top);
    end
*/

endmodule
