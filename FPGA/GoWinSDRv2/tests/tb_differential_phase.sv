`timescale 1ns/1ps
// Exact symbol-phase decisions, independent of timing recovery and framing.
module tb_differential_phase;
    reg clk=0,rst=0,valid=0;
    reg signed [11:0] i=0,q=0;
    always #5 clk=~clk;
    rf_dqpsk_decoder dut(.bb_symbol_clk(clk),.rst_n(rst),.symbol_sync(1'b0),
        .symbol_valid(valid),.qpsk_i_in(i),.qpsk_q_in(q));
    integer phase,amp,delta,cases=0;
    real angle;
    reg [1:0] expected;
    task symbol(input real degrees,input integer amplitude,input integer check);
        begin
            angle=degrees*3.141592653589793/180;
            @(negedge clk);i=$rtoi(amplitude*$cos(angle));q=$rtoi(amplitude*$sin(angle));valid=1;
            // Observe the decision before the previous-sample registers update.
            #1;if(check && dut.decoded_dibit!==expected)
                $fatal(1,"phase decision phase=%0d delta=%0d amplitude=%0d",phase,delta,amp);
            @(posedge clk);@(negedge clk);valid=0;
        end
    endtask
    initial begin
        #20;rst=1;
        for(amp=64;amp<=1984;amp=amp+640)
            for(phase=0;phase<360;phase=phase+5)
                for(delta=0;delta<360;delta=delta+90) begin
                    case(delta) 0:expected=0;90:expected=1;180:expected=3;270:expected=2;endcase
                    symbol(phase,amp,0);symbol(phase+delta,amp,1);cases=cases+1;
                end
        $display("PASS differential phase: %0d rotations/amplitudes/dibits",cases);$finish;
    end
endmodule
