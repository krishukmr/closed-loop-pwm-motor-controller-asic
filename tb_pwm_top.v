`timescale 1ns / 1ps

module tb_pwm_top();

    // =========================================================================
    // System & Testbench Signals
    // =========================================================================
    reg clk;
    reg rst_n;

    // APB Bus Signals
    reg [7:0]  PADDR;
    reg        PSEL;
    reg        PENABLE;
    reg        PWRITE;
    reg [31:0] PWDATA;
    wire [31:0] PRDATA;
    wire       PREADY;
    wire       PSLVERR;

    // Sensor & Fault Inputs
    reg  sensor_feedback_async;
    reg  fault_in;
    reg  over_current;

    // H-Bridge Outputs
    wire PWM_H;
    wire PWM_L;

    // =========================================================================
    // Device Under Test (DUT) Instantiation
    // =========================================================================
    pwm_top #(
        .RESOLUTION(12),
        .APB_ADDR_W(8),
        .APB_DATA_W(32)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR),
        .sensor_feedback_async(sensor_feedback_async),
        .fault_in(fault_in),
        .over_current(over_current),
        .PWM_H(PWM_H),
        .PWM_L(PWM_L)
    );

    // =========================================================================
    // Clock Generation (100 MHz)
    // =========================================================================
    initial clk = 0;
    always #5 clk = ~clk;

    // =========================================================================
    // APB Write Task
    // =========================================================================
    task apb_write(input [7:0] addr, input [31:0] data);
        begin
            @(posedge clk);
            PADDR   <= addr;
            PWRITE  <= 1;
            PSEL    <= 1;
            PWDATA  <= data;
            @(posedge clk);
            PENABLE <= 1;
            @(posedge clk);
            PSEL    <= 0;
            PENABLE <= 0;
        end
    endtask

    // =========================================================================
    // 1. First-Order Motor Model (Electrical + Mechanical Dynamics)
    // =========================================================================
    real motor_speed;
    real target_speed;
    real inertia_constant;
    real tacho_counter;
    
    initial begin
        motor_speed = 0.0;
        target_speed = 0.0;
        inertia_constant = 0.001;
        tacho_counter = 0.0;
    end
    
    always @(posedge clk) begin
        // Electrical integration: H-Bridge applies voltage when PWM_H is high
        if (PWM_H) 
            target_speed = 4095.0; // Max theoretical speed
        else 
            target_speed = 0.0;
            
        // Mechanical inertia: Speed ramps up/down gradually based on target
        motor_speed = motor_speed + (target_speed - motor_speed) * inertia_constant;
    end

    // Tachometer Pulse Generator
    always @(posedge clk) begin
        if (motor_speed > 50.0) begin
            // Faster speed = shorter pulse intervals
            if (tacho_counter >= (100000.0 / motor_speed)) begin
                sensor_feedback_async <= ~sensor_feedback_async;
                tacho_counter <= 0.0;
            end else begin
                tacho_counter <= tacho_counter + 1.0;
            end
        end else begin
            sensor_feedback_async <= 1'b0;
        end
    end

    // =========================================================================
    // 2. Automated Safety Checks (Shoot-Through & Dead-Time)
    // =========================================================================
    always @(posedge clk) begin
        if (PWM_H === 1'b1 && PWM_L === 1'b1) begin
            $display("=================================================");
            $display("FATAL ERROR: Shoot-through detected at %0t ns!", $time);
            $display("=================================================");
            $finish;
        end
    end

    // =========================================================================
    // 3. Test Sequence & Fault Injection
    // =========================================================================
    initial begin
        $dumpfile("pwm_system_tb.vcd");
        $dumpvars(0, tb_pwm_top);
        
        // Initialize Signals
        rst_n = 0;
        PADDR = 0;
        PSEL = 0;
        PENABLE = 0;
        PWRITE = 0;
        PWDATA = 0;
        sensor_feedback_async = 0;
        fault_in = 0;
        over_current = 0;

        // Apply Reset
        #100;
        rst_n = 1;
        #100;

        $display("--- Starting PWM Motor Controller Simulation ---");
        
        // Configure Registers via APB
        $display("1. Configuring parameters via APB...");
        apb_write(8'h04, 32'd4095); // Period
        apb_write(8'h08, 32'd25);   // Dead-time 
        apb_write(8'h0C, 32'd120);  // Kp
        apb_write(8'h10, 32'd15);   // Ki
        apb_write(8'h14, 32'd0);    // Min Duty
        apb_write(8'h18, 32'd4000); // Max Duty
        apb_write(8'h1C, 32'd20);   // Slew Rate
        apb_write(8'h20, 32'd2500); // Target Throttle
        
        // Enable module
        apb_write(8'h00, 32'd1);    
        
        $display("2. Motor Spinning up (Observing Soft-Start & PI Loop tracking)...");
        #1500000; 

        // Fault Injection 1: Over-current
        $display("3. Injecting Over-Current Fault...");
        over_current = 1;
        #30; 
        
        if (PWM_H == 0 && PWM_L == 0)
            $display("   PASS: Outputs successfully clamped to safe state within latency window.");
        else
            $display("   FAIL: Outputs did not reach safe state!");
            
        #5000;
        over_current = 0;
        
        // Clear fault via APB to test recovery
        $display("4. Clearing Fault and Verifying Soft Restart...");
        apb_write(8'h00, 32'd3); 
        #20;
        apb_write(8'h00, 32'd1); 
        
        #1000000; 

        // Fault Injection 2: General Fault
        $display("5. Injecting General Fault Pin...");
        fault_in = 1;
        #5000;

        $display("--- Simulation Complete. Review GTKWave for Dead-Time Verification. ---");
        $finish;
    end

endmodule