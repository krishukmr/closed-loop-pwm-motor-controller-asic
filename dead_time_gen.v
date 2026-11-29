`timescale 1ns / 1ps

module dead_time_gen #(
    parameter DT_WIDTH = 8 // 8-bit counter allows up to 255 clock cycles of dead-time
)(
    input  wire                clk,
    input  wire                rst_n,
    input  wire                pwm_in,
    input  wire [DT_WIDTH-1:0] dead_time_val,
    output reg                 pwm_h,
    output reg                 pwm_l
);

    reg pwm_in_d; // Delay register for edge detection
    reg [DT_WIDTH-1:0] dt_counter;
    
    // Combinational edge detection
    wire pos_edge = pwm_in & ~pwm_in_d;
    wire neg_edge = ~pwm_in & pwm_in_d;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pwm_in_d   <= 1'b0;
            dt_counter <= {(DT_WIDTH){1'b0}};
            pwm_h      <= 1'b0;
            pwm_l      <= 1'b0;
        end else begin
            pwm_in_d <= pwm_in;

            if (pos_edge || neg_edge) begin
                // On any state change, instantly kill both outputs to prevent shoot-through
                pwm_h      <= 1'b0;
                pwm_l      <= 1'b0;
                dt_counter <= dead_time_val; // Load the dead-time delay
            end else if (dt_counter > 0) begin
                // Hold both outputs low while dead-time counter ticks down
                pwm_h      <= 1'b0;
                pwm_l      <= 1'b0;
                dt_counter <= dt_counter - 1'b1;
            end else begin
                // Dead-time has elapsed; safe to assert the requested state
                pwm_h      <= pwm_in;
                pwm_l      <= ~pwm_in;
            end
        end
    end

endmodule