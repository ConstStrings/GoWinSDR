`timescale 1ns/1ps
module tb_rrc;
    reg clk=0,rst=0,valid=0;
    always #5 clk=~clk;
    reg signed [11:0] data=0;
    wire signed [11:0] result;
    wire ready,clip;
    rf_rrc_filter dut(.clk(clk),.rst_n(rst),.valid_in(valid),
        .data_in(data),.data_out(result),.valid_out(ready),.clipped(clip));
    integer coeff[0:24],hist[0:24],expected[0:6],clip_expected[0:6];
    integer k,j,fd,rc,cycles=0,checked=0,saturated=0,n;
    reg [31:0] prng=32'h67031a19;
    longint signed accum,scaled;
    task reset_filter;
        begin
            @(negedge clk);rst=0;valid=0;data=0;cycles=0;
            for(j=0;j<25;j=j+1) hist[j]=0;
            for(j=0;j<7;j=j+1) begin expected[j]=0;clip_expected[j]=0;end
            repeat(3) @(negedge clk);
        end
    endtask
    task sample(input integer value,input integer active);
        begin
            @(negedge clk);rst=1;data=value;valid=active;
            for(j=24;j>0;j=j-1) hist[j]=hist[j-1];
            hist[0]=active ? value : 0;
            accum=0;
            for(j=0;j<25;j=j+1) accum=accum+longint'(hist[j])*coeff[j];
            scaled=(accum+(accum<0 ? 16383:16384)) >>> 15;
            for(j=6;j>0;j=j-1) begin expected[j]=expected[j-1];clip_expected[j]=clip_expected[j-1];end
            expected[0]=scaled>2047 ? 2047 : (scaled < -2048 ? -2048:scaled);
            clip_expected[0]=(scaled>2047 || scaled < -2048);
            cycles=cycles+1;
            @(posedge clk);#1;
            if(ready !== (cycles>=7)) $fatal(1,"RRC valid cycle=%0d",cycles);
            if(result !== expected[6] || clip !== clip_expected[6])
                $fatal(1,"RRC cycle=%0d got=%0d/%0d expected=%0d/%0d",cycles,result,clip,expected[6],clip_expected[6]);
            checked=checked+1;
            if(clip) saturated=saturated+1;
        end
    endtask
    initial begin
        fd=$fopen("filter_coef_plain.txt","r");
        if(!fd) $fatal(1,"missing reference coefficients");
        for(k=0;k<25;k=k+1) begin rc=$fscanf(fd,"%d",coeff[k]);if(rc!=1) $fatal(1,"coefficients");end
        $fclose(fd);
        reset_filter();
        sample(2047,1);repeat(60) sample(0,0);
        sample(-2048,1);repeat(60) sample(0,0);
        repeat(100) sample(2047,1);
        repeat(100) sample(-2048,1);
        for(n=0;n<2000;n=n+1) begin
            prng={prng[30:0],prng[31]^prng[21]^prng[1]^prng[0]};
            sample($signed(prng[11:0]),prng[16:14]!=0);
        end
        // Reset with nonzero history must discard all pre-reset samples.
        reset_filter();repeat(60) sample(0,0);
        // 4-sps symbol impulses and end-of-burst flush.
        for(n=0;n<1000;n=n+1) begin
            prng={prng[30:0],prng[31]^prng[21]^prng[1]^prng[0]};
            sample(prng[0] ? 1448:-1448,n%4==0);
        end
        repeat(80) sample(0,0);
        if(saturated==0) $fatal(1,"saturation not exercised");
        $display("PASS RRC: %0d bit-exact samples, signed impulse/random/zero insertion/reset/tail, %0d saturations",checked,saturated);
        $finish;
    end
    initial begin #1000000;$fatal(1,"RRC timeout");end
endmodule
