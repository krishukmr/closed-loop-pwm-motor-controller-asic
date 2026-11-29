`timescale 1ns / 1ps

module pwm_top #(
    parameter RESOLUTION = 12,
    parameter APB_ADDR_W = 8,
    parameter APB_DATA_W = 32
)(
    // System Clock and Reset
    input  wire                    clk,
    input  wire                    rst_n,

    // APB Slave Interface
    input  wire [APB_ADDR_W-1:0]   PADDR,
    input  wire                    PSEL,
    input  wire                    PENABLE,
    input  wire                    PWRITE,
    input  wire [APB_DATA_W-1:0]   PWDATA,
    output wire [APB_DATA_W-1:0]   PRDATA,
    output wire                    PREADY,
    output wire                    PSLVERR,

    // Sensor & Fault Inputs
    input  wire                    sensor_feedback_async, // From Tachometer/Encoder
    input  wire                    fault_in,              // External general fault
    input  wire                    over_current,          // External over-current comparator

    // Safe PWM Outputs to H-Bridge
    output wire                    PWM_H,
    output wire                    PWM_L
);

    // =========================================================================
    // Internal Wires for Interconnection
    // =========================================================================
    wire                    module_en;
    wire                    clear_fault;
    wire [RESOLUTION-1:0]   period_val;
    wire [7:0]              dead_time_val;
    wire [15:0]             kp;
    wire [15:0]             ki;
    wire [RESOLUTION-1:0]   min_duty;
    wire [RESOLUTION-1:0]   max_duty_cfg;
    wire [RESOLUTION-1:0]   slew_rate_max;
    wire [RESOLUTION-1:0]   throttle_cmd;
    
    wire                    clean_feedback;     // 1-bit debounced sensor pulse
    reg  [RESOLUTION-1:0]   feedback_val;       // 12-bit speed measurement for PI loop
    
    wire                    period_sync;        // Triggers PI update and speed capture
    wire [RESOLUTION-1:0]   duty_cmd;           // Output from PI loop
    wire                    raw_pwm;            // From PWM core
    wire                    pwm_h_dt;           // After dead-time insertion
    wire                    pwm_l_dt;           
    wire [RESOLUTION-1:0]   soft_start_limit;   // Dynamic limit from fault controller
    wire                    fault_state_latched;

    // =========================================================================
    // 1. APB Interface (Configuration)
    // =========================================================================
    apb_interface #(
        .ADDR_WIDTH(APB_ADDR_W),
        .DATA_WIDTH(APB_DATA_W),
        .RESOLUTION(RESOLUTION)
    ) u_apb_interface (
        .PCLK(clk),
        .PRESETn(rst_n),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR),
        
        .module_en(module_en),
        .clear_fault(clear_fault),
        .period_val(period_val),
        .dead_time_val(dead_time_val),
        .kp(kp),
        .ki(ki),
        .min_duty(min_duty),
        .max_duty_cfg(max_duty_cfg),
        .slew_rate_max(slew_rate_max),
        .throttle_cmd(throttle_cmd)
    );

    // =========================================================================
    // 2. Sensor Synchronization and Filtering
    // =========================================================================
    feedback_sync u_feedback_sync (
        .clk(clk),
        .rst_n(rst_n),
        .async_in(sensor_feedback_async),
        .clean_out(clean_feedback)
    );

    // --- Glue Logic: Tachometer Pulse Counter ---
    // Converts the 1-bit encoder pulse into a 12-bit speed value per PWM period
    reg clean_feedback_d;
    reg [RESOLUTION-1:0] pulse_count;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clean_feedback_d <= 1'b0;
            pulse_count      <= {(RESOLUTION){1'b0}};
            feedback_val     <= {(RESOLUTION){1'b0}};
        end else begin
            clean_feedback_d <= clean_feedback;
            
            if (period_sync) begin
                // PWM period rolled over: lock in the speed and reset counter
                feedback_val <= pulse_count;
                pulse_count  <= {(RESOLUTION){1'b0}};
            end else if (clean_feedback & ~clean_feedback_d) begin
                // Rising edge of encoder pulse detected: increment speed counter
                pulse_count <= pulse_count + 1'b1;
            end
        end
    end

    // =========================================================================
    // 3. PI Closed-Loop Controller
    // =========================================================================
    pi_loop #(
        .RESOLUTION(RESOLUTION)
    ) u_pi_loop (
        .clk(clk),
        .rst_n(rst_n),
        .period_sync(period_sync),
        
        .throttle_cmd(throttle_cmd),
        .feedback_val(feedback_val), // From our glue logic counter
        
        .kp(kp),
        .ki(ki),
        
        .min_duty(min_duty),
        .soft_start_limit(soft_start_limit), // Soft-start clamp applied here
        .slew_rate_max(slew_rate_max),
        
        .duty_out(duty_cmd)
    );

    // =========================================================================
    // 4. PWM Core Generator
    // =========================================================================
    pwm_core #(
        .RESOLUTION(RESOLUTION)
    ) u_pwm_core (
        .clk(clk),
        .rst_n(rst_n),
        .en(module_en),
        .period_val(period_val),
        .duty_in(duty_cmd),
        
        .pwm_out(raw_pwm),
        .period_sync(period_sync)
    );

    // =========================================================================
    // 5. Dead-Time Generator
    // =========================================================================
    dead_time_gen u_dead_time_gen (
        .clk(clk),
        .rst_n(rst_n),
        .pwm_in(raw_pwm),
        .dead_time_val(dead_time_val),
        
        .pwm_h(pwm_h_dt),
        .pwm_l(pwm_l_dt)
    );

    // =========================================================================
    // 6. Fault Controller and Safe Output Stage
    // =========================================================================
    fault_ctrl #(
        .RESOLUTION(RESOLUTION)
    ) u_fault_ctrl (
        .clk(clk),
        .rst_n(rst_n),
        
        .fault_in(fault_in),
        .over_current(over_current),
        .clear_fault(clear_fault),
        
        .pwm_h_in(pwm_h_dt),
        .pwm_l_in(pwm_l_dt),
        .max_duty_cfg(max_duty_cfg),
        
        .pwm_h_out(PWM_H), // Physical output to H-bridge
        .pwm_l_out(PWM_L), // Physical output to H-bridge
        
        .fault_state_latched(fault_state_latched),
        .soft_start_limit(soft_start_limit)
    );

endmodule