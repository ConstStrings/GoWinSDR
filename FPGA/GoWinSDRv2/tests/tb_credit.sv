`timescale 1ns/1ps
module tb_credit;
    reg rx=0,tx=0,rst=0,frame_end=0,grant=0;
    always #4 rx=~rx;
    always #5 tx=~tx;
    reg [15:0] credit=0;
    wire request,valid,start; wire [7:0] data;
    eth_credit_status dut(.eth_rx_clk(rx),.eth_rx_rst_n(rst),.rx_frame_end(frame_end),
        .credit_value(credit),.eth_tx_clk(tx),.eth_tx_rst_n(rst),.tx_grant(grant),
        .tx_request(request),.tx_data(data),.tx_data_valid(valid),.tx_frame_start(start));
    integer n=0,reports=0,j,before_heartbeat; reg [71:0] packet; reg [15:0] latest=0;
    always @(negedge tx) begin
        grant<=request;
        if(start) n=0;
        if(valid) begin
            packet={packet[63:0],data}; n=n+1;
            if(n==9) begin
                if(packet[71:32]!==40'h4352454401) $fatal(1,"bad CRED framing");
                if(packet[15:0]>=2 && packet[31:16] !== (packet[15:0]^16'ha55a))
                    $fatal(1,"torn credit/sequence snapshot");
                latest=packet[31:16]; reports=reports+1;
            end
        end
    end
    initial begin
        #40; rst=1;
        @(negedge rx); frame_end=1;
        @(negedge rx); frame_end=0;
        #1000;
        if(!reports || latest!=0) $fatal(1,"missing initial zero-credit report");
        // No new UDP packet is sent. FIFO drainage must wake a stopped host.
        @(negedge rx); credit=1;
        #2000;
        if(latest!=1) $fatal(1,"credit remains zero after FIFO drainage");
        // Update the source during transmission; every serialized pair must
        // belong to one RX-domain snapshot, even if reports are coalesced.
        for(j=2;j<82;j=j+1) begin
            @(negedge rx); credit=j^16'ha55a; frame_end=1;
            @(negedge rx); frame_end=0;
            repeat(3) @(negedge rx);
        end
        #1000; before_heartbeat=reports;
        #1100000;
        if(reports<=before_heartbeat) $fatal(1,"missing idle heartbeat");
        $display("PASS CRED: capacity recovery, coherent snapshots and idle heartbeat"); $finish;
    end
endmodule
