`timescale 1ns/1ps
module GMII_PLL(input clkin,mdclk,output clkout0,clkout1);
assign clkout0=clkin;assign clkout1=clkin;
endmodule
module tb_rgmii_pins;
reg clk=0,rst=0,start=0,valid=0;
reg [7:0] data=0;
always #4 clk=~clk;
wire ready,txclk,txen;
wire [3:0] txd;
GSR GSR(.GSRI(rst));
eth_transceiver dut(.sys_clk(clk),.rst_n(rst),.RGMII_RXCLK(clk),.RGMII_RXD(4'd0),.RGMII_RXDV(1'b0),
 .RGMII_GTXCLK(txclk),.RGMII_TXD(txd),.RGMII_TXEN(txen),
 .tx_data(data),.tx_data_valid(valid),.tx_frame_start(start),.tx_ready(ready));
reg [3:0] lo;
reg lo_valid;
reg [7:0] packet[0:2047];
integer n=0,frames=0,k,j,i,len;
reg [31:0] crc;
always @(posedge txclk) begin #2;lo=txd;lo_valid=txen;end
always @(negedge txclk) begin
 #2;
 if (rst) begin
  if (txen!==lo_valid) $fatal(1,"TX_CTL splits byte at physical DDR output");
  if (txen) begin packet[n]={txd,lo};n=n+1;end
  else if(n>0) begin
   if(n<72 || packet[7]!==8'hd5) $fatal(1,"RGMII preamble/length mismatch n=%0d SFD=%02x",n,packet[7]);
   crc=32'hffffffff;
   for(j=8;j<n-4;j=j+1) begin
    crc=crc^packet[j];
    for(k=0;k<8;k=k+1) crc=(crc>>1)^((crc&1)?32'hedb88320:0);
   end
   crc=~crc;
   for(j=0;j<4;j=j+1) if(packet[n-4+j]!==((crc>>(8*j))&255))
    $fatal(1,"RGMII FCS mismatch frame=%0d n=%0d byte=%0d actual=%02x expected=%02x",frames,n,j,packet[n-4+j],(crc>>(8*j))&255);
   $display("PASS RGMII pins frame=%0d n=%0d FCS=%08x",frames,n,crc);
   frames=frames+1;n=0;
  end
 end
end
initial begin
 #40;rst=1;
 repeat(10) @(negedge clk);
 for(i=0;i<4;i=i+1) begin
  case(i) 0:len=9;1:len=17;2:len=1033;3:len=1472;endcase
  while(!ready) @(negedge clk);
  start=1;@(negedge clk);start=0;
  for(k=0;k<len;k=k+1) begin data=(k*37+i*11)&255;valid=1;@(negedge clk);end
  valid=0;
  wait(frames==i+1);
  repeat(20) @(negedge clk);
 end
 $display("PASS all physical RGMII frames using vendor primitives");$finish;
end
initial begin #200000;$fatal(1,"Timeout");end
endmodule
