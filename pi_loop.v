`timescale 1ns / 1ps

module pi_loop #(
    parameter RESOLUTION = 12,
    parameter MATH_WIDTH = 24 // Extra bits to prevent overflow during PI calculation
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    period_sync,   // Trigger from PWM core
    
    // Control Inputs
    input  wire [RESOLUTION-1:0]   throttle_cmd,
    input  wire [RESOLUTION-1:0]   feedback_val,
    
    // PI Constants
    input  wire [15:0]             kp,
    input  wire [15:0]             ki,
    
    // Limits
    input  wire [RESOLUTION-1:0]   min_duty,
    input  wire [RESOLUTION-1:0]   soft_start_limit, // Dynamic max clamp from fault_ctrl
    input  wire [RESOLUTION-1:0]   slew_rate_max,    // Max duty change per PWM period
    
    // Output
    output reg  [RESOLUTION-1:0]   duty_out
);

    // FSM States
    localparam S_IDLE    = 2'd0;
    localparam S_COMPUTE = 2'd1;
    localparam S_UPDATE  = 2'd2;
    
    reg [1:0] state;

    // Signed internal registers for math
    reg signed [MATH_WIDTH-1:0] error;
    reg signed [MATH_WIDTH-1:0] p_term;
    reg signed [MATH_WIDTH-1:0] i_term;
    reg signed [MATH_WIDTH-1:0] target_duty;
    
    // Anti-windup limits for the integrator
    localparam signed [MATH_WIDTH-1:0] I_MAX = (1 << (RESOLUTION+8)); 
    localparam signed [MATH_WIDTH-1:0] I_MIN = -(1 << (RESOLUTION+8));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            error       <= 0;
            p_term      <= 0;
            i_term      <= 0;
            target_duty <= 0;
            duty_out    <= {(RESOLUTION){1'b0}};
        end else begin
            case (state)
                S_IDLE: begin
                    // Wait for the start of a new PWM period to ensure glitch-free sync
                    if (period_sync) begin
                        // 1. Calculate Error (Throttle - Feedback)
                        error <= $signed({1'b0, throttle_cmd}) - $signed({1'b0, feedback_val});
                        state <= S_COMPUTE;
                    end
                end
                
                S_COMPUTE: begin
                    // 2. Proportional Term
                    p_term <= error * $signed({1'b0, kp});
                    
                    // 3. Integral Term with Anti-Windup (prevent runaway integration)
                    if ((i_term + (error * $signed({1'b0, ki}))) > I_MAX)
                        i_term <= I_MAX;
                    else if ((i_term + (error * $signed({1'b0, ki}))) < I_MIN)
                        i_term <= I_MIN;
                    else
                        i_term <= i_term + (error * $signed({1'b0, ki}));
                        
                    state <= S_UPDATE;
                end
                
                S_UPDATE: begin
                    // 4. Sum PI terms (scale down by arbitrary shift to normalize)
                    target_duty = (p_term + i_term) >>> 4; 
                    
                    // 5. Duty Slew-Rate Limiter (prevents violent motor spikes)
                    if (target_duty > $signed({1'b0, duty_out} + slew_rate_max))
                        target_duty = $signed({1'b0, duty_out} + slew_rate_max);
                    else if (target_duty < $signed({1'b0, duty_out} - slew_rate_max))
                        target_duty = $signed({1'b0, duty_out} - slew_rate_max);
                        
                    // 6. Minimum and Maximum Duty Clamps (including soft-start)
                    if (target_duty > $signed({1'b0, soft_start_limit}))
                        duty_out <= soft_start_limit;
                    else if (target_duty < $signed({1'b0, min_duty}))
                        duty_out <= min_duty;
                    else
                        duty_out <= target_duty[RESOLUTION-1:0];
                        
                    state <= S_IDLE;
                end
                
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule