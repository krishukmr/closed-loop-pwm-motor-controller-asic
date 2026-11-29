`timescale 1ns / 1ps

module pwm_core #(
    parameter RESOLUTION = 12
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    en,
    input  wire [RESOLUTION-1:0]   period_val, // Sets the PWM frequency max count
    input  wire [RESOLUTION-1:0]   duty_in,    // New duty cycle requested by PI loop
    output reg                     pwm_out,
    output reg                     period_sync // Pulses high for 1 clock at rollover
);

    reg [RESOLUTION-1:0] counter;
    reg [RESOLUTION-1:0] active_duty; // The double-buffer register

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter     <= {(RESOLUTION){1'b0}};
            active_duty <= {(RESOLUTION){1'b0}};
            pwm_out     <= 1'b0;
            period_sync <= 1'b0;
        end else if (en) begin
            period_sync <= 1'b0; // Default state
            
            // Check for period rollover
            if (counter >= period_val) begin
                counter     <= {(RESOLUTION){1'b0}};
                active_duty <= duty_in; // Load new duty cycle ONLY at period boundary
                period_sync <= 1'b1;    // Trigger signal for downstream modules
            end else begin
                counter     <= counter + 1'b1;
            end
            
            // Generate the raw PWM signal
            // Safe fallback: if active_duty is 0, pwm_out stays 0
            pwm_out <= (counter < active_duty) ? 1'b1 : 1'b0;
            
        end else begin
            // Disabled state
            counter     <= {(RESOLUTION){1'b0}};
            pwm_out     <= 1'b0;
            period_sync <= 1'b0;
        end
    end

endmodule