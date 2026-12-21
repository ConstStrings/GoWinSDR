`timescale 1ns/1ps
// Actual queue -> RF TX -> ideal delayed channel -> timing/decoder/deframer.
// Does not model AD936x, analog RF, RGMII PHY or DDR PHY.
module tb_system_loopback;
    reg sys=0,eth=0,sample=0,symbol=0,byteclk=0,rst=0;
    always #10 sys=~sys;
    always #4 eth=~eth;
    always #16.25 sample=~sample;
    always #65 symbol=~symbol;
    always #260 byteclk=~byteclk;
    reg [7:0] data=0; reg valid=0,frame_end=0; reg [15:0] length=0;
    wire [7:0] queued,decoded; wire queued_valid,ready,decoded_valid,drop;
    wire [15:0] credit;
    wire [11:0] di,dq; reg [11:0] ai=0,aq=0,bi=0,bq=0;
    eth2rf_ddr_queue queue(.sys_clk(sys),.rst_n(rst),.eth_rx_clk(eth),
        .rx_data(data),.rx_data_valid(valid),.rx_frame_end(frame_end),.udp_length(length),
        .rf_tx_clk(byteclk),.rf_tx_ready(ready),.rf_tx_data(queued),.rf_tx_valid(queued_valid),
        .credit_packets_dbg(credit),.ingress_drop(drop));
    rf_process rf(.sys_clk(sys),.rst_n(rst),.sample_clk(sample),
        .bb_symbol_clk(symbol),.bb_byte_clk(byteclk),.tx_clk_in(byteclk),
        .tx_data_in(queued),.tx_data_valid(queued_valid),.tx_data_ready(ready),
        .dac_data_out_i1(di),.dac_data_out_q1(dq),
        .adc_data_in_i1(bi),.adc_data_in_q1(bq),.adc_in_valid(1'b1),
        .rx_data_out(decoded),.rx_data_valid(decoded_valid));
    reg [7:0] expected[0:12000]; integer nw=0,nr=0,i,j,len;
    always @(posedge sample) begin
        ai<=di; aq<=dq; bi<=ai; bq<=aq;
        if(rst && decoded_valid) begin
            if(nr>=nw || decoded!==expected[nr])
                $fatal(1,"system payload %0d got %h expected %h",nr,decoded,expected[nr]);
            nr=nr+1;
        end
    end
    always @(posedge eth) if(drop) $fatal(1,"system ingress dropped frame");
    initial begin
        #100; rst=1; queue.u_ddr3.pressure=1;
        for(i=0;i<9;i=i+1) begin
            // Include ACK-sized packets, file chunks and non-aligned tails.
            case(i%3) 0:len=1033; 1:len=9; 2:len=23; endcase
            @(negedge eth); while(credit==0) @(negedge eth);
            length=len+8;
            repeat(3) @(negedge eth);
            for(j=0;j<len;j=j+1) begin
                data=(j*37+i*11)&255; valid=1; expected[nw]=data; nw=nw+1;
                @(negedge eth);
            end
            valid=0; frame_end=1; @(negedge eth); frame_end=0;
            repeat(20) @(negedge eth);
        end
        wait(nr==nw); repeat(100) @(negedge byteclk);
        $display("PASS system loopback: DDR stalls -> RF training -> Gardner -> %0d payload bytes",nr);
        $finish;
    end
    initial begin #20000000; $fatal(1,"system timeout: %0d/%0d bytes",nr,nw); end
endmodule
