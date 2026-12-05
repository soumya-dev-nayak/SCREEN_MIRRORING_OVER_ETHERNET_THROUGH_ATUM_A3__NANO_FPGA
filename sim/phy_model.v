`timescale 1ns/1ps
// Behavioral MDIO slave (clause 22 + REGCR/ADDAR indirect window). Sim only.
module phy_model #(parameter ADDR = 5'd3)(
    input  wire mdc,
    inout  wire mdio
);
    reg [15:0] regs [0:31];
    reg [15:0] ext  [0:255];
    reg        drv_oe, drv_o;
    assign mdio = drv_oe ? drv_o : 1'bz;

    integer ones, st, k;
    reg [1:0] op;  reg [4:0] pa, ra; reg [15:0] shw, rd;
    reg [1:0] cnt2; reg [4:0] cnt5; reg [4:0] e;
    reg match;

    initial begin
        drv_oe = 0; drv_o = 0; ones = 0; st = 0;
        for (k = 0; k < 32; k = k + 1)  regs[k] = 16'h0000;
        for (k = 0; k < 256; k = k + 1) ext[k]  = 16'h0000;
        regs[0]  = 16'h1140;  regs[1] = 16'h796D;
        regs[2]  = 16'h2000;  regs[3] = 16'hA231;
        regs[5'h11] = 16'hAC02;
        ext[8'h32] = 16'h00D3;  ext[8'h86] = 16'h0077;
    end

    function [15:0] read_reg(input [4:0] r);
        if (r == 5'h0E && regs[5'h0D][15:14] == 2'b01) read_reg = ext[regs[5'h0F & 5'h0E] [7:0]];
        else read_reg = regs[r];
    endfunction

    // st: 0 idle/preamble, 1 ST2, 2 OP(2), 3 PHYAD(5), 4 REGAD(5), 5 read-TA/data, 6 write-TA/data
    always @(posedge mdc) begin
        case (st)
        0: begin
            if (mdio === 1'b1) ones = ones + 1;
            else begin if (ones >= 32) st = 1; ones = 0; end
        end
        1: begin if (mdio === 1'b1) begin st = 2; cnt2 = 0; end else st = 0; end
        2: begin op = {op[0], mdio}; cnt2 = cnt2 + 1; if (cnt2 == 2) begin st = 3; cnt5 = 0; end end
        3: begin pa = {pa[3:0], mdio}; cnt5 = cnt5 + 1; if (cnt5 == 5) begin st = 4; cnt5 = 0; end end
        4: begin ra = {ra[3:0], mdio}; cnt5 = cnt5 + 1;
             if (cnt5 == 5) begin
                match = (pa == ADDR);
                e = 0;
                if (op == 2'b10) st = 5; else if (op == 2'b01) st = 6; else st = 0;
                rd = (ra == 5'h0E && regs[5'h0D][15:14] == 2'b01) ? ext[regs[5'h0E][7:0]] : regs[ra];
             end end
        5: begin // read: e counts rising edges after REGAD
             e = e + 1;
             if (match) begin
                if (e == 1) begin #200; drv_oe = 1; drv_o = 0; end              // TA2 = 0
                else if (e >= 2 && e <= 17) begin #200; drv_oe = 1; drv_o = rd[17-e]; end
                else begin #200; drv_oe = 0; st = 0; ones = 0; end
             end else if (e == 18) begin st = 0; ones = 0; end
           end
        6: begin // write: TA(2) then 16 data bits
             e = e + 1;
             if (e >= 3 && e <= 18) shw = {shw[14:0], mdio};
             if (e == 18) begin
                if (match) begin
                    if (ra == 5'h0E && regs[5'h0D][15:14] == 2'b01) ext[regs[5'h0E][7:0]] = shw; // not used in stage 1
                    else regs[ra] = shw;
                end
                st = 0; ones = 0;
             end
           end
        endcase
    end
endmodule
