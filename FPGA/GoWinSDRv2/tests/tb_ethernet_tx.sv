`timescale 1ns/1ps
module GMII_PLL(input clkin,mdclk,output clkout0,clkout1);
    assign clkout0=clkin; assign clkout1=clkin;
endmodule
module eth_DDR(input [3:0] din,input clk,output [7:0] q); assign q={din,din}; endmodule
module eth_rxdv_ddr(input din,clk,output [1:0] q); assign q={din,din}; endmodule
module GMII2RGMII(input clk,input [7:0] din,output [3:0] q); assign q=din[3:0]; endmodule
module ODDR(input D0,D1,TX,CLK,output Q0,Q1); assign Q0=D0; assign Q1=D1; endmodule
module IODELAY #(parameter integer C_STATIC_DLY=0)(input DI,SDTAP,VALUE,input [7:0] DLYSTEP,output DO,DF);
    assign #(0.0125*(C_STATIC_DLY+1)) DO=DI;
    assign DF=1'b1;
endmodule
module tb_ethernet_tx;
    reg clk=0,rxclk=0,rst=0,start=0,valid=0; reg [7:0] data=0; wire ready;
    always #4 clk=~clk;
    always #4.3 rxclk=~rxclk;
    reg [7:0] rx_byte=0;
    reg rx_valid=0;
    reg [7:0] incoming[0:1599];
    reg [47:0] host_mac;
    reg [31:0] host_ip;
    reg [15:0] host_port;
    integer rx_seen=0,rx_ends=0;
    integer reset_glitches=0;
    eth_transceiver dut(.sys_clk(clk),.rst_n(rst),.RGMII_RXCLK(rxclk),
        .RGMII_RXD(4'd0),.RGMII_RXDV(1'b0),.tx_data(data),.tx_data_valid(valid),
        .tx_frame_start(start),.tx_ready(ready));
    integer sizes[0:3]; integer i,j,n,len,sum,k; reg [7:0] packet[0:1599];
    // Emulate a short decode hazard after binary MAC(3)->IP(4). The
    // physical FPGA once cleared CRC at this boundary. The state is restored
    // before the next clock, so the byte sequence itself must stay unchanged.
    initial begin
        wait(rst);
        forever begin
            wait(dut.tx_state==4'd4);
            #0.2;
            force dut.tx_state=4'd2;
            #0.05;
            release dut.tx_state;
            dut.tx_state=4'd4;
            reset_glitches=reset_glitches+1;
            wait(dut.tx_state!=4'd4);
        end
    end
    reg [31:0] reference_crc;
    // Exercise the real parser after the IDDR boundary, with unrelated RX
    // and TX clocks. Physical RGMII setup/hold is a board-level check.
    always @(posedge rxclk) if(rst) begin
        if(dut.rx_data_valid) begin
            if(dut.rx_data!==((rx_seen*37+i*11)&255)) $fatal(1,"RX payload mismatch %0d",rx_seen);
            if(dut.udp_length!==len+8) $fatal(1,"RX UDP length mismatch");
            rx_seen=rx_seen+1;
        end
        if(dut.rx_frame_end) rx_ends=rx_ends+1;
    end
    task send_udp;
        integer b;
        begin
            for(b=0;b<1600;b=b+1) incoming[b]=0;
            for(b=0;b<7;b=b+1) incoming[b]=8'h55;
            incoming[7]=8'hd5;
            for(b=0;b<6;b=b+1) begin
                incoming[8+b]=(48'h123456789012>>(8*(5-b)))&255;
                incoming[14+b]=(host_mac>>(8*(5-b)))&255;
            end
            incoming[20]=8'h08; incoming[22]=8'h45;
            incoming[24]=(len+28)>>8; incoming[25]=(len+28)&255;
            incoming[30]=64; incoming[31]=17;
            for(b=0;b<4;b=b+1) begin
                incoming[34+b]=(host_ip>>(8*(3-b)))&255;
                incoming[38+b]=(32'hc0a80302>>(8*(3-b)))&255;
            end
            incoming[42]=host_port>>8; incoming[43]=host_port&255;
            incoming[44]=8'h80; incoming[46]=(len+8)>>8; incoming[47]=(len+8)&255;
            for(b=0;b<len;b=b+1) incoming[50+b]=(b*37+i*11)&255;
            rx_seen=0; rx_ends=0;
            for(b=0;b<len+54;b=b+1) begin
                @(negedge rxclk); rx_valid=1; rx_byte=incoming[b];
            end
            @(negedge rxclk); rx_valid=0;
            repeat(12) @(negedge rxclk);
            if(rx_seen!=len || rx_ends!=1) $fatal(1,"RX frame boundary mismatch %0d %0d",rx_seen,rx_ends);
            if({dut.peer_mac,dut.peer_ip,dut.peer_port}!=={host_mac,host_ip,host_port})
                $fatal(1,"CDC peer mailbox mismatch");
        end
    endtask
    task check_fcs;
        begin
            reference_crc=32'hffffffff;
            for(j=8;j<n-4;j=j+1) begin
                reference_crc=reference_crc ^ packet[j];
                for(k=0;k<8;k=k+1)
                    reference_crc=(reference_crc>>1)^((reference_crc&1)?32'hedb88320:32'd0);
            end
            reference_crc=~reference_crc;
            for(j=0;j<4;j=j+1) if(packet[n-4+j]!==((reference_crc>>(8*j))&255))
                $fatal(1,"Ethernet FCS mismatch byte %0d: got %02x expected %02x",j,packet[n-4+j],(reference_crc>>(8*j))&255);
        end
    endtask
    task capture_packet;
        begin
            n=0;
            while(!dut.gmii_txen) @(negedge clk);
            while(dut.gmii_txen) begin packet[n]=dut.gmii_txd; n=n+1; @(negedge clk); end
        end
    endtask
    task send_arp;
        integer b;
        begin
            for(b=0;b<72;b=b+1) incoming[b]=0;
            for(b=0;b<7;b=b+1) incoming[b]=8'h55;
            incoming[7]=8'hd5;
            for(b=0;b<6;b=b+1) begin
                incoming[8+b]=255;
                incoming[14+b]=(host_mac>>(8*(5-b)))&255;
                incoming[30+b]=(host_mac>>(8*(5-b)))&255;
            end
            incoming[20]=8'h08; incoming[21]=8'h06;
            incoming[23]=1; incoming[24]=8'h08; incoming[26]=6; incoming[27]=4;
            incoming[29]=1;
            for(b=0;b<4;b=b+1) begin
                incoming[36+b]=(host_ip>>(8*(3-b)))&255;
                incoming[46+b]=(32'hc0a80302>>(8*(3-b)))&255;
            end
            for(b=0;b<72;b=b+1) begin
                @(negedge rxclk); rx_valid=1; rx_byte=incoming[b];
            end
            @(negedge rxclk); rx_valid=0;
        end
    endtask
    initial begin
        force dut.gmii_rxd_reg=rx_byte;
        force dut.gmii_rxdv_reg=rx_valid;
        force dut.gmii_rxer_reg=1'b0;
        sizes[0]=9; sizes[1]=1033; sizes[2]=1472; sizes[3]=17;
        #40; rst=1;
        for(i=0;i<4;i=i+1) begin
            len=sizes[i];
            host_mac=48'h024680abcdef+i;
            host_ip=32'hc0a80321+i;
            host_port=16'h8040+i;
            send_udp();
            @(negedge clk); while(!ready) @(negedge clk);
            start=1; @(negedge clk); start=0;
            for(j=0;j<len;j=j+1) begin data=(j*37+i*11)&255; valid=1; @(negedge clk); end
            valid=0;
            capture_packet();
            sum=0;
            for(j=22;j<42;j=j+2) sum=sum+{packet[j],packet[j+1]};
            sum=(sum&65535)+(sum>>16); sum=(sum&65535)+(sum>>16);
            if(sum!=65535) $fatal(1,"IPv4 header checksum failed for length %0d",len);
            if({packet[24],packet[25]}!==len+28) $fatal(1,"IPv4 length mismatch");
            for(j=0;j<6;j=j+1) if(packet[8+j]!==((host_mac>>(8*(5-j)))&255))
                $fatal(1,"Destination MAC mismatch");
            for(j=0;j<4;j=j+1) if(packet[38+j]!==((host_ip>>(8*(3-j)))&255))
                $fatal(1,"Destination IP mismatch");
            if({packet[44],packet[45]}!==host_port) $fatal(1,"Destination UDP port mismatch");
            for(j=0;j<len;j=j+1) if(packet[j+50]!==((j*37+i*11)&255))
                $fatal(1,"Ethernet TX payload mismatch %0d",j);
            if(n != 54 + ((len<18)?18:len)) $fatal(1,"Ethernet minimum frame length failed: %0d",n);
            for(j=len;j<18;j=j+1) if(packet[50+j]!==0) $fatal(1,"Nonzero Ethernet padding");
            check_fcs();
        end
        // ARP has no application tx_frame_start: FCS must still reset.
        // Repeat with a different peer to catch stale mailbox/header bytes.
        for(i=0;i<2;i=i+1) begin
            while(!ready) @(negedge clk);
            host_mac=48'h02abcdef0123+i; host_ip=32'hc0a80381+i;
            fork
                send_arp();
                capture_packet();
            join
            if(n!=72 || {packet[20],packet[21]}!==16'h0806 || packet[29]!==2)
                $fatal(1,"ARP format mismatch");
            for(j=0;j<6;j=j+1) begin
                if(packet[8+j]!==((host_mac>>(8*(5-j)))&255)) $fatal(1,"ARP MAC mismatch");
                if(packet[40+j]!==packet[8+j]) $fatal(1,"ARP target MAC mismatch");
            end
            for(j=0;j<4;j=j+1) if(packet[46+j]!==((host_ip>>(8*(3-j)))&255))
                $fatal(1,"ARP target IP mismatch");
            check_fcs();
        end
        if(reset_glitches!=4) $fatal(1,"CRC hazard injection did not cover four UDP frames");
        $display("PASS Ethernet: 4 RX/TX lengths, 2 ARP replies, async peer mailboxes, IPv4 checksum, payload, padding, FCS and CRC decode hazards"); $finish;
    end
    initial begin #200000; $fatal(1,"Ethernet timeout"); end
endmodule
