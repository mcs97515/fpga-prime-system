`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// sprite_ctrl.v
//
// Purpose:
//   Sprite motion controller in clk domain. Outputs sprite CENTER coordinates.
//   Motion updates are applied only on vsync_pulse (tear-free).
//
// Modes (sprite_mode_in):
//   0: default/static centers
//   1: ping-pong bounce at 45 degrees (uses STEP_PIX per update)
//      Sprite stays fully inside a 20px boundary region.
//   2: vertical wrap
//      Sprites 0,2 move down; 1,3 move up by 2px/update
//      Wrap between y=19 and y=459 while preserving overshoot.
//
// Notes:
//   - double_size changes sprite dimensions and therefore the bounce bounds.
//   - MOVE_EVERY_N_VSYNC can slow motion updates by skipping vsync pulses.
//   - hb is a simple heartbeat that toggles at HB_HZ.
//------------------------------------------------------------------------------

module sprite_ctrl #(
    parameter integer CLK_HZ   = 100_000_000,
    parameter integer HB_HZ    = 2,

    parameter integer MOVE_EVERY_N_VSYNC = 1,
    parameter integer STEP_PIX = 2
)(
    // Clock / reset
    input  wire        clk,
    input  wire        resetn,          // active-low reset

    // Control inputs
    input  wire [1:0]  sprite_mode_in,  // motion mode from button controller
    input  wire        double_size,     // 0=normal sprite size, 1=double sprite size
    input  wire        vsync_pulse,      // one-clock pulse at vertical sync

    // Debug outputs
    output reg         hb,              // heartbeat
    output reg  [1:0]  mode_dbg,         // registered copy of sprite_mode_in

    // Sprite center coordinates
    output reg  [10:0] x0, output reg [9:0] y0,
    output reg  [10:0] x1, output reg [9:0] y1,
    output reg  [10:0] x2, output reg [9:0] y2,
    output reg  [10:0] x3, output reg [9:0] y3
);

    //--------------------------------------------------------------------------
    // Default center locations (static positions)
    //--------------------------------------------------------------------------
    wire [10:0] X_DEF = 11'd320;
    localparam [9:0] Y0_DEF_C = 10'd64;
    localparam [9:0] Y1_DEF_C = 10'd181;
    localparam [9:0] Y2_DEF_C = 10'd298;
    localparam [9:0] Y3_DEF_C = 10'd415;

    // Screen dimensions (pixel coordinates)
    localparam [9:0] X_PIX_MAX = 10'd639;
    localparam [9:0] Y_PIX_MAX = 10'd479;

    // 20-pixel boundary from edges
    localparam [9:0] BOUND_MIN   = 10'd19;
    localparam [9:0] BOUND_MAX_Y = 10'd459;
    localparam [9:0] BOUND_MAX_X = 10'd619;

    // Sprite dimensions (normal vs double)
    localparam [9:0] W_NRM = 10'd64;
    localparam [9:0] H_NRM = 10'd16;
    localparam [9:0] W_DBL = 10'd128;
    localparam [9:0] H_DBL = 10'd32;

    //--------------------------------------------------------------------------
    // Size selection (depends on double_size)
    //--------------------------------------------------------------------------
    wire [9:0] spr_w  = double_size ? W_DBL : W_NRM;
    wire [9:0] spr_h  = double_size ? H_DBL : H_NRM;
    wire [9:0] half_w = spr_w >> 1;
    wire [9:0] half_h = spr_h >> 1;

    //--------------------------------------------------------------------------
    // Mode 1 (bounce): center bounds so the entire sprite stays inside the
    // 20px boundary region.
    //--------------------------------------------------------------------------
    wire [10:0] X_MIN_C = half_w + BOUND_MIN;
    wire [10:0] X_MAX_C = BOUND_MAX_X - half_w;
    wire [9:0]  Y_MIN_C = half_h + BOUND_MIN;
    wire [9:0]  Y_MAX_C = BOUND_MAX_Y - half_h;

    //--------------------------------------------------------------------------
    // Mode 2 (wrap): center can reach boundary values directly.
    //--------------------------------------------------------------------------
    wire [9:0] Y_WRAP_MIN  = BOUND_MIN;      // 19
    wire [9:0] Y_WRAP_MAX  = BOUND_MAX_Y;    // 459
    wire [9:0] Y_WRAP_SPAN = (Y_WRAP_MAX - Y_WRAP_MIN + 10'd1); // inclusive span

    // Mode 2 speed: 120 px/sec at 60 fps = 2 px/frame
    localparam integer WRAP_STEP = 2;

    //--------------------------------------------------------------------------
    // Heartbeat divider
    //--------------------------------------------------------------------------
    localparam integer HB_DIV   = (CLK_HZ / (HB_HZ * 2));
    localparam integer HB_CNT_W = (HB_DIV <= 2) ? 2 : $clog2(HB_DIV);
    reg [HB_CNT_W-1:0] hb_cnt;

    //--------------------------------------------------------------------------
    // VSYNC step divider (skip vsyncs if MOVE_EVERY_N_VSYNC > 1)
    //--------------------------------------------------------------------------
    localparam integer VSYNC_CNT_W = (MOVE_EVERY_N_VSYNC <= 1) ? 1 : $clog2(MOVE_EVERY_N_VSYNC);
    reg [VSYNC_CNT_W-1:0] vsync_div_cnt;

    wire do_step = (MOVE_EVERY_N_VSYNC <= 1) ? 1'b1
                                             : (vsync_div_cnt == MOVE_EVERY_N_VSYNC-1);

    //--------------------------------------------------------------------------
    // Mode 1 directions (signed step per update)
    //--------------------------------------------------------------------------
    reg signed [3:0] dx0, dy0;
    reg signed [3:0] dx1, dy1;
    reg signed [3:0] dx2, dy2;
    reg signed [3:0] dx3, dy3;

    //--------------------------------------------------------------------------
    // Next-position math (computed from current regs)
    //--------------------------------------------------------------------------
    wire signed [10:0] x0_next = $signed({1'b0, x0}) + $signed(dx0);
    wire signed [10:0] y0_next = $signed({1'b0, y0}) + $signed(dy0);

    wire signed [10:0] x1_next = $signed({1'b0, x1}) + $signed(dx1);
    wire signed [10:0] y1_next = $signed({1'b0, y1}) + $signed(dy1);

    wire signed [10:0] x2_next = $signed({1'b0, x2}) + $signed(dx2);
    wire signed [10:0] y2_next = $signed({1'b0, y2}) + $signed(dy2);

    wire signed [10:0] x3_next = $signed({1'b0, x3}) + $signed(dx3);
    wire signed [10:0] y3_next = $signed({1'b0, y3}) + $signed(dy3);

    // Mode 2: next Y positions (0,2 go down; 1,3 go up)
    wire signed [10:0] y0_wrap_next = $signed({1'b0, y0}) + WRAP_STEP;
    wire signed [10:0] y2_wrap_next = $signed({1'b0, y2}) + WRAP_STEP;
    wire signed [10:0] y1_wrap_next = $signed({1'b0, y1}) - WRAP_STEP;
    wire signed [10:0] y3_wrap_next = $signed({1'b0, y3}) - WRAP_STEP;

    // Wrapped results (preserve overshoot)
    wire signed [10:0] y0_wrap_down = y0_wrap_next - $signed({1'b0, Y_WRAP_SPAN});
    wire signed [10:0] y2_wrap_down = y2_wrap_next - $signed({1'b0, Y_WRAP_SPAN});
    wire signed [10:0] y1_wrap_up   = y1_wrap_next + $signed({1'b0, Y_WRAP_SPAN});
    wire signed [10:0] y3_wrap_up   = y3_wrap_next + $signed({1'b0, Y_WRAP_SPAN});

    //--------------------------------------------------------------------------
    // Next-state signals (combinational)
    //--------------------------------------------------------------------------
    reg         hb_n;
    reg  [1:0]  mode_dbg_n;

    reg [HB_CNT_W-1:0]   hb_cnt_n;
    reg [VSYNC_CNT_W-1:0]vsync_div_cnt_n;

    reg  [10:0] x0_n, x1_n, x2_n, x3_n;
    reg  [9:0]  y0_n, y1_n, y2_n, y3_n;

    reg signed [3:0] dx0_n, dy0_n;
    reg signed [3:0] dx1_n, dy1_n;
    reg signed [3:0] dx2_n, dy2_n;
    reg signed [3:0] dx3_n, dy3_n;

    //--------------------------------------------------------------------------
    // Combinational control (mode behavior + counters)
    //
    // Default every cycle:
    //   Hold all registers at their current values.
    // Updates happen in three places:
    //   1) mode_dbg follows sprite_mode_in
    //   2) heartbeat runs continuously in clk domain
    //   3) motion/divider updates only when vsync_pulse is asserted
    //--------------------------------------------------------------------------
    always @* begin
        // Hold defaults
        hb_n            = hb;
        mode_dbg_n      = mode_dbg;

        hb_cnt_n        = hb_cnt;
        vsync_div_cnt_n = vsync_div_cnt;

        x0_n = x0; y0_n = y0;
        x1_n = x1; y1_n = y1;
        x2_n = x2; y2_n = y2;
        x3_n = x3; y3_n = y3;

        dx0_n = dx0; dy0_n = dy0;
        dx1_n = dx1; dy1_n = dy1;
        dx2_n = dx2; dy2_n = dy2;
        dx3_n = dx3; dy3_n = dy3;

        //--------------------------------------------------------------------------
        // Debug mode capture
        //--------------------------------------------------------------------------
        mode_dbg_n = sprite_mode_in;

        //--------------------------------------------------------------------------
        // Heartbeat (free-running)
        //--------------------------------------------------------------------------
        if (hb_cnt == HB_DIV-1) begin
            hb_cnt_n = {HB_CNT_W{1'b0}};
            hb_n     = ~hb;
        end else begin
            hb_cnt_n = hb_cnt + 1'b1;
        end

        //--------------------------------------------------------------------------
        // VSYNC-gated motion updates
        //--------------------------------------------------------------------------
        if (vsync_pulse) begin
            // VSYNC divider: only meaningful when MOVE_EVERY_N_VSYNC > 1
            if (MOVE_EVERY_N_VSYNC > 1) begin
                if (do_step) begin
                    vsync_div_cnt_n = {VSYNC_CNT_W{1'b0}};
                end else begin
                    vsync_div_cnt_n = vsync_div_cnt + 1'b1;
                end
            end else begin
                // Divider not used; keep it stable
                vsync_div_cnt_n = vsync_div_cnt;
            end

            //--------------------------------------------------------------------------
            // Mode controller (mode acts like the motion "FSM")
            //--------------------------------------------------------------------------
            case (sprite_mode_in)

                //==============================================================
                // MODE 1: ping-pong bounce (only moves when do_step == 1)
                //==============================================================
                2'b01: begin
                    if (do_step) begin
                        // ---- Sprite 0: X bounce ----
                        if (x0_next <= $signed({1'b0, X_MIN_C})) begin
                            dx0_n =  STEP_PIX;
                            x0_n  =  X_MIN_C;
                        end else if (x0_next >= $signed({1'b0, X_MAX_C})) begin
                            dx0_n = -STEP_PIX;
                            x0_n  =  X_MAX_C;
                        end else begin
                            x0_n  = x0_next[10:0];
                        end

                        // ---- Sprite 0: Y bounce ----
                        if (y0_next <= $signed({1'b0, Y_MIN_C})) begin
                            dy0_n =  STEP_PIX;
                            y0_n  =  Y_MIN_C;
                        end else if (y0_next >= $signed({1'b0, Y_MAX_C})) begin
                            dy0_n = -STEP_PIX;
                            y0_n  =  Y_MAX_C;
                        end else begin
                            y0_n  = y0_next[9:0];
                        end

                        // ---- Sprite 1: X bounce ----
                        if (x1_next <= $signed({1'b0, X_MIN_C})) begin
                            dx1_n =  STEP_PIX;
                            x1_n  =  X_MIN_C;
                        end else if (x1_next >= $signed({1'b0, X_MAX_C})) begin
                            dx1_n = -STEP_PIX;
                            x1_n  =  X_MAX_C;
                        end else begin
                            x1_n  = x1_next[10:0];
                        end

                        // ---- Sprite 1: Y bounce ----
                        if (y1_next <= $signed({1'b0, Y_MIN_C})) begin
                            dy1_n =  STEP_PIX;
                            y1_n  =  Y_MIN_C;
                        end else if (y1_next >= $signed({1'b0, Y_MAX_C})) begin
                            dy1_n = -STEP_PIX;
                            y1_n  =  Y_MAX_C;
                        end else begin
                            y1_n  = y1_next[9:0];
                        end

                        // ---- Sprite 2: X bounce ----
                        if (x2_next <= $signed({1'b0, X_MIN_C})) begin
                            dx2_n =  STEP_PIX;
                            x2_n  =  X_MIN_C;
                        end else if (x2_next >= $signed({1'b0, X_MAX_C})) begin
                            dx2_n = -STEP_PIX;
                            x2_n  =  X_MAX_C;
                        end else begin
                            x2_n  = x2_next[10:0];
                        end

                        // ---- Sprite 2: Y bounce ----
                        if (y2_next <= $signed({1'b0, Y_MIN_C})) begin
                            dy2_n =  STEP_PIX;
                            y2_n  =  Y_MIN_C;
                        end else if (y2_next >= $signed({1'b0, Y_MAX_C})) begin
                            dy2_n = -STEP_PIX;
                            y2_n  =  Y_MAX_C;
                        end else begin
                            y2_n  = y2_next[9:0];
                        end

                        // ---- Sprite 3: X bounce ----
                        if (x3_next <= $signed({1'b0, X_MIN_C})) begin
                            dx3_n =  STEP_PIX;
                            x3_n  =  X_MIN_C;
                        end else if (x3_next >= $signed({1'b0, X_MAX_C})) begin
                            dx3_n = -STEP_PIX;
                            x3_n  =  X_MAX_C;
                        end else begin
                            x3_n  = x3_next[10:0];
                        end

                        // ---- Sprite 3: Y bounce ----
                        if (y3_next <= $signed({1'b0, Y_MIN_C})) begin
                            dy3_n =  STEP_PIX;
                            y3_n  =  Y_MIN_C;
                        end else if (y3_next >= $signed({1'b0, Y_MAX_C})) begin
                            dy3_n = -STEP_PIX;
                            y3_n  =  Y_MAX_C;
                        end else begin
                            y3_n  = y3_next[9:0];
                        end
                    end
                    else begin
                        // No step this vsync: hold all sprite positions and directions
                        x0_n = x0; y0_n = y0;
                        x1_n = x1; y1_n = y1;
                        x2_n = x2; y2_n = y2;
                        x3_n = x3; y3_n = y3;

                        dx0_n = dx0; dy0_n = dy0;
                        dx1_n = dx1; dy1_n = dy1;
                        dx2_n = dx2; dy2_n = dy2;
                        dx3_n = dx3; dy3_n = dy3;
                    end
                end

                //==============================================================
                // MODE 2: vertical wrap (only moves when do_step == 1)
                //==============================================================
                2'b10: begin
                    if (do_step) begin
                        // Sprites 0 and 2: move DOWN, wrap at bottom
                        if (y0_wrap_next > $signed({1'b0, Y_WRAP_MAX}))
                            y0_n = y0_wrap_down[9:0];
                        else
                            y0_n = y0_wrap_next[9:0];

                        if (y2_wrap_next > $signed({1'b0, Y_WRAP_MAX}))
                            y2_n = y2_wrap_down[9:0];
                        else
                            y2_n = y2_wrap_next[9:0];

                        // Sprites 1 and 3: move UP, wrap at top
                        if (y1_wrap_next < $signed({1'b0, Y_WRAP_MIN}))
                            y1_n = y1_wrap_up[9:0];
                        else
                            y1_n = y1_wrap_next[9:0];

                        if (y3_wrap_next < $signed({1'b0, Y_WRAP_MIN}))
                            y3_n = y3_wrap_up[9:0];
                        else
                            y3_n = y3_wrap_next[9:0];
                    end
                    else begin
                        // No step this vsync: hold all positions
                        y0_n = y0;
                        y1_n = y1;
                        y2_n = y2;
                        y3_n = y3;
                    end
                end

                //==============================================================
                // MODE 0 (and any other value): snap to defaults
                //==============================================================
                default: begin
                    x0_n = X_DEF; y0_n = Y0_DEF_C;
                    x1_n = X_DEF; y1_n = Y1_DEF_C;
                    x2_n = X_DEF; y2_n = Y2_DEF_C;
                    x3_n = X_DEF; y3_n = Y3_DEF_C;

                    dx0_n = -STEP_PIX; dy0_n = -STEP_PIX;
                    dx1_n =  STEP_PIX; dy1_n = -STEP_PIX;
                    dx2_n = -STEP_PIX; dy2_n =  STEP_PIX;
                    dx3_n =  STEP_PIX; dy3_n =  STEP_PIX;

                    // Restart divider when returning to default mode
                    vsync_div_cnt_n = {VSYNC_CNT_W{1'b0}};
                end

            endcase
        end
        else begin
            // No vsync this cycle: hold all motion-related registers
            x0_n = x0; y0_n = y0;
            x1_n = x1; y1_n = y1;
            x2_n = x2; y2_n = y2;
            x3_n = x3; y3_n = y3;

            dx0_n = dx0; dy0_n = dy0;
            dx1_n = dx1; dy1_n = dy1;
            dx2_n = dx2; dy2_n = dy2;
            dx3_n = dx3; dy3_n = dy3;

            vsync_div_cnt_n = vsync_div_cnt;
        end
    end

    //--------------------------------------------------------------------------
    // Sequential state (register updates)
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            hb            <= 1'b0;
            mode_dbg      <= 2'd0;

            hb_cnt        <= {HB_CNT_W{1'b0}};
            vsync_div_cnt <= {VSYNC_CNT_W{1'b0}};

            x0 <= X_DEF; y0 <= Y0_DEF_C;
            x1 <= X_DEF; y1 <= Y1_DEF_C;
            x2 <= X_DEF; y2 <= Y2_DEF_C;
            x3 <= X_DEF; y3 <= Y3_DEF_C;

            dx0 <= -STEP_PIX; dy0 <= -STEP_PIX;
            dx1 <=  STEP_PIX; dy1 <= -STEP_PIX;
            dx2 <= -STEP_PIX; dy2 <=  STEP_PIX;
            dx3 <=  STEP_PIX; dy3 <=  STEP_PIX;
        end else begin
            hb            <= hb_n;
            mode_dbg      <= mode_dbg_n;

            hb_cnt        <= hb_cnt_n;
            vsync_div_cnt <= vsync_div_cnt_n;

            x0 <= x0_n; y0 <= y0_n;
            x1 <= x1_n; y1 <= y1_n;
            x2 <= x2_n; y2 <= y2_n;
            x3 <= x3_n; y3 <= y3_n;

            dx0 <= dx0_n; dy0 <= dy0_n;
            dx1 <= dx1_n; dy1 <= dy1_n;
            dx2 <= dx2_n; dy2 <= dy2_n;
            dx3 <= dx3_n; dy3 <= dy3_n;
        end
    end

endmodule