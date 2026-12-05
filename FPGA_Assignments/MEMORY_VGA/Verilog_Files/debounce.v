`timescale 1ns / 1ps

// Generic button debouncer
// 2-FF synchronizer + 20-bit counter (~10ms at 100MHz) + rising/falling edge detect
module debounce #(
    parameter COUNTER_MAX = 20'd1_000_000  // 10ms at 100MHz
)(
    input  wire clk,
    input  wire resetn,
    input  wire btn_in,        // raw async button input
    output reg  btn_out,       // debounced level
    output wire btn_rise,      // single-cycle rising edge pulse
    output wire btn_fall       // single-cycle falling edge pulse
);

    // --------------------------------------------------------
    // 2-FF synchronizer (metastability)
    // --------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg sync1, sync2;
    always @(posedge clk) begin
        sync1 <= btn_in;
        sync2 <= sync1;
    end

    // --------------------------------------------------------
    // Counter-based debounce
    // --------------------------------------------------------
    reg [19:0] count;
    reg        stable;          // what we believe the stable state is

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            count   <= 0;
            stable  <= 0;
            btn_out <= 0;
        end else begin
            if (sync2 == stable) begin
                // input matches stable value - reset counter
                count <= 0;
            end else begin
                // input differs - count up
                count <= count + 1;
                if (count == COUNTER_MAX - 1) begin
                    // held long enough - accept new state
                    stable  <= sync2;
                    btn_out <= sync2;
                    count   <= 0;
                end
            end
        end
    end

    // --------------------------------------------------------
    // Edge detect (on debounced output)
    // --------------------------------------------------------
    reg btn_prev;
    always @(posedge clk or negedge resetn) begin
        if (!resetn) btn_prev <= 0;
        else         btn_prev <= btn_out;
    end

    assign btn_rise = ( btn_out & ~btn_prev);
    assign btn_fall = (~btn_out &  btn_prev);

endmodule