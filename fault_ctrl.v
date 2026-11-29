`timescale 1ns / 1ps

module fault_ctrl #(
    parameter RESOLUTION = 12,
    parameter SOFT_START_DELAY = 16'd50 // Number of clocks between duty increments
)(
    input  wire                    clk,
    input  wire                    rst_n,
    
    // Asynchronous Fault Inputs
    input  wire                    fault_in,
    input  wire                    over_current,
    input  wire                    clear_fault,  // From APB to clear latch
    
    // PWM Inputs from Dead-Time Generator
    input  wire                    pwm_h_in,
    input  wire                    pwm_l_in,
    
    // Configurations
    input  wire [RESOLUTION-1:0]   max_duty_cfg, // Absolute max allowed duty
    
    // Safe Outputs to physical pins
    output wire                    pwm_h_out,
    output wire                    pwm_l_out,
    
    // Status and Control to PI Loop
    output reg                     fault_state_latched,
    output reg  [RESOLUTION-1:0]   soft_start_limit
);

    // 2-Stage Synchronizers for asynchronous fault inputs
    reg [1:0] fault_in_sync;
    reg [1:0] oc_sync;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fault_in_sync <= 2'b00;
            oc_sync       <= 2'b00;
        end else begin
            fault_in_sync <= {fault_in_sync[0], fault_in};
            oc_sync       <= {oc_sync[0], over_current};
        end
    end
    
    // Active fault flag (exactly 2 cycles of latency)
    wire active_fault = fault_in_sync[1] | oc_sync[1];
    
    // Combinational Override: Force outputs to 0 immediately if fault is present
    assign pwm_h_out = (active_fault || fault_state_latched) ? 1'b0 : pwm_h_in;
    assign pwm_l_out = (active_fault || fault_state_latched) ? 1'b0 : pwm_l_in;

    // Soft-Start Counter
    reg [15:0] ss_counter;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fault_state_latched <= 1'b0;
            soft_start_limit    <= {(RESOLUTION){1'b0}};
            ss_counter          <= 16'd0;
        end else begin
            // 1. Fault Latching
            if (active_fault) begin
                fault_state_latched <= 1'b1;
            end else if (clear_fault) begin
                fault_state_latched <= 1'b0;
            end
            
            // 2. Soft-Start Logic
            if (fault_state_latched || active_fault) begin
                // Instantly clamp allowed duty to 0 during a fault
                soft_start_limit <= {(RESOLUTION){1'b0}};
                ss_counter       <= 16'd0;
            end else begin
                // Gradually ramp up the maximum allowed duty cycle
                if (soft_start_limit < max_duty_cfg) begin
                    if (ss_counter >= SOFT_START_DELAY) begin
                        soft_start_limit <= soft_start_limit + 1'b1;
                        ss_counter       <= 16'd0;
                    end else begin
                        ss_counter <= ss_counter + 1'b1;
                    end
                end
            end
        end
    end

endmodule