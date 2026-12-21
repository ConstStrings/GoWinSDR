`timescale 1ns/1ps
// Behavioral contracts from the checked-in FIFO IPC: standard FIFO,
// FWFT=false, OUTPUT_REG=false. Q updates on the accepting read edge.
module fifo_rf_databuf(input [7:0] Data,input WrClk,RdClk,WrEn,RdEn,
    output reg [7:0] Q=0,output Empty,Full);
    reg [7:0] mem[0:31]; integer w=0,r=0;
    assign Empty=(w==r); assign Full=(w-r==32);
    always @(posedge WrClk) if(WrEn&&!Full) begin mem[w%32]<=Data; w<=w+1; end
    always @(posedge RdClk) if(RdEn&&!Empty) begin Q<=mem[r%32]; r<=r+1; end
endmodule
module fifo_rf(input [11:0] Data,input WrClk,RdClk,WrEn,RdEn,
    output reg [11:0] Q=0,output Empty,Full,Almost_Empty,Almost_Full);
    reg [11:0] mem[0:8191]; integer w=0,r=0;
    assign Empty=(w==r); assign Full=(w-r==8192);
    assign Almost_Empty=(w-r<=8); assign Almost_Full=(w-r>=8188);
    always @(posedge WrClk) if(WrEn&&!Full) begin mem[w%8192]<=Data; w<=w+1; end
    always @(posedge RdClk) if(RdEn&&!Empty) begin Q<=mem[r%8192]; r<=r+1; end
endmodule
module RRC_FIR_Filter_Top(input clk,rstn,fir_valid_i,fir_sync_i,
    input [11:0] fir_data_i,output fir_rfi_o,fir_valid_o,fir_sync_o,
    output [26:0] fir_data_o);
    assign fir_valid_o=0; assign fir_data_o=0;
    assign fir_rfi_o=1; assign fir_sync_o=0;
endmodule

module tb_tx_stream;
    reg clk=0, sym=0, byteclk=0,rst=0;
    always #5 clk=~clk;
    always #20 sym=~sym;
    always #80 byteclk=~byteclk;
    reg [7:0] data=0; reg valid=0;
    wire ready;
    rf_process #(.IDLE_CARRIER_ENABLE(0),.TX_TRAINING_SYMBOLS(0)) dut(.sys_clk(clk),.rst_n(rst),
        .sample_clk(clk),.bb_symbol_clk(sym),.bb_byte_clk(byteclk),
        .adc_data_in_i1(12'd0),.adc_data_in_q1(12'd0),.adc_in_valid(1'b1),
        .tx_data_in(data),.tx_clk_in(byteclk),.tx_data_valid(valid),.tx_data_ready(ready));
    integer n,done=0,symbols=0,errors=0,rrc_impulses=0;
    always @(posedge clk) if(rst && !dut.RRC_BYPASS_ENABLE) begin
        if(dut.dac_tx_state==dut.DAC_TX_LOAD) rrc_impulses=rrc_impulses+1;
        if(dut.tx_rrc_clipped_i || dut.tx_rrc_clipped_q) $fatal(1,"TX RRC clipped");
    end
    reg [7:0] expected[0:63];
    reg [1:0] phase=0, expected_phase, dibit;
    // Exercise an arbitrary backpressure boundary in the encoder pipeline.
    initial begin
        if($test$plusargs("stall")) begin
            wait(symbols==23); @(negedge sym);
            force dut.stall_pipeline=1'b1;
            repeat(9) @(negedge sym);
            release dut.stall_pipeline;
        end
    end
    initial begin
        for(n=0;n<64;n=n+1) expected[n]=(n*73+19)&255;
        repeat(5) @(negedge byteclk); rst=1;
        for(n=0;n<64;n=n+1) begin
            @(negedge byteclk);
            data=expected[n]; valid=1;
            @(posedge byteclk); while(!ready) @(posedge byteclk);
        end
        @(negedge byteclk); valid=0;
        repeat(200) @(negedge byteclk);
        if(done!=64 || symbols!=256 || errors) $fatal(1,"TX bytes=%0d symbols=%0d errors=%0d",done,symbols,errors);
        if(!dut.RRC_BYPASS_ENABLE && (rrc_impulses!=256 || dut.dac_data_out_i1!=0 || dut.dac_data_out_q1!=0))
            $fatal(1,"TX RRC symbol count or unflushed tail: %0d",rrc_impulses);
        $display("PASS TX stream: 64 bytes / 256 symbols, exact payload and valid alignment"); $finish;
    end
    always @(posedge sym) if(rst) begin
        if(dut.qpsk_byte_done) begin
            if(done>=64 || dut.tx_byte_hold!==expected[done]) begin
                if(errors<3) $display("TX byte %0d got %h expected %h",done,dut.tx_byte_hold,expected[done]);
                errors=errors+1;
            end
            done=done+1;
        end
        if(dut.fifo_wr_en) begin
            if(symbols<256) begin
                dibit=(expected[symbols/4] >> (6-2*(symbols%4)))&3;
                expected_phase=dut.u_rf_dqpsk_encoder.dqpsk_encode(phase,dibit);
                if({~dut.dac_i_12b[11],~dut.dac_q_12b[11]}!==expected_phase) errors=errors+1;
                phase=expected_phase;
            end else errors=errors+1;
            symbols=symbols+1;
        end
    end
endmodule
