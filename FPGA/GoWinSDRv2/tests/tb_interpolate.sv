`timescale 1ns/1ps
// Gowin MULT_1716 is configured with registered inputs and output (2 cycles).
module Gowin_MULT_1716(output reg signed [32:0] dout,
    input signed [16:0] a, input signed [15:0] b, input clk, ce, reset);
    reg signed [16:0] ar;
    reg signed [15:0] br;
    always @(posedge clk) if (reset) begin ar<=0; br<=0; dout<=0; end
    else if (ce) begin ar<=a; br<=b; dout<=ar*br; end
endmodule

module tb_interpolate;
    reg clk=0, rst_n=0;
    always #5 clk=~clk;
    reg [11:0] i=0, q=0;
    reg [15:0] mu=0;
    wire [19:0] yi,yq;
    interpolate_filter dut(clk,rst_n,i,q,mu,yi,yq);
    integer n, failures=0, x0,x1=0,x2=0,x3=0,a,b,c,expected[0:4];
    integer last[0:3];
    initial begin
        for(n=0;n<5;n=n+1) expected[n]=0;
        repeat(4) @(negedge clk);
        rst_n=1;
        for(n=0;n<300;n=n+1) begin
            i=$random; q=i; mu=($random & 16'h7fff);
            x0=$signed(i)*8;
            a=(x0>>>1)-(x1>>>1)-(x2>>>1)+(x3>>>1);
            b=x1+(x1>>>1)-(x0>>>1)-(x2>>>1)-(x3>>>1);
            c=x2;
            expected[4]=expected[3]; expected[3]=expected[2];
            expected[2]=expected[1]; expected[1]=expected[0];
            expected[0]=((((a*$signed(mu))>>>15)*$signed(mu))>>>15)
                        +((b*$signed(mu))>>>15)+c;
            x3=x2; x2=x1; x1=x0;
            @(posedge clk); #1;
            if(n>=5 && ($signed(yi)!==expected[4] || yi!==yq)) begin
                if(failures<3) $display("interpolation mismatch n=%0d actual=%0d expected=%0d",n,$signed(yi),expected[4]);
                failures=failures+1;
            end
            @(negedge clk);
        end
        if(failures) $fatal(1,"interpolator mismatches=%0d",failures);
        $display("PASS interpolator: 295 random signed samples with varying mu"); $finish;
    end
endmodule
