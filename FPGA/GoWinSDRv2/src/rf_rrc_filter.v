// 25-tap RRC, alpha=.25, span=6 symbols, 4 samples/symbol.
// Q1.15 coefficients from Matlab/filter_coef_plain.txt (unit-energy).
// Symmetric direct form: pair -> multiply -> four adder levels -> round/saturate.
// Accept one time sample every clock. valid_in=0 inserts ZERO, never freezes time.
// Seven register stages (input captured at edge n appears after edge n+6).
module rf_rrc_filter (
    input wire clk,
    input wire rst_n,
    input wire valid_in,
    input wire signed [11:0] data_in,
    output reg signed [11:0] data_out,
    output wire valid_out,
    output reg clipped
);
    function signed [15:0] coefficient;
        input integer index;
        begin
            case(index)
                0: coefficient = -16'sd615;
                1: coefficient = 16'sd99;
                2: coefficient = 16'sd1071;
                3: coefficient = 16'sd1543;
                4: coefficient = 16'sd870;
                5: coefficient = -16'sd902;
                6: coefficient = -16'sd2793;
                7: coefficient = -16'sd3259;
                8: coefficient = -16'sd1053;
                9: coefficient = 16'sd3900;
                10: coefficient = 16'sd10196;
                11: coefficient = 16'sd15466;
                12: coefficient = 16'sd17518;
                default: coefficient = 16'sd0;
            endcase
        end
    endfunction
    wire signed [11:0] samples[0:24];
    reg signed [11:0] history[0:23];
    assign samples[0] = valid_in ? data_in : 12'sd0;
    genvar g;
    generate for(g=1;g<25;g=g+1) begin : g_history
        assign samples[g]=history[g-1];
    end endgenerate
    reg signed [12:0] pairs[0:12];
    reg signed [28:0] products[0:15];
    reg signed [29:0] level1[0:7];
    reg signed [30:0] level2[0:3];
    reg signed [31:0] level3[0:1];
    reg signed [32:0] total;
    reg [6:0] valid_pipe;
    assign valid_out = valid_pipe[6];
    wire signed [33:0] rounded = {total[32],total} +
        (total[32] ? 34'sd16383 : 34'sd16384);
    wire signed [33:0] scaled = rounded >>> 15;
    integer k;
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            for(k=0;k<24;k=k+1) history[k]<=0;
            for(k=0;k<13;k=k+1) pairs[k]<=0;
            for(k=0;k<16;k=k+1) products[k]<=0;
            for(k=0;k<8;k=k+1) level1[k]<=0;
            for(k=0;k<4;k=k+1) level2[k]<=0;
            for(k=0;k<2;k=k+1) level3[k]<=0;
            total<=0;data_out<=0;valid_pipe<=0;clipped<=0;
        end else begin
            history[0]<=samples[0];
            for(k=1;k<24;k=k+1) history[k]<=history[k-1];
            for(k=0;k<12;k=k+1)
                pairs[k]<={samples[k][11],samples[k]}+
                          {samples[24-k][11],samples[24-k]};
            pairs[12]<={samples[12][11],samples[12]};
            for(k=0;k<13;k=k+1) products[k]<=pairs[k]*coefficient(k);
            for(k=13;k<16;k=k+1) products[k]<=0;
            for(k=0;k<8;k=k+1)
                level1[k]<={products[2*k][28],products[2*k]}+
                           {products[2*k+1][28],products[2*k+1]};
            for(k=0;k<4;k=k+1)
                level2[k]<={level1[2*k][29],level1[2*k]}+
                           {level1[2*k+1][29],level1[2*k+1]};
            for(k=0;k<2;k=k+1)
                level3[k]<={level2[2*k][30],level2[2*k]}+
                           {level2[2*k+1][30],level2[2*k+1]};
            total<={level3[0][31],level3[0]}+{level3[1][31],level3[1]};
            if(scaled>34'sd2047) begin data_out<=12'sd2047;clipped<=1;end
            else if(scaled < -34'sd2048) begin data_out<=-12'sd2048;clipped<=1;end
            else begin data_out<=scaled[11:0];clipped<=0;end
            valid_pipe <= {valid_pipe[5:0],1'b1};
        end
    end
endmodule
