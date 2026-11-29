`timescale 1ns / 1ps

module feedback_sync #(
    parameter DEBOUNCE_CYCLES = 16 // Number of clock cycles the signal must be stable to register
)(
    input  wire clk,
    input  wire rst_n,
    input  wire async_in,  // Raw asynchronous input from tachometer/encoder
    output reg  clean_out  // Synchronized and debounced output
);

    // 2-stage synchronizer for Clock Domain Crossing (CDC)
    reg sync_ff1;
    reg sync_ff2;
    
    // Calculate required width for the counter automatically based on parameter
    localparam COUNTER_WIDTH = $clog2(DEBOUNCE_CYCLES + 1);
    reg [COUNTER_WIDTH-1:0] debounce_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_ff1     <= 1'b0;
            sync_ff2     <= 1'b0;
            debounce_cnt <= {(COUNTER_WIDTH){1'b0}};
            clean_out    <= 1'b0;
        end else begin
            // CDC Mitigation: Shift incoming asynchronous signal through two flip-flops
            sync_ff1 <= async_in;
            sync_ff2 <= sync_ff1;

            // Debounce filtering
            if (sync_ff2 != clean_out) begin
                // The incoming signal differs from our stable output; start counting
                if (debounce_cnt < DEBOUNCE_CYCLES) begin
                    debounce_cnt <= debounce_cnt + 1'b1;
                end else begin
                    // Signal has been stable for the required duration, register the new state
                    clean_out    <= sync_ff2;
                    debounce_cnt <= {(COUNTER_WIDTH){1'b0}};
                end
            end else begin
                // Signal matches stable state; reset the counter (filters out bounces/glitches)
                debounce_cnt <= {(COUNTER_WIDTH){1'b0}};
            end
        end
    end

endmodule