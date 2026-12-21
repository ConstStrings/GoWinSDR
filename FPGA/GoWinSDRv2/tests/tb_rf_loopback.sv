`timescale 1ns/1ps
module tb_rf_loopback;
    reg clk=0,sym=0,byteclk=0,rst=0;
    always #5 clk=~clk;
    always #20 sym=~sym;
    always #80 byteclk=~byteclk;
    reg [7:0] data=0; reg valid=0;
    wire ready; wire [11:0] di,dq; wire dv;
    wire [7:0] received; wire received_valid;
    reg [11:0] delay_i[0:3], delay_q[0:3];
    localparam PAYLOAD_BYTES=1033, TOTAL=3*PAYLOAD_BYTES;
    integer phase=0,n,j,count=0; reg [7:0] expected[0:TOTAL-1];
    rf_process dut(.sys_clk(clk),.rst_n(rst),.sample_clk(clk),
        .bb_symbol_clk(sym),.bb_byte_clk(byteclk),.tx_clk_in(byteclk),
        .tx_data_in(data),.tx_data_valid(valid),.tx_data_ready(ready),
        .dac_data_out_i1(di),.dac_data_out_q1(dq),.dac_out_valid(dv),
        .adc_data_in_i1(delay_i[phase]),.adc_data_in_q1(delay_q[phase]),.adc_in_valid(1'b1),
        .rx_data_out(received),.rx_data_valid(received_valid));
    always @(posedge clk) begin
        delay_i[0]<=di; delay_q[0]<=dq;
        for(j=1;j<4;j=j+1) begin delay_i[j]<=delay_i[j-1]; delay_q[j]<=delay_q[j-1]; end
        if(received_valid && rst) begin
            if(count>=TOTAL || received!==expected[count])
                $fatal(1,"RF payload %0d got %h expected %h phase=%0d",count,received,expected[count],phase);
            count=count+1;
        end
    end
    task send_byte(input [7:0] b);
        begin
            @(negedge byteclk); data=b; valid=1;
            @(posedge byteclk); while(!ready) @(posedge byteclk);
        end
    endtask
    integer f;
    initial begin
        if($test$plusargs("phase1")) phase=1;
        if($test$plusargs("phase2")) phase=2;
        if($test$plusargs("phase3")) phase=3;
        for(n=0;n<TOTAL;n=n+1) expected[n]=(n*73+19)&255;
        repeat(5) @(negedge byteclk); rst=1;
        repeat(80) @(negedge byteclk);
        for(f=0;f<3;f=f+1) begin
            send_byte('hEB);send_byte('h90);send_byte('hCA);send_byte('hD3);
            send_byte(PAYLOAD_BYTES>>8);send_byte(PAYLOAD_BYTES);
            for(n=0;n<PAYLOAD_BYTES;n=n+1) send_byte(expected[f*PAYLOAD_BYTES+n]);
            repeat(4) send_byte(0);
            @(negedge byteclk); valid=0;
            if(!$test$plusargs("continuous")) repeat(50) @(negedge byteclk);
        end
        repeat(300) @(negedge byteclk);
        if(count!=TOTAL) $fatal(1,"RF loopback recovered %0d/%0d bytes phase=%0d wn=%0d err=%0d integral=%0d",count,TOTAL,phase,
            dut.gardner_sync_u0.wn,dut.gardner_sync_u0.gardner_ted_inst.error,dut.gardner_sync_u0.gardner_ted_inst.frequency_integral);
        $display("PASS RF loopback: 3 frames / %0d payload bytes phase=%0d",TOTAL,phase); $finish;
    end
endmodule
