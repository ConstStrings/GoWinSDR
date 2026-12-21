// Type-II carrier loop, phase units = 2^32 per turn.
// f[n+1] = clamp(f[n] + e[n]*2^KI_SHIFT)
// phase[n+1] = phase[n] + f[n+1] + e[n]*2^KP_SHIFT (mod 2^32).
// Default frequency anti-windup limit: +/- Fs/256, NOT capture range.
module costas_loop_filter_new #(
    parameter integer KP_SHIFT = 13,
    parameter integer KI_SHIFT = 3,
    parameter signed [31:0] MAX_FREQ_WORD = 32'sd16777216
)(
    input wire clk,
    input wire rst_n,
    input wire signed [13:0] error_in,
    input wire error_valid,
    output reg [31:0] phase_out,
    output reg signed [31:0] frequency_out
);
    wire signed [47:0] wide_error = {{34{error_in[13]}},error_in};
    wire signed [47:0] frequency_sum =
        {{16{frequency_out[31]}},frequency_out} + (wide_error <<< KI_SHIFT);
    wire signed [47:0] limit = {{16{MAX_FREQ_WORD[31]}},MAX_FREQ_WORD};
    wire signed [31:0] frequency_next =
        frequency_sum > limit ? MAX_FREQ_WORD :
        frequency_sum < -limit ? -MAX_FREQ_WORD : frequency_sum[31:0];
    wire signed [47:0] phase_step =
        {{16{frequency_next[31]}},frequency_next} + (wide_error <<< KP_SHIFT);
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            phase_out <= 0;
            frequency_out <= 0;
        end else if(error_valid) begin
            frequency_out <= frequency_next;
            phase_out <= phase_out + phase_step[31:0];
        end else begin
            // Physical time continues when an input sample is invalid.
            phase_out <= phase_out + frequency_out;
        end
    end
endmodule
