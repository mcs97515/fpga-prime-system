`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// button_controller.v
//
// Purpose:
//   Converts 5 raw pushbuttons into clean, debounced "press" events and updates
//   display control state (enable/highlights/double-size) plus sprite motion mode.
//
// Button behavior (active-high after debounce):
//   - BTNC: full reset of display state (black screen + defaults)
//   - BTNU: first press enables display; later presses toggle 1st/3rd highlight
//   - BTND: toggles 2nd/4th highlight
//   - BTNL: toggles double-size characters
//   - BTNR: motion sequence with "default" in-between:
//            default(0) -> pingpong(1) -> default(0) -> wrap(2) -> default(0) ...
//
// Notes:
//   - All outputs are registered in clk domain .
//   - Debouncers provide both stable level and one-cycle rising-edge pulses.
//------------------------------------------------------------------------------

module button_controller (
    // Clock / reset
    input  wire       clk,           // clk_cpu (100 MHz)
    input  wire       resetn,         // active-low reset

    // Raw button inputs (async, active-high)
    input  wire       BTNC,
    input  wire       BTNU,
    input  wire       BTND,
    input  wire       BTNL,
    input  wire       BTNR,

    // Display state outputs
    output reg        display_en,     // 0 = black screen, 1 = normal rendering enabled
    output reg        highlight_13,   // 1 = 1st & 3rd characters highlighted (red)
    output reg        highlight_24,   // 1 = 2nd & 4th characters highlighted (green)
    output reg        double_size,    // 1 = double-size characters enabled
    output reg  [1:0] sprite_mode,    // 0=default/off, 1=bounce, 2=wrap, 3=stop-at-boundary

    // Debug: expose debounced button levels
    output wire [4:0] dbg_btn         // {BTNR, BTNL, BTND, BTNU, BTNC}
);

    //--------------------------------------------------------------------------
    // Internal state
    //
    // next_motion:
    //   Remembers which motion mode to enter the next time we leave default(0).
    //   0 => enter pingpong(1) next
    //   1 => enter wrap(2) next
    //--------------------------------------------------------------------------
    reg next_motion;

    // Next-state signals (combinational)
    reg        display_en_n;
    reg        highlight_13_n;
    reg        highlight_24_n;
    reg        double_size_n;
    reg  [1:0] sprite_mode_n;
    reg        next_motion_n;

    //--------------------------------------------------------------------------
    // Debounce all 5 buttons
    //
    // Outputs:
    //   *_out  : debounced stable level
    //   *_rise : one-clock pulse on rising edge of debounced signal
    //--------------------------------------------------------------------------
    wire c_out, u_out, d_out, l_out, r_out;
    wire c_rise, u_rise, d_rise, l_rise, r_rise;

    debounce dbc (.clk(clk), .resetn(resetn), .btn_in(BTNC), .btn_out(c_out), .btn_rise(c_rise), .btn_fall());
    debounce dbu (.clk(clk), .resetn(resetn), .btn_in(BTNU), .btn_out(u_out), .btn_rise(u_rise), .btn_fall());
    debounce dbd (.clk(clk), .resetn(resetn), .btn_in(BTND), .btn_out(d_out), .btn_rise(d_rise), .btn_fall());
    debounce dbl (.clk(clk), .resetn(resetn), .btn_in(BTNL), .btn_out(l_out), .btn_rise(l_rise), .btn_fall());
    debounce dbr (.clk(clk), .resetn(resetn), .btn_in(BTNR), .btn_out(r_out), .btn_rise(r_rise), .btn_fall());

    // Debug bus shows the debounced *levels* (not the pulses)
    assign dbg_btn = {r_out, l_out, d_out, u_out, c_out};

    //--------------------------------------------------------------------------
    // Combinational next-state logic
    //
    // Default behavior each cycle:
    //   Hold the current registered values.
    // Button pulses then selectively modify those defaults.
    // Priority:
    //   BTNC reset dominates all other button presses in the same cycle.
    //--------------------------------------------------------------------------
    always @* begin
        // Default: hold prior values
        display_en_n   = display_en;
        highlight_13_n = highlight_13;
        highlight_24_n = highlight_24;
        double_size_n  = double_size;
        sprite_mode_n  = sprite_mode;
        next_motion_n  = next_motion;

        //--------------------------
        // BTNC: full reset of state
        //--------------------------
        if (c_rise) begin
            display_en_n   = 1'b0;
            highlight_13_n = 1'b0;
            highlight_24_n = 1'b0;
            double_size_n  = 1'b0;
            sprite_mode_n  = 2'd0;
            next_motion_n  = 1'b0;   // next entry from default goes to pingpong
        end
        else begin
            //--------------------------
            // BTNU: enable then toggle
            //--------------------------
            if (u_rise) begin
                if (!display_en) begin
                    display_en_n = 1'b1;           // first press enables display
                end else begin
                    highlight_13_n = ~highlight_13; // later presses toggle highlight
                end
            end

            //--------------------------
            // BTND: toggle highlight_24
            //--------------------------
            if (d_rise) begin
                highlight_24_n = ~highlight_24;
            end

            //--------------------------
            // BTNL: toggle double-size
            //--------------------------
            if (l_rise) begin
                double_size_n = ~double_size;
            end

            //--------------------------
            // BTNR: motion mode sequencer
            //
            // If currently in motion (nonzero), next press returns to default(0).
            // If currently default(0), next press enters whichever motion is next.
            // next_motion flips only when we ENTER a motion mode.
            //--------------------------
            if (r_rise) begin
                if (sprite_mode != 2'd0) begin
                    sprite_mode_n = 2'd0; // leave motion, return to default
                end else begin
                    if (!next_motion) begin
                        sprite_mode_n = 2'd1; // enter pingpong/bounce
                        next_motion_n = 1'b1; // next time enter wrap
                    end else begin
                        sprite_mode_n = 2'd2; // enter wrap
                        next_motion_n = 1'b0; // next time enter pingpong
                    end
                end
            end
        end
    end

    //--------------------------------------------------------------------------
    // Sequential state registers
    //
    // Registers update on clk. Asynchronous active-low reset initializes all
    // outputs and internal state to known values.
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            display_en   <= 1'b0;
            highlight_13 <= 1'b0;
            highlight_24 <= 1'b0;
            double_size  <= 1'b0;
            sprite_mode  <= 2'd0;
            next_motion  <= 1'b0;   // first BTNR motion entry is pingpong
        end else begin
            display_en   <= display_en_n;
            highlight_13 <= highlight_13_n;
            highlight_24 <= highlight_24_n;
            double_size  <= double_size_n;
            sprite_mode  <= sprite_mode_n;
            next_motion  <= next_motion_n;
        end
    end

endmodule