`timescale 1ns/1ps
module tb_costas;
    reg clk=0,rst=0,valid=0;
    always #5 clk=~clk;
    reg signed [11:0] i=0,q=0;
    wire signed [11:0] oi,oq;
    wire ov;
    wire [31:0] phase;
    wire signed [31:0] freq;
    wire signed [13:0] error;
    costas dut(.rst_n(rst),.sample_clk(clk),.sample_valid(valid),
        .sample_i1(i),.sample_q1(q),.data_out_i(oi),.data_out_q(oq),
        .data_valid(ov),.phase_dbg(phase),.frequency_dbg(freq),.error_dbg(error));
    reg signed [13:0] fe=0;
    reg fv=0,fr=0;
    wire [31:0] fp;
    wire signed [31:0] ff;
    costas_loop_filter_new #(.MAX_FREQ_WORD(32'sd1000)) filter(
        .clk(clk),.rst_n(fr),.error_in(fe),.error_valid(fv),
        .phase_out(fp),.frequency_out(ff));
    integer a,b,k,n,amplitude,cfo,phdeg,symbol,expected,checks=0,count;
    reg [31:0] lfsr=32'h19581347;
    reg [31:0] saved_phase;
    real angle,ai,aq,eo,err2,freqsum,pi=3.141592653589793,avg,rms;
    function real absval(input real x);
        absval=x<0 ? -x:x;
    endfunction
    initial begin
        repeat(3) @(negedge clk);
        // LUT/quadrants including exactly +/-pi/2, pi; no vendor model.
        for(k=0;k<1024;k=k+1) begin
            expected=$rtoi(2047.0*$sin(2*pi*k/1024.0));
            if(absval($signed(dut.sine(k))-expected)>1) $fatal(1,"LUT index %0d",k);
        end
        // Exhaustive selected PD corners: true signed negation, not sign-bit XOR.
        for(a=0;a<7;a=a+1) for(b=0;b<7;b=b+1) begin
            case(a) 0:i=-2048;1:i=-1448;2:i=-1;3:i=0;4:i=1;5:i=1448;6:i=2047;endcase
            case(b) 0:q=-2048;1:q=-1448;2:q=-1;3:q=0;4:q=1;5:q=1448;6:q=2047;endcase
            force dut.data_out_i=i;force dut.data_out_q=q;#1;
            expected=(i<0 ? -q:q)-(q<0 ? -i:i);
            if(error!==expected) $fatal(1,"PD %0d %0d: %0d != %0d",i,q,error,expected);
            checks=checks+1;
        end
        release dut.data_out_i;release dut.data_out_q;
        // Saturation must happen before narrowing; both signs, invalid hold,
        // phase keeps advancing by frequency, reset clears both states.
        @(negedge clk);fr=1;fv=1;fe=8191;
        @(negedge clk);if(ff!=1000) $fatal(1,"positive anti-windup");
        fe=-8192;
        @(negedge clk);if(ff!=-1000) $fatal(1,"negative anti-windup");
        fv=0;saved_phase=fp;
        @(negedge clk);if(ff!=-1000 || fp!=(saved_phase-32'd1000)) $fatal(1,"invalid hold");
        fr=0;#1;if(ff!=0 || fp!=0) $fatal(1,"filter reset");
        // Mixer scaling and rotation endpoints, with the NCO fixed for this test.
        rst=1;valid=1;i=1448;q=1448;
        force dut.loop_filter.phase_out=32'd0;
        repeat(4) @(negedge clk);
        if(oi!=1447 || oq!=1447 || !ov) $fatal(1,"unity mixer %0d %0d",oi,oq);
        force dut.loop_filter.phase_out=32'h40000000;
        repeat(4) @(negedge clk);
        if(oi!=1447 || oq!=-1448) $fatal(1,"negative rotation %0d %0d",oi,oq);
        force dut.loop_filter.phase_out=32'h20000000;i=2047;q=2047;
        repeat(4) @(negedge clk);
        if(oi!=2047 || oq!=0) $fatal(1,"mixer positive saturation");
        i=-2048;q=-2048;
        repeat(4) @(negedge clk);
        if(oi!=-2048 || oq!=0) $fatal(1,"mixer negative saturation");
        valid=0;
        repeat(3) @(negedge clk);
        if(ov || oi!=0 || oq!=0) $fatal(1,"invalid sample not cleared");
        release dut.loop_filter.phase_out;
        // Independent random QPSK, constant-envelope 4 samples/symbol.
        // Test actual RTL residual phase modulo pi/2 and frequency estimate.
        for(a=0;a<3;a=a+1) for(b=0;b<7;b=b+1) begin
            amplitude=a==0 ? 128 : (a==1 ? 512 : 1200);
            case(b)
                0:begin cfo=0;phdeg=0;end
                1:begin cfo=0;phdeg=45;end
                2:begin cfo=1000;phdeg=75;end
                3:begin cfo=-1000;phdeg=-75;end
                4:begin cfo=10000;phdeg=30;end
                5:begin cfo=-10000;phdeg=-30;end
                6:begin cfo=30000;phdeg=15;end
            endcase
            rst=0;valid=0;i=0;q=0;repeat(4) @(negedge clk);rst=1;valid=1;
            err2=0;freqsum=0;count=0;
            for(n=0;n<30000;n=n+1) begin
                if(n%4==0) begin
                    lfsr={lfsr[30:0],lfsr[31]^lfsr[21]^lfsr[1]^lfsr[0]};
                    symbol=lfsr[1:0];
                end
                angle=phdeg*pi/180+2*pi*cfo*n/30720000.0;
                ai=symbol[0] ? amplitude : -amplitude;
                aq=symbol[1] ? amplitude : -amplitude;
                i=$rtoi(ai*$cos(angle)-aq*$sin(angle));
                q=$rtoi(ai*$sin(angle)+aq*$cos(angle));
                @(negedge clk);
                if(n>15000 && ov) begin
                    eo=$atan2(absval($itor(oq)),absval($itor(oi)))-pi/4;
                    err2=err2+eo*eo;freqsum=freqsum+freq*30720000.0/4294967296.0;count=count+1;
                end
            end
            rms=$sqrt(err2/count);avg=freqsum/count;
            $display("CARRIER amp=%0d phase=%0d cfo=%0d estimate=%f rms_deg=%f",amplitude,phdeg,cfo,avg,rms*180/pi);
            if(absval(avg-cfo)>200 || rms>0.035) $fatal(1,"carrier not locked");
        end
        $display("PASS Costas LUT, %0d detector corners, mixer, anti-windup, reset/valid and 21 carrier cases",checks);
        $finish;
    end
    initial begin #20000000;$fatal(1,"timeout");end
endmodule
