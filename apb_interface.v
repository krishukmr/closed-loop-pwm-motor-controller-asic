`timescale 1ns / 1ps

module apb_interface #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 32,
    parameter RESOLUTION = 12
)(
    // APB Bus Interface
    input  wire                  PCLK,
    input  wire                  PRESETn,
    input  wire [ADDR_WIDTH-1:0] PADDR,
    input  wire                  PSEL,
    input  wire                  PENABLE,
    input  wire                  PWRITE,
    input  wire [DATA_WIDTH-1:0] PWDATA,
    output reg  [DATA_WIDTH-1:0] PRDATA,
    output wire                  PREADY,
    output wire                  PSLVERR,

    // Hardware Configuration Outputs
    output reg                   module_en,
    output reg                   clear_fault,
    output reg  [RESOLUTION-1:0] period_val,
    output reg  [7:0]            dead_time_val,
    output reg  [15:0]           kp,
    output reg  [15:0]           ki,
    output reg  [RESOLUTION-1:0] min_duty,
    output reg  [RESOLUTION-1:0] max_duty_cfg,
    output reg  [RESOLUTION-1:0] slew_rate_max,
    output reg  [RESOLUTION-1:0] throttle_cmd
);

    // APB Protocol: Ready is always high for zero-wait-state transfers
    assign PREADY  = 1'b1;
    assign PSLVERR = 1'b0; // No slave errors generated in this simple block

    // Register Map Addresses
    localparam ADDR_CTRL       = 8'h00; // Bit 0: Enable, Bit 1: Clear Fault
    localparam ADDR_PERIOD     = 8'h04;
    localparam ADDR_DEADTIME   = 8'h08;
    localparam ADDR_KP         = 8'h0C;
    localparam ADDR_KI         = 8'h10;
    localparam ADDR_MIN_DUTY   = 8'h14;
    localparam ADDR_MAX_DUTY   = 8'h18;
    localparam ADDR_SLEW_RATE  = 8'h1C;
    localparam ADDR_THROTTLE   = 8'h20; // If throttle is driven by software instead of external ADC

    wire apb_write = PSEL & PENABLE & PWRITE;
    wire apb_read  = PSEL & ~PWRITE;

    // APB Write Logic
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            module_en     <= 1'b0;
            clear_fault   <= 1'b0;
            period_val    <= 12'd4095; // Default safe period
            dead_time_val <= 8'd10;    // Default safe dead-time
            kp            <= 16'd0;
            ki            <= 16'd0;
            min_duty      <= 12'd0;
            max_duty_cfg  <= 12'd4000; // Slightly below max
            slew_rate_max <= 12'd10;   // Slow default slew rate
            throttle_cmd  <= 12'd0;
        end else begin
            // Default clear_fault to 0 so it acts as a 1-cycle pulse
            clear_fault <= 1'b0; 

            if (apb_write) begin
                case (PADDR)
                    ADDR_CTRL: begin
                        module_en   <= PWDATA[0];
                        clear_fault <= PWDATA[1]; // Pulses high for 1 cycle
                    end
                    ADDR_PERIOD:    period_val    <= PWDATA[RESOLUTION-1:0];
                    ADDR_DEADTIME:  dead_time_val <= PWDATA[7:0];
                    ADDR_KP:        kp            <= PWDATA[15:0];
                    ADDR_KI:        ki            <= PWDATA[15:0];
                    ADDR_MIN_DUTY:  min_duty      <= PWDATA[RESOLUTION-1:0];
                    ADDR_MAX_DUTY:  max_duty_cfg  <= PWDATA[RESOLUTION-1:0];
                    ADDR_SLEW_RATE: slew_rate_max <= PWDATA[RESOLUTION-1:0];
                    ADDR_THROTTLE:  throttle_cmd  <= PWDATA[RESOLUTION-1:0];
                endcase
            end
        end
    end

    // APB Read Logic (Combinational)
    always @(*) begin
        if (apb_read) begin
            case (PADDR)
                ADDR_CTRL:       PRDATA = {30'd0, 1'b0, module_en};
                ADDR_PERIOD:     PRDATA = { {(DATA_WIDTH-RESOLUTION){1'b0}}, period_val };
                ADDR_DEADTIME:   PRDATA = { {(DATA_WIDTH-8){1'b0}}, dead_time_val };
                ADDR_KP:         PRDATA = { {(DATA_WIDTH-16){1'b0}}, kp };
                ADDR_KI:         PRDATA = { {(DATA_WIDTH-16){1'b0}}, ki };
                ADDR_MIN_DUTY:   PRDATA = { {(DATA_WIDTH-RESOLUTION){1'b0}}, min_duty };
                ADDR_MAX_DUTY:   PRDATA = { {(DATA_WIDTH-RESOLUTION){1'b0}}, max_duty_cfg };
                ADDR_SLEW_RATE:  PRDATA = { {(DATA_WIDTH-RESOLUTION){1'b0}}, slew_rate_max };
                ADDR_THROTTLE:   PRDATA = { {(DATA_WIDTH-RESOLUTION){1'b0}}, throttle_cmd };
                default:         PRDATA = 32'd0;
            endcase
        end else begin
            PRDATA = 32'd0;
        end
    end

endmodule