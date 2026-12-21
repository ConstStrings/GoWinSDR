`timescale 1ns/1ps
// Capture the actual RTL transmitter, or replay channel-processed samples
// into the actual RTL receiver. No software replacement of Gardner/decoder.
module tb_rf_channel;
    reg clk=0,sym=0,byteclk=0,rst=0;
    // Fs ~= 30.72 MHz, Rs = Fs/4, byte clock = Fs/16 (1 ps precision).
    always #16.276 clk=~clk;
    always #65.104 sym=~sym;
    always #260.416 byteclk=~byteclk;
    reg [7:0] data=0; reg valid=0;
    wire ready; wire [11:0] di,dq;
    reg [11:0] ai=0,aq=0;
    wire [7:0] received; wire received_valid;
    integer capture,fd,trace,inp,rc,n,cycle=0,frames,bytes,first_length,f,b,v,si,sq;
    integer metrics,tx_clips=0,rx_clips=0;
    reg [1:0] last_state=0;
`ifdef LEGACY_SIGN
    localparam IQ_DIFFERENTIAL=0;
`else
    localparam IQ_DIFFERENTIAL=1;
`endif
`ifdef ENABLE_COSTAS
    localparam USE_COSTAS=1;
`else
    localparam USE_COSTAS=0;
`endif
`ifdef ENABLE_RRC
    localparam BYPASS_RRC=0;
`else
    localparam BYPASS_RRC=1;
`endif
`ifdef BURST_ONLY
    localparam IDLE_ENABLE=0;
`else
    localparam IDLE_ENABLE=1;
`endif
    rf_process #(.DIFFERENTIAL_IQ_ENABLE(IQ_DIFFERENTIAL),.COSTAS_ENABLE(USE_COSTAS),
        .RRC_BYPASS_ENABLE(BYPASS_RRC),.IDLE_CARRIER_ENABLE(IDLE_ENABLE)) dut(.sys_clk(clk),.rst_n(rst),.sample_clk(clk),
        .bb_symbol_clk(sym),.bb_byte_clk(byteclk),.tx_clk_in(byteclk),
        .tx_data_in(data),.tx_data_valid(valid),.tx_data_ready(ready),
        .dac_data_out_i1(di),.dac_data_out_q1(dq),
        .adc_data_in_i1(ai),.adc_data_in_q1(aq),.adc_in_valid(1'b1),
        .rx_data_out(received),.rx_data_valid(received_valid));
    task send_byte(input [7:0] value);
        begin
            @(negedge byteclk); data=value; valid=1;
            @(posedge byteclk); while(!ready) @(posedge byteclk);
        end
    endtask
    initial begin
        capture=$test$plusargs("capture");
        fd=$fopen(capture ? "tx_samples.txt" : "rx_events.txt","w");
        trace=$fopen("timing_trace.txt","w");
        repeat(5) @(negedge byteclk); rst=1;
        if(capture) begin
            inp=$fopen("payload.txt","r");
            rc=$fscanf(inp,"%d %d %d",frames,bytes,first_length);
            repeat(80) @(negedge byteclk);
            for(f=0;f<frames;f=f+1) begin
                send_byte('hEB);send_byte('h90);send_byte('hCA);send_byte('hD3);
                send_byte((f==0 ? first_length : bytes)>>8);send_byte(f==0 ? first_length : bytes);
                for(b=0;b<bytes;b=b+1) begin rc=$fscanf(inp,"%d",v);send_byte(v); end
                repeat(4) send_byte(0);
                @(negedge byteclk); valid=0;
                repeat(50) @(negedge byteclk);
            end
            repeat(400) @(negedge byteclk);
        end else begin
            inp=$fopen("channel_samples.txt","r");
            while(!$feof(inp)) begin
                rc=$fscanf(inp,"%d %d",si,sq);
                if(rc==2) begin @(negedge clk); ai=si; aq=sq; end
            end
            repeat(100) @(negedge clk);
        end
        metrics=$fopen(capture ? "tx_metrics.txt":"rx_metrics.txt","w");
        $fwrite(metrics,"%0d\n",capture ? tx_clips:rx_clips);$fclose(metrics);
        $fclose(fd);$fclose(trace);$fclose(inp);
        $display("PASS channel simulation completed cycles=%0d",cycle);$finish;
    end
    always @(posedge clk) if(rst) begin
        cycle=cycle+1;
        if(capture) begin
            $fwrite(fd,"%0d %0d\n",$signed(di),$signed(dq));
            if(dut.tx_rrc_clipped_i) tx_clips=tx_clips+1;
            if(dut.tx_rrc_clipped_q) tx_clips=tx_clips+1;
        end
        else begin
            if(dut.rx_rrc_clipped_i) rx_clips=rx_clips+1;
            if(dut.rx_rrc_clipped_q) rx_clips=rx_clips+1;
            if(dut.u_rf_dqpsk_decoder.deframe_state_dbg==1 && last_state!=1)
                $fwrite(fd,"H %0d\n",cycle);
            if(received_valid) $fwrite(fd,"P %0d %0d\n",cycle,received);
            if(dut.u_rf_dqpsk_decoder.frame_crc_done_dbg) $fwrite(fd,"E %0d\n",cycle);
            if(cycle%128==0) $fwrite(trace,"%0d %0d %0d %0d %0d %0d\n",cycle,
                dut.gardner_sync_u0.wn,$signed(dut.gardner_sync_u0.gardner_ted_inst.error),
                dut.costas_frequency_dbg,dut.costas_error_dbg,dut.costas_phase_dbg);
            last_state=dut.u_rf_dqpsk_decoder.deframe_state_dbg;
        end
    end
    initial begin #100000000; $fatal(1,"channel timeout"); end
endmodule
