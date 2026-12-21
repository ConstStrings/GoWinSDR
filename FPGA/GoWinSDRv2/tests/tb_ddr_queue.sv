`timescale 1ns/1ps
// Controller-side behavioral model, not a DDR PHY/timing model.
module Gowin_PLL_DDR(input clkin,mdclk,reset,output clkout0,clkout1,clkout2,lock);
    assign clkout0=clkin; assign clkout1=clkin; assign clkout2=clkin; assign lock=!reset;
endmodule
module DDR3_Memory_Interface_200(input clk,memory_clk,pll_lock,rst_n,
    output clk_out,ddr_rst,init_calib_complete,pll_stop,cmd_ready,wr_data_rdy,
    input [2:0] cmd,input cmd_en,input [28:0] addr,input [127:0] wr_data,
    input wr_data_en,wr_data_end,input [15:0] wr_data_mask,
    output reg [127:0] rd_data=0,output reg rd_data_valid=0,output rd_data_end,
    input sr_req,ref_req,burst,output sr_ack,ref_ack,
    output [14:0] O_ddr_addr,output [2:0] O_ddr_ba,
    output O_ddr_cs_n,O_ddr_ras_n,O_ddr_cas_n,O_ddr_we_n,O_ddr_clk,O_ddr_clk_n,
    O_ddr_cke,O_ddr_odt,O_ddr_reset_n,output [1:0] O_ddr_dqm,
    inout [15:0] IO_ddr_dq,inout [1:0] IO_ddr_dqs,IO_ddr_dqs_n);
    reg [127:0] mem[0:4095]; integer ticks=0,j;
    reg pressure=0;
    reg have_cmd=0,have_data=0;
    reg [28:0] write_addr;
    reg [127:0] write_data;
    reg [15:0] write_mask;
    assign clk_out=clk; assign ddr_rst=!rst_n;
    assign init_calib_complete=rst_n; assign pll_stop=0;
    assign cmd_ready=!pressure || ticks%7<4;
    assign wr_data_rdy=!pressure || ticks%5<2;
    assign rd_data_end=rd_data_valid;
    always @(posedge clk) begin
        ticks<=ticks+1; rd_data_valid<=0;
        if(cmd_en && cmd_ready) begin
            if(cmd==1) begin
                rd_data<=mem[(addr>>3)%4096]; rd_data_valid<=1;
            end else begin
                if(have_cmd) $fatal(1,"duplicate write command");
                write_addr<=addr; have_cmd<=1;
            end
        end
        if(wr_data_en && wr_data_rdy) begin
            if(have_data) $fatal(1,"duplicate write data");
            write_data<=wr_data; write_mask<=wr_data_mask; have_data<=1;
        end
        if(have_cmd && have_data) begin
            for(j=0;j<16;j=j+1) if(!write_mask[j])
                mem[(write_addr>>3)%4096][j*8+:8]<=write_data[j*8+:8];
            have_cmd<=0; have_data<=0;
        end
    end
endmodule

module tb_ddr_queue;
    reg sys=0,rx=0,rf=0,rst=0;
    always #10 sys=~sys; // 50 MHz controller
    always #4 rx=~rx; // gigabit Ethernet
    always #260 rf=~rf; // about 1.92 Mbyte/s
    reg [7:0] data=0; reg valid=0,frame_end=0,ready=1;
    reg [15:0] length=0;
    wire [7:0] out; wire out_valid,drop; wire [15:0] credit;
    eth2rf_ddr_queue dut(.sys_clk(sys),.rst_n(rst),.eth_rx_clk(rx),
        .rx_data(data),.rx_data_valid(valid),.rx_frame_end(frame_end),.udp_length(length),
        .rf_tx_clk(rf),.rf_tx_ready(ready),.rf_tx_data(out),.rf_tx_valid(out_valid),
        .credit_packets_dbg(credit),.ingress_drop(drop));
    reg [7:0] expected[0:20000]; integer nw=0,nr=0,i,j,len,frames=0;
    task append(input [7:0] value); begin expected[nw]=value; nw=nw+1; end endtask
    task send_frame(input integer size,input integer seed);
        begin
            @(negedge rx); while(credit==0) @(negedge rx);
            append('hEB); append('h90); append('hCA); append('hD3);
            append(size>>8); append(size);
            length=size+8;
            repeat(3) @(negedge rx); // UDP header precedes its payload
            for(j=0;j<size;j=j+1) begin
                data=(seed+j*37)&255; valid=1; append(data); @(negedge rx);
            end
            valid=0; frame_end=1; @(negedge rx); frame_end=0;
            repeat(4) append(0);
            // Allow formatter to append RF trailer.
            repeat(20) @(negedge rx);
            frames=frames+1;
        end
    endtask
    always @(posedge rf) if(rst && ready && out_valid) begin
        if(nr>=nw || out!==expected[nr])
            $fatal(1,"DDR byte %0d got %h expected %h",nr,out,expected[nr]);
        nr=nr+1;
    end
    always @(posedge rx) if(drop) $fatal(1,"dropped frame despite credit");
    initial begin
        #100; rst=1;
        if($test$plusargs("pressure")) dut.u_ddr3.pressure=1;
        for(i=0;i<20;i=i+1) begin
            case(i%5) 0:len=9; 1:len=1033; 2:len=1472; 3:len=23; 4:len=17; endcase
            send_frame(len,i*11);
        end
        wait(nr==nw); repeat(50) @(negedge rf);
        if(nr!=nw) $fatal(1,"unexpected extra bytes");
        $display("PASS DDR queue: %0d frames, %0d bytes, tails and backpressure",frames,nr); $finish;
    end
    initial begin #20000000; $fatal(1,"DDR timeout: %0d/%0d bytes",nr,nw); end
endmodule
