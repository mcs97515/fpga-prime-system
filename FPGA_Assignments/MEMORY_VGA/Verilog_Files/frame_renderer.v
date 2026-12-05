`timescale 1ns / 1ps

// frame_renderer.v
//
// Renders a full 640x480 frame into the DDR back buffer (64-bit words).
//
// What gets drawn:
//   - 4 sprite "rows" (each sprite is 8 hex digits wide)
//   - Each sprite digit is fetched from a character ROM (8x16 glyph)
//   - Sprites are drawn into the framebuffer as 4-bit palette nibbles (16 pixels/word)
//
// Modes:
//   Normal mode:
//     - 8x16 glyphs
//     - 2 glyphs per 64-bit word (16 pixels total)
//     - sprite width = 64 px (4 words)  => 8 digits across
//   Double mode:
//     - 16x32 glyphs (stretched 2x in both directions)
//     - 1 glyph per 64-bit word
//     - sprite width = 128 px (8 words) => 8 digits across
//
// Notes:
//   - sprite*_x/y inputs are centers in pixels
//   - Sprite positions and mode inputs are latched at frame start so the whole frame is consistent
//   - Motion is handled elsewhere; this module only consumes positions and draws pixels

module frame_renderer (
    input  wire        clk_cpu,
    input  wire        resetn,

    // Values to display (8 hex digits each, sprite0..sprite3)
    input  wire [31:0] value0,
    input  wire [31:0] value1,
    input  wire [31:0] value2,
    input  wire [31:0] value3,
    input  wire        values_ready,

    // Character ROM interface (8x16 glyph rows)
    output reg  [3:0]  char_index,   // which hex character (0..F)
    output reg  [3:0]  char_row,     // which glyph row (0..15)
    input  wire [7:0]  pixel_row,    // glyph row bits (bit7 is leftmost pixel)

    // DDR write port (handshaked by ddr2_fb_ctrl)
    output reg  [26:0] wr_addr,
    output reg  [63:0] wr_data,
    output reg         wr_req,
    input  wire        wr_ack,

    // Frame swap handshake (renderer -> memory controller -> renderer)
    output reg         frame_done_req,
    input  wire        frame_done_ack,
    input  wire [26:0] back_buf_base,

    // One-shot when DDR becomes ready (kicks off first frame)
    input  wire        ready_toggle,

    // Display controls
    input  wire        display_en,
    input  wire        highlight_13,
    input  wire        highlight_24,
    input  wire        double_size,
    input  wire [1:0]  sprite_mode,

    // Sprite centers in pixels (x is 0..639, y is 0..479 nominally)
    input  wire [9:0]  sprite0_x, input  wire [9:0] sprite0_y,
    input  wire [9:0]  sprite1_x, input  wire [9:0] sprite1_y,
    input  wire [9:0]  sprite2_x, input  wire [9:0] sprite2_y,
    input  wire [9:0]  sprite3_x, input  wire [9:0] sprite3_y,

    // Status/debug
    output reg         rendering,
    output wire        debug_fda_pending,
    output wire        debug_fda_sync2
);

    // ─────────────────────────────────────────────────────────────
    // Geometry constants
    // ─────────────────────────────────────────────────────────────
    localparam TOTAL_WORDS  = 19200;      // 640*480 pixels / 16 pixels per word
    localparam ADDR_STEP    = 27'd8;      // 64-bit word addressing step

    // Normal mode (8x16 glyphs)
    localparam NRM_HEIGHT   = 10'd16;

    // Double mode (16x32 glyphs)
    localparam DBL_HEIGHT   = 10'd32;

    // Vertical wrap seam constants (must match sprite_ctrl wrap region)
    // sprite_ctrl wraps CENTER in [19..459] with span 441
    localparam [9:0] Y_WRAP_MIN  = 10'd19;
    localparam [9:0] Y_WRAP_MAX  = 10'd459;
    localparam [9:0] Y_WRAP_SPAN = (Y_WRAP_MAX - Y_WRAP_MIN + 10'd1); // 441

    // Optional constant display shift (kept as-is; saturates at 0)
    localparam [9:0] X_SHIFT_PIX = 10'd0;

    // ─────────────────────────────────────────────────────────────
    // CDC: ready_toggle (ui_clk -> clk_cpu)
    // ─────────────────────────────────────────────────────────────
    (* ASYNC_REG = "TRUE" *) reg rp_sync1, rp_sync2;
    reg rp_prev;

    always @(posedge clk_cpu or negedge resetn) begin
        // Top-level CDC synchronizer for the "DDR ready went high" event
        if (!resetn) begin
            rp_sync1 <= 1'b0;
            rp_sync2 <= 1'b0;
            rp_prev  <= 1'b0;
        end else begin
            rp_sync1 <= ready_toggle;
            rp_sync2 <= rp_sync1;
            rp_prev  <= rp_sync2;
        end
    end

    wire rp_pulse = rp_sync2 ^ rp_prev;

    // ─────────────────────────────────────────────────────────────
    // CDC: frame_done_ack (ui_clk -> clk_cpu)
    // ─────────────────────────────────────────────────────────────
    (* ASYNC_REG = "TRUE" *) reg fda_sync1, fda_sync2;
    reg fda_prev;

    always @(posedge clk_cpu or negedge resetn) begin
        // CDC synchronizer for the swap ack toggle from the memory controller
        if (!resetn) begin
            fda_sync1 <= 1'b0;
            fda_sync2 <= 1'b0;
            fda_prev  <= 1'b0;
        end else begin
            fda_sync1 <= frame_done_ack;
            fda_sync2 <= fda_sync1;
            fda_prev  <= fda_sync2;
        end
    end

    wire fda_pulse = fda_sync2 ^ fda_prev;

    // fda_pending is a one-shot "start a new frame" latch.
    // It arms on either the first-ready pulse or a swap-ack pulse, then waits
    // for values_ready so we never start rendering a frame without valid data.
    reg fda_pending;

    always @(posedge clk_cpu or negedge resetn) begin
        // Small one-bit state holder for "frame start requested"
        if (!resetn) begin
            fda_pending <= 1'b0;
        end else if (rp_pulse || fda_pulse) begin
            fda_pending <= 1'b1;
        end else if (fda_pending && values_ready) begin
            fda_pending <= 1'b0;
        end else begin
            fda_pending <= fda_pending;
        end
    end

    assign debug_fda_pending = fda_pending;
    assign debug_fda_sync2   = fda_sync2;

    // ─────────────────────────────────────────────────────────────
    // CDC: back_buf_base (ui_clk -> clk_cpu)
    // ─────────────────────────────────────────────────────────────
    (* ASYNC_REG = "TRUE" *) reg [26:0] bbb_sync1, bbb_sync2;

    always @(posedge clk_cpu or negedge resetn) begin
        // CDC synchronizer for the back-buffer base address
        if (!resetn) begin
            bbb_sync1 <= 27'd153600;
            bbb_sync2 <= 27'd153600;
        end else begin
            bbb_sync1 <= back_buf_base;
            bbb_sync2 <= bbb_sync1;
        end
    end

    wire [26:0] back_base = bbb_sync2;

    // ─────────────────────────────────────────────────────────────
    // CDC: wr_ack edge detect (ui_clk -> clk_cpu already a toggle)
    // ─────────────────────────────────────────────────────────────
    reg wr_ack_prev;

    always @(posedge clk_cpu or negedge resetn) begin
        // Detect toggle from ddr2_fb_ctrl acknowledging a write request
        if (!resetn) begin
            wr_ack_prev <= 1'b0;
        end else begin
            wr_ack_prev <= wr_ack;
        end
    end

    wire wr_ack_pulse = wr_ack ^ wr_ack_prev;

    // ─────────────────────────────────────────────────────────────
    // Scan position / address counters
    // ─────────────────────────────────────────────────────────────
    reg [14:0] word_cnt;       // 0..19199
    reg [5:0]  word_col;       // 0..39 (each word is 16 pixels -> 640/16=40)
    reg [9:0]  pixel_y;        // 0..479
    reg [26:0] wr_addr_cnt;    // current output word address within selected back buffer

    // ─────────────────────────────────────────────────────────────
    // Latched sprite/mode inputs (held for entire frame)
    // ─────────────────────────────────────────────────────────────
    reg [9:0] sprite0_x_f, sprite0_y_f;
    reg [9:0] sprite1_x_f, sprite1_y_f;
    reg [9:0] sprite2_x_f, sprite2_y_f;
    reg [9:0] sprite3_x_f, sprite3_y_f;

    reg       double_size_f;
    reg [1:0] sprite_mode_f;

    // ─────────────────────────────────────────────────────────────
    // Sprite hit testing (combinational, derived from the scan position)
    // ─────────────────────────────────────────────────────────────
    wire [9:0] spr_h = double_size_f ? DBL_HEIGHT : NRM_HEIGHT;

    // Signed versions for clean signed compares/subtracts
    wire signed [11:0] py_s        = $signed({2'b00, pixel_y});
    wire signed [11:0] spr_h_s     = $signed({2'b00, spr_h});
    wire signed [11:0] wrap_span_s = $signed({2'b00, Y_WRAP_SPAN});

    // Only draw sprites inside the playfield rows [19..459]
    wire in_playfield = (pixel_y >= Y_WRAP_MIN) && (pixel_y <= Y_WRAP_MAX);

    // Wrap copies ONLY allowed in wrap mode
    wire wrap_en = (sprite_mode_f == 2'b10);

    // Sprite width in words
    wire [5:0] spr_w_words = double_size_f ? 6'd8 : 6'd4;

    // Sprite width in pixels depends on mode
    wire [9:0] spr_w_pix  = double_size_f ? 10'd128 : 10'd64;
    wire [9:0] spr_half_w = spr_w_pix >> 1;

    // Convert center x -> left edge x (saturating at 0)
    wire [9:0] x0_left_pix = (sprite0_x_f > spr_half_w) ? (sprite0_x_f - spr_half_w) : 10'd0;
    wire [9:0] x1_left_pix = (sprite1_x_f > spr_half_w) ? (sprite1_x_f - spr_half_w) : 10'd0;
    wire [9:0] x2_left_pix = (sprite2_x_f > spr_half_w) ? (sprite2_x_f - spr_half_w) : 10'd0;
    wire [9:0] x3_left_pix = (sprite3_x_f > spr_half_w) ? (sprite3_x_f - spr_half_w) : 10'd0;

    // Apply global left shift (signed subtract so it can truly reach the edge)
    wire signed [10:0] x0_shifted_s = $signed({1'b0, x0_left_pix}) - $signed({1'b0, X_SHIFT_PIX});
    wire signed [10:0] x1_shifted_s = $signed({1'b0, x1_left_pix}) - $signed({1'b0, X_SHIFT_PIX});
    wire signed [10:0] x2_shifted_s = $signed({1'b0, x2_left_pix}) - $signed({1'b0, X_SHIFT_PIX});
    wire signed [10:0] x3_shifted_s = $signed({1'b0, x3_left_pix}) - $signed({1'b0, X_SHIFT_PIX});

    // Clamp only when converting to pixel-domain bounds
    wire [9:0] x0_shifted = (x0_shifted_s < 0) ? 10'd0 : x0_shifted_s[9:0];
    wire [9:0] x1_shifted = (x1_shifted_s < 0) ? 10'd0 : x1_shifted_s[9:0];
    wire [9:0] x2_shifted = (x2_shifted_s < 0) ? 10'd0 : x2_shifted_s[9:0];
    wire [9:0] x3_shifted = (x3_shifted_s < 0) ? 10'd0 : x3_shifted_s[9:0];

    // Pixel-domain sprite bounds (left/right edges)
    wire [9:0] x0_left  = x0_shifted;
    wire [9:0] x1_left  = x1_shifted;
    wire [9:0] x2_left  = x2_shifted;
    wire [9:0] x3_left  = x3_shifted;

    wire [9:0] x0_right = x0_left + spr_w_pix - 10'd1;
    wire [9:0] x1_right = x1_left + spr_w_pix - 10'd1;
    wire [9:0] x2_right = x2_left + spr_w_pix - 10'd1;
    wire [9:0] x3_right = x3_left + spr_w_pix - 10'd1;

    // Current output word covers pixels [word_x0 .. word_x1]
    wire [9:0] word_x0 = {word_col, 4'b0000};   // word_col * 16
    wire [9:0] word_x1 = word_x0 + 10'd15;

    // Per-sprite X hit: does this 16-pixel word overlap the sprite pixel range?
    wire in_spr0_x = (word_x1 >= x0_left) && (word_x0 <= x0_right);
    wire in_spr1_x = (word_x1 >= x1_left) && (word_x0 <= x1_right);
    wire in_spr2_x = (word_x1 >= x2_left) && (word_x0 <= x2_right);
    wire in_spr3_x = (word_x1 >= x3_left) && (word_x0 <= x3_right);

    // Center-based Y -> signed top edge with wrap-split support
    wire [9:0] spr_h_pix  = double_size_f ? 10'd32 : 10'd16;
    wire [9:0] spr_half_h = spr_h_pix >> 1;

    // Signed top edges (can be < 0 when partially above the screen)
    wire signed [11:0] y0_top_s = $signed({2'b00, sprite0_y_f}) - $signed({2'b00, spr_half_h});
    wire signed [11:0] y1_top_s = $signed({2'b00, sprite1_y_f}) - $signed({2'b00, spr_half_h});
    wire signed [11:0] y2_top_s = $signed({2'b00, sprite2_y_f}) - $signed({2'b00, spr_half_h});
    wire signed [11:0] y3_top_s = $signed({2'b00, sprite3_y_f}) - $signed({2'b00, spr_half_h});

    // Only enable wrap copies when close enough to overlap the seam
    wire near_top0 = (sprite0_y_f <= (Y_WRAP_MIN + spr_half_h));
    wire near_bot0 = (sprite0_y_f >= (Y_WRAP_MAX - spr_half_h));

    wire near_top1 = (sprite1_y_f <= (Y_WRAP_MIN + spr_half_h));
    wire near_bot1 = (sprite1_y_f >= (Y_WRAP_MAX - spr_half_h));

    wire near_top2 = (sprite2_y_f <= (Y_WRAP_MIN + spr_half_h));
    wire near_bot2 = (sprite2_y_f >= (Y_WRAP_MAX - spr_half_h));

    wire near_top3 = (sprite3_y_f <= (Y_WRAP_MIN + spr_half_h));
    wire near_bot3 = (sprite3_y_f >= (Y_WRAP_MAX - spr_half_h));

    // Wrapped copies (shift top by ±wrap span)
    wire signed [11:0] y0_top_up_s   = y0_top_s - wrap_span_s;
    wire signed [11:0] y0_top_down_s = y0_top_s + wrap_span_s;

    wire signed [11:0] y1_top_up_s   = y1_top_s - wrap_span_s;
    wire signed [11:0] y1_top_down_s = y1_top_s + wrap_span_s;

    wire signed [11:0] y2_top_up_s   = y2_top_s - wrap_span_s;
    wire signed [11:0] y2_top_down_s = y2_top_s + wrap_span_s;

    wire signed [11:0] y3_top_up_s   = y3_top_s - wrap_span_s;
    wire signed [11:0] y3_top_down_s = y3_top_s + wrap_span_s;

    // Per-sprite Y-hit for primary + wrap copies
    wire in_spr0_y0 = in_playfield && (py_s >= y0_top_s) && (py_s < (y0_top_s + spr_h_s));
    wire in_spr0_yu = in_playfield && wrap_en && near_bot0 && (py_s >= y0_top_up_s)   && (py_s < (y0_top_up_s   + spr_h_s));
    wire in_spr0_yd = in_playfield && wrap_en && near_top0 && (py_s >= y0_top_down_s) && (py_s < (y0_top_down_s + spr_h_s));

    wire in_spr1_y0 = in_playfield && (py_s >= y1_top_s) && (py_s < (y1_top_s + spr_h_s));
    wire in_spr1_yu = in_playfield && wrap_en && near_bot1 && (py_s >= y1_top_up_s)   && (py_s < (y1_top_up_s   + spr_h_s));
    wire in_spr1_yd = in_playfield && wrap_en && near_top1 && (py_s >= y1_top_down_s) && (py_s < (y1_top_down_s + spr_h_s));

    wire in_spr2_y0 = in_playfield && (py_s >= y2_top_s) && (py_s < (y2_top_s + spr_h_s));
    wire in_spr2_yu = in_playfield && wrap_en && near_bot2 && (py_s >= y2_top_up_s)   && (py_s < (y2_top_up_s   + spr_h_s));
    wire in_spr2_yd = in_playfield && wrap_en && near_top2 && (py_s >= y2_top_down_s) && (py_s < (y2_top_down_s + spr_h_s));

    wire in_spr3_y0 = in_playfield && (py_s >= y3_top_s) && (py_s < (y3_top_s + spr_h_s));
    wire in_spr3_yu = in_playfield && wrap_en && near_bot3 && (py_s >= y3_top_up_s)   && (py_s < (y3_top_up_s   + spr_h_s));
    wire in_spr3_yd = in_playfield && wrap_en && near_top3 && (py_s >= y3_top_down_s) && (py_s < (y3_top_down_s + spr_h_s));

    // Select which top edge applies for THIS scanline (primary or wrapped copy)
    wire signed [11:0] y0_sel_top_s = in_spr0_y0 ? y0_top_s : (in_spr0_yu ? y0_top_up_s : y0_top_down_s);
    wire signed [11:0] y1_sel_top_s = in_spr1_y0 ? y1_top_s : (in_spr1_yu ? y1_top_up_s : y1_top_down_s);
    wire signed [11:0] y2_sel_top_s = in_spr2_y0 ? y2_top_s : (in_spr2_yu ? y2_top_up_s : y2_top_down_s);
    wire signed [11:0] y3_sel_top_s = in_spr3_y0 ? y3_top_s : (in_spr3_yu ? y3_top_up_s : y3_top_down_s);

    // Full sprite hit now includes wrap copies
    wire in_spr0 = in_spr0_x && (in_spr0_y0 || in_spr0_yu || in_spr0_yd);
    wire in_spr1 = in_spr1_x && (in_spr1_y0 || in_spr1_yu || in_spr1_yd);
    wire in_spr2 = in_spr2_x && (in_spr2_y0 || in_spr2_yu || in_spr2_yd);
    wire in_spr3 = in_spr3_x && (in_spr3_y0 || in_spr3_yu || in_spr3_yd);

    wire in_any_spr = in_spr0 | in_spr1 | in_spr2 | in_spr3;

    // ─────────────────────────────────────────────────────────────
    // Per-sprite derived geometry for this scan word
    // ─────────────────────────────────────────────────────────────
    wire signed [11:0] spr0_top_s = y0_sel_top_s;
    wire signed [11:0] spr1_top_s = y1_sel_top_s;
    wire signed [11:0] spr2_top_s = y2_sel_top_s;
    wire signed [11:0] spr3_top_s = y3_sel_top_s;

    wire [9:0] spr0_left_pix = x0_left;
    wire [9:0] spr1_left_pix = x1_left;
    wire [9:0] spr2_left_pix = x2_left;
    wire [9:0] spr3_left_pix = x3_left;

    // Word start offset relative to each sprite's left edge
    wire signed [10:0] spr0_word_pix0_s = $signed({1'b0, word_x0}) - $signed({1'b0, spr0_left_pix});
    wire signed [10:0] spr1_word_pix0_s = $signed({1'b0, word_x0}) - $signed({1'b0, spr1_left_pix});
    wire signed [10:0] spr2_word_pix0_s = $signed({1'b0, word_x0}) - $signed({1'b0, spr2_left_pix});
    wire signed [10:0] spr3_word_pix0_s = $signed({1'b0, word_x0}) - $signed({1'b0, spr3_left_pix});

    // Clip counts: how many pixels of this 16px word are outside the sprite bounds
    wire [9:0] spr0_clip_l_raw = (word_x0 < spr0_left_pix) ? (spr0_left_pix - word_x0) : 10'd0;
    wire [9:0] spr1_clip_l_raw = (word_x0 < spr1_left_pix) ? (spr1_left_pix - word_x0) : 10'd0;
    wire [9:0] spr2_clip_l_raw = (word_x0 < spr2_left_pix) ? (spr2_left_pix - word_x0) : 10'd0;
    wire [9:0] spr3_clip_l_raw = (word_x0 < spr3_left_pix) ? (spr3_left_pix - word_x0) : 10'd0;

    wire [9:0] spr0_clip_r_raw = (word_x1 > x0_right) ? (word_x1 - x0_right) : 10'd0;
    wire [9:0] spr1_clip_r_raw = (word_x1 > x1_right) ? (word_x1 - x1_right) : 10'd0;
    wire [9:0] spr2_clip_r_raw = (word_x1 > x2_right) ? (word_x1 - x2_right) : 10'd0;
    wire [9:0] spr3_clip_r_raw = (word_x1 > x3_right) ? (word_x1 - x3_right) : 10'd0;

    wire [4:0] spr0_clip_l = (spr0_clip_l_raw > 10'd15) ? 5'd15 : spr0_clip_l_raw[4:0];
    wire [4:0] spr1_clip_l = (spr1_clip_l_raw > 10'd15) ? 5'd15 : spr1_clip_l_raw[4:0];
    wire [4:0] spr2_clip_l = (spr2_clip_l_raw > 10'd15) ? 5'd15 : spr2_clip_l_raw[4:0];
    wire [4:0] spr3_clip_l = (spr3_clip_l_raw > 10'd15) ? 5'd15 : spr3_clip_l_raw[4:0];

    wire [4:0] spr0_clip_r = (spr0_clip_r_raw > 10'd15) ? 5'd15 : spr0_clip_r_raw[4:0];
    wire [4:0] spr1_clip_r = (spr1_clip_r_raw > 10'd15) ? 5'd15 : spr1_clip_r_raw[4:0];
    wire [4:0] spr2_clip_r = (spr2_clip_r_raw > 10'd15) ? 5'd15 : spr2_clip_r_raw[4:0];
    wire [4:0] spr3_clip_r = (spr3_clip_r_raw > 10'd15) ? 5'd15 : spr3_clip_r_raw[4:0];

    // Effective pixel offset within the sprite for the first visible pixel of this word
    wire signed [10:0] spr0_word_eff_s = spr0_word_pix0_s + $signed({6'd0, spr0_clip_l});
    wire signed [10:0] spr1_word_eff_s = spr1_word_pix0_s + $signed({6'd0, spr1_clip_l});
    wire signed [10:0] spr2_word_eff_s = spr2_word_pix0_s + $signed({6'd0, spr2_clip_l});
    wire signed [10:0] spr3_word_eff_s = spr3_word_pix0_s + $signed({6'd0, spr3_clip_l});

    wire [9:0] spr0_word_eff = (spr0_word_eff_s < 0) ? 10'd0 : spr0_word_eff_s[9:0];
    wire [9:0] spr1_word_eff = (spr1_word_eff_s < 0) ? 10'd0 : spr1_word_eff_s[9:0];
    wire [9:0] spr2_word_eff = (spr2_word_eff_s < 0) ? 10'd0 : spr2_word_eff_s[9:0];
    wire [9:0] spr3_word_eff = (spr3_word_eff_s < 0) ? 10'd0 : spr3_word_eff_s[9:0];

    // Digit column (0..7): normal uses /8, double uses /16
    wire [2:0] spr0_digit_col = double_size_f ? spr0_word_eff[9:4] : spr0_word_eff[9:3];
    wire [2:0] spr1_digit_col = double_size_f ? spr1_word_eff[9:4] : spr1_word_eff[9:3];
    wire [2:0] spr2_digit_col = double_size_f ? spr2_word_eff[9:4] : spr2_word_eff[9:3];
    wire [2:0] spr3_digit_col = double_size_f ? spr3_word_eff[9:4] : spr3_word_eff[9:3];

    // Glyph row (0..spr_h-1) in the source glyph space
    wire signed [12:0] spr0_raw_row_s = py_s - spr0_top_s;
    wire signed [12:0] spr1_raw_row_s = py_s - spr1_top_s;
    wire signed [12:0] spr2_raw_row_s = py_s - spr2_top_s;
    wire signed [12:0] spr3_raw_row_s = py_s - spr3_top_s;

    wire [4:0] spr0_raw_row = spr0_raw_row_s[4:0];
    wire [4:0] spr1_raw_row = spr1_raw_row_s[4:0];
    wire [4:0] spr2_raw_row = spr2_raw_row_s[4:0];
    wire [4:0] spr3_raw_row = spr3_raw_row_s[4:0];

    wire [3:0] spr0_glyph_row = double_size_f ? spr0_raw_row[4:1] : spr0_raw_row[3:0];
    wire [3:0] spr1_glyph_row = double_size_f ? spr1_raw_row[4:1] : spr1_raw_row[3:0];
    wire [3:0] spr2_glyph_row = double_size_f ? spr2_raw_row[4:1] : spr2_raw_row[3:0];
    wire [3:0] spr3_glyph_row = double_size_f ? spr3_raw_row[4:1] : spr3_raw_row[3:0];

    // Sub-character pixel offset within the digit (normal: 0..7, double: 0..15)
    wire [3:0] spr0_bit_off = double_size_f ? spr0_word_eff[3:0] : {1'b0, spr0_word_eff[2:0]};
    wire [3:0] spr1_bit_off = double_size_f ? spr1_word_eff[3:0] : {1'b0, spr1_word_eff[2:0]};
    wire [3:0] spr2_bit_off = double_size_f ? spr2_word_eff[3:0] : {1'b0, spr2_word_eff[2:0]};
    wire [3:0] spr3_bit_off = double_size_f ? spr3_word_eff[3:0] : {1'b0, spr3_word_eff[2:0]};

    // ─────────────────────────────────────────────────────────────
    // Per-word sprite iteration state
    //   - cur_spr is a running "cursor" across sprites 0..3
    //   - spr_mask_lat captures which sprites overlap THIS scan word
    //   - We render each overlapping sprite contribution, then composite into one word
    // ─────────────────────────────────────────────────────────────
    reg [1:0] cur_spr;
    reg [3:0] spr_mask_lat;   // bit0..bit3 correspond to sprite0..sprite3

    // Force selection to the lowest-index overlapping sprite if cur_spr isn't in-mask
    wire [1:0] first_spr_word =
        in_spr0 ? 2'd0 :
        in_spr1 ? 2'd1 :
        in_spr2 ? 2'd2 : 2'd3;

    wire cur_in_mask =
        (cur_spr == 2'd0) ? in_spr0 :
        (cur_spr == 2'd1) ? in_spr1 :
        (cur_spr == 2'd2) ? in_spr2 : in_spr3;

    wire [1:0] sel_spr = cur_in_mask ? cur_spr : first_spr_word;

    // Selected-sprite derived signals
    wire [2:0] sel_digit_col = (sel_spr == 2'd0) ? spr0_digit_col :
                               (sel_spr == 2'd1) ? spr1_digit_col :
                               (sel_spr == 2'd2) ? spr2_digit_col : spr3_digit_col;

    wire [3:0] sel_glyph_row = (sel_spr == 2'd0) ? spr0_glyph_row :
                               (sel_spr == 2'd1) ? spr1_glyph_row :
                               (sel_spr == 2'd2) ? spr2_glyph_row : spr3_glyph_row;

    wire [3:0] sel_bit_off = (sel_spr == 2'd0) ? spr0_bit_off :
                             (sel_spr == 2'd1) ? spr1_bit_off :
                             (sel_spr == 2'd2) ? spr2_bit_off : spr3_bit_off;

    wire [4:0] sel_clip_l = (sel_spr == 2'd0) ? spr0_clip_l :
                            (sel_spr == 2'd1) ? spr1_clip_l :
                            (sel_spr == 2'd2) ? spr2_clip_l : spr3_clip_l;

    wire [4:0] sel_clip_r = (sel_spr == 2'd0) ? spr0_clip_r :
                            (sel_spr == 2'd1) ? spr1_clip_r :
                            (sel_spr == 2'd2) ? spr2_clip_r : spr3_clip_r;

    // Normal mode may need 3 glyph bytes when shifted
    wire sel_need_third = (!double_size_f) && (sel_bit_off[2:0] != 3'd0);
    // Double mode may need next digit when shifted
    wire sel_need_next  = ( double_size_f) && (sel_bit_off[3:0] != 4'd0);

    // Clamp digit columns at the right edge
    wire [2:0] sel_next_digit_col  = (sel_digit_col == 3'd7) ? 3'd7 : (sel_digit_col + 3'd1);
    wire [2:0] sel_right_digit_col = (sel_digit_col >= 3'd7) ? 3'd7 : (sel_digit_col + 3'd1);
    wire [2:0] sel_third_digit_col = (sel_digit_col >= 3'd6) ? 3'd7 : (sel_digit_col + 3'd2);

    // ─────────────────────────────────────────────────────────────
    // Helper functions
    // ─────────────────────────────────────────────────────────────
    function [3:0] get_digit;
        input [31:0] val;
        input [2:0]  col;
        begin
            // Picks the hex digit from MS nibble to LS nibble
            case (col)
                3'd0: get_digit = val[31:28];
                3'd1: get_digit = val[27:24];
                3'd2: get_digit = val[23:20];
                3'd3: get_digit = val[19:16];
                3'd4: get_digit = val[15:12];
                3'd5: get_digit = val[11:8];
                3'd6: get_digit = val[7:4];
                3'd7: get_digit = val[3:0];
                default: get_digit = 4'h0;
            endcase
        end
    endfunction

    function [31:0] get_value;
        input [1:0]  spr;
        input [31:0] v0, v1, v2, v3;
        begin
            // Maps sprite index -> the corresponding 32-bit value
            case (spr)
                2'd0: get_value = v0;
                2'd1: get_value = v1;
                2'd2: get_value = v2;
                2'd3: get_value = v3;
                default: get_value = v0;
            endcase
        end
    endfunction

    // Return the next sprite index AFTER cur that is set in mask.
    // If none exist, returns cur (caller treats that as "done").
    function [1:0] next_spr_in_mask;
        input [1:0] cur;
        input [3:0] mask;
        begin
            if ((cur < 2'd3) && mask[cur+1])       next_spr_in_mask = cur + 2'd1;
            else if ((cur < 2'd2) && mask[cur+2])  next_spr_in_mask = cur + 2'd2;
            else if ((cur < 2'd1) && mask[cur+3])  next_spr_in_mask = cur + 2'd3;
            else                                   next_spr_in_mask = cur;
        end
    endfunction

    // Normal-mode word builder with pixel-accurate X shift.
    // Builds 16 pixels from 2 or 3 adjacent 8px glyph rows.
    function [63:0] build_word_normal_shifted;
        input [7:0] left_row;
        input [7:0] mid_row;
        input [7:0] right_row;
        input [2:0] bit_off;
        input       need_third;
        input [4:0] clip_l;
        input [4:0] clip_r;
        input [3:0] color;
        integer i;
        reg [63:0] w;
        reg [7:0]  rrow;
        reg [23:0] bits24;
        reg [15:0] bits16;
        reg [4:0]  clip_l_s;
        reg [4:0]  clip_r_s;
        begin
            // Clip values are only meaningful over the 0..15 range
            clip_l_s = (clip_l > 5'd15) ? 5'd15 : clip_l;
            clip_r_s = (clip_r > 5'd15) ? 5'd15 : clip_r;

            // Gate right_row when not needed
            rrow  = need_third ? right_row : 8'h00;

            // bit[7] is leftmost pixel; keep same orientation
            bits24 = {left_row, mid_row, rrow};
            bits16 = bits24[23-bit_off -: 16];

            // For each pixel in the 16px word:
            //   - blank if it lies outside the sprite's x-range (clip_l/clip_r)
            //   - otherwise color it if bits16 says "on"
            for (i = 0; i < 16; i = i + 1) begin
                if ((i < clip_l_s) || (i > (15 - clip_r_s)))
                    w[i*4 +: 4] = 4'h0;
                else
                    w[i*4 +: 4] = bits16[15-(i-clip_l_s)] ? color : 4'h0;
            end

            build_word_normal_shifted = w;
        end
    endfunction

    // Double-size shifted word builder (16px word from 1 or 2 adjacent digits).
    function [63:0] build_word_double_shifted;
        input [7:0] a_row;
        input [7:0] b_row;
        input [3:0] color;
        input [3:0] bit_off;     // 0..15
        input       need_next;
        input [4:0] clip_l;
        input [4:0] clip_r;
        integer i;
        reg [63:0] w;
        reg [4:0]  clip_l_s;
        reg [4:0]  clip_r_s;
        reg [15:0] a_exp;
        reg [15:0] b_exp;
        reg [31:0] bits32;
        reg [15:0] bits16;
        begin
            clip_l_s = (clip_l > 5'd15) ? 5'd15 : clip_l;
            clip_r_s = (clip_r > 5'd15) ? 5'd15 : clip_r;

            // Expand 8 bits -> 16 bits by duplicating each pixel horizontally.
            // a_row[7] is leftmost pixel, preserve that mapping.
            for (i = 0; i < 8; i = i + 1) begin
                a_exp[15 - (i*2)]     = a_row[7-i];
                a_exp[15 - (i*2) - 1] = a_row[7-i];
                b_exp[15 - (i*2)]     = need_next ? b_row[7-i] : 1'b0;
                b_exp[15 - (i*2) - 1] = need_next ? b_row[7-i] : 1'b0;
            end

            bits32 = {a_exp, b_exp};
            bits16 = bits32[31-bit_off -: 16];

            for (i = 0; i < 16; i = i + 1) begin
                if ((i < clip_l_s) || (i > (15 - clip_r_s)))
                    w[i*4 +: 4] = 4'h0;
                else
                    w[i*4 +: 4] = bits16[15-(i-clip_l_s)] ? color : 4'h0;
            end

            build_word_double_shifted = w;
        end
    endfunction

    // Collision/overlay compositor:
    // If 2+ nonzero colors overlap on a pixel, force BLUE.
    function [63:0] composite_4_words;
        input [63:0] w0;
        input [63:0] w1;
        input [63:0] w2;
        input [63:0] w3;
        integer i;
        reg [63:0] outw;
        reg [3:0] c0, c1, c2, c3;
        reg [2:0] nz_cnt;
        reg [3:0] last_color;
        begin
            outw = 64'h0;

            for (i = 0; i < 16; i = i + 1) begin
                c0 = w0[i*4 +: 4];
                c1 = w1[i*4 +: 4];
                c2 = w2[i*4 +: 4];
                c3 = w3[i*4 +: 4];

                nz_cnt     = 0;
                last_color = 4'h0;

                if (c0 != 4'h0) begin nz_cnt = nz_cnt + 1; last_color = c0; end
                if (c1 != 4'h0) begin nz_cnt = nz_cnt + 1; last_color = c1; end
                if (c2 != 4'h0) begin nz_cnt = nz_cnt + 1; last_color = c2; end
                if (c3 != 4'h0) begin nz_cnt = nz_cnt + 1; last_color = c3; end

                if (nz_cnt == 0)
                    outw[i*4 +: 4] = 4'h0;
                else if (nz_cnt == 1)
                    outw[i*4 +: 4] = last_color;
                else
                    outw[i*4 +: 4] = 4'h4; // BLUE for any overlap
            end

            composite_4_words = outw;
        end
    endfunction

    // ─────────────────────────────────────────────────────────────
    // Latched per-sprite context for the current "sprite pass"
    // ─────────────────────────────────────────────────────────────
    reg [1:0] active_spr_lat;
    reg [3:0] glyph_row_lat;
    reg [2:0] char_col_lat;
    reg [2:0] right_char_col_lat;
    reg [2:0] third_char_col_lat;
    reg [3:0] spr_color_lat;
    reg       double_size_lat;

    // Per-sprite contribution words for the CURRENT output word
    reg [63:0] spr_word0, spr_word1, spr_word2, spr_word3;

    // Sub-character shift / spanning flags
    reg [3:0] bit_off_lat;
    reg       need_third_lat;
    reg       need_next_lat;
    reg [2:0] next_char_col_lat;

    // X-clip amounts for this output word
    reg [4:0] clip_l_lat;
    reg [4:0] clip_r_lat;

    // ─────────────────────────────────────────────────────────────
    // FSM: controls ROM lookups and DDR write pacing
    //
    // The ROM output (pixel_row) is registered, so we "request", then wait,
    // then capture. Normal mode may need up to 3 glyph bytes when shifted.
    //
    // High-level per output word:
    //   - If no sprite overlap: write black
    //   - Else:
    //       iterate overlapping sprites:
    //         request needed glyph rows
    //         build that sprite's 16px contribution word (spr_wordX)
    //       composite spr_word0..3
    //       write composited word to DDR
    // ─────────────────────────────────────────────────────────────
    localparam S_IDLE    = 4'd0;
    localparam S_CALC1   = 4'd1;
    localparam S_WAIT0   = 4'd2;
    localparam S_LCAP    = 4'd3;
    localparam S_WAIT1   = 4'd4;
    localparam S_RCAP    = 4'd5;
    localparam S_WAIT2   = 4'd6;
    localparam S_TREADY  = 4'd7;
    localparam S_WR_REQ  = 4'd8;
    localparam S_WR_ACK  = 4'd9;
    localparam S_COMPOSE = 4'd10;
    localparam S_SETSPR  = 4'd11;
    localparam S_CWAIT   = 4'd12;

    reg [3:0] state;

    // Captured ROM rows for the current sprite-pass
    reg [7:0] left_pixel_row;
    reg [7:0] mid_pixel_row;
    reg [7:0] third_pixel_row;

    // Next sprite to process (registered so sprite changes are clean)
    reg [1:0] next_spr_reg;

    // "Start frame" when we have a pending request and the SD values are ready
    wire frame_start = (fda_pulse || fda_pending) && values_ready;

    // Next sprite in mask (pure combinational from the current cursor + mask)
    wire [1:0] nxt_spr_wire = next_spr_in_mask(cur_spr, spr_mask_lat);

    // ─────────────────────────────────────────────────────────────
    // Main sequential block: frame scan + FSM
    // ─────────────────────────────────────────────────────────────
    always @(posedge clk_cpu or negedge resetn) begin
        // All internal state is fully reset so the first frame always starts clean :contentReference[oaicite:2]{index=2}
        if (!resetn) begin
            state           <= S_IDLE;
            rendering       <= 1'b0;

            word_cnt        <= 15'd0;
            word_col        <= 6'd0;
            pixel_y         <= 10'd0;
            wr_addr_cnt     <= 27'd0;

            wr_addr         <= 27'd0;
            wr_data         <= 64'd0;
            wr_req          <= 1'b0;

            frame_done_req  <= 1'b0;

            char_index      <= 4'd0;
            char_row        <= 4'd0;

            left_pixel_row  <= 8'd0;
            mid_pixel_row   <= 8'd0;
            third_pixel_row <= 8'd0;

            active_spr_lat     <= 2'd0;
            glyph_row_lat      <= 4'd0;
            char_col_lat       <= 3'd0;
            right_char_col_lat <= 3'd0;
            third_char_col_lat <= 3'd0;

            bit_off_lat       <= 4'd0;
            need_third_lat    <= 1'b0;
            need_next_lat     <= 1'b0;
            next_char_col_lat <= 3'd0;

            clip_l_lat      <= 5'd0;
            clip_r_lat      <= 5'd0;

            spr_color_lat   <= 4'd0;
            double_size_lat <= 1'b0;

            spr_word0 <= 64'h0;
            spr_word1 <= 64'h0;
            spr_word2 <= 64'h0;
            spr_word3 <= 64'h0;

            cur_spr      <= 2'd0;
            spr_mask_lat <= 4'b0000;
            next_spr_reg <= 2'd0;

            // Latched frame inputs
            sprite0_x_f <= 10'd0; sprite0_y_f <= 10'd0;
            sprite1_x_f <= 10'd0; sprite1_y_f <= 10'd0;
            sprite2_x_f <= 10'd0; sprite2_y_f <= 10'd0;
            sprite3_x_f <= 10'd0; sprite3_y_f <= 10'd0;
            double_size_f <= 1'b0;
            sprite_mode_f <= 2'd0;

        end else begin
            // ── FSM controlling render pipeline ────────────────────
            case (state)

                S_IDLE: begin
                    // Idle until a "start frame" event arrives and SD values are valid
                    if (frame_start) begin
                        // Reset scan counters for the new frame
                        word_cnt    <= 15'd0;
                        word_col    <= 6'd0;
                        pixel_y     <= 10'd0;
                        wr_addr_cnt <= back_base;

                        rendering   <= 1'b1;
                        state       <= S_CALC1;

                        // Start each new output word by scanning sprites from 0
                        cur_spr <= 2'd0;

                        // Latch geometry inputs for the entire frame (prevents tearing)
                        sprite0_x_f <= sprite0_x; sprite0_y_f <= sprite0_y;
                        sprite1_x_f <= sprite1_x; sprite1_y_f <= sprite1_y;
                        sprite2_x_f <= sprite2_x; sprite2_y_f <= sprite2_y;
                        sprite3_x_f <= sprite3_x; sprite3_y_f <= sprite3_y;

                        double_size_f <= double_size;
                        sprite_mode_f <= sprite_mode;
                    end else begin
                        state <= S_IDLE;
                    end
                end

                S_CALC1: begin
                    // Decide what we're drawing for this output word:
                    //   - If no sprite overlaps: write black immediately
                    //   - Else: latch sprite overlap set and request the first glyph row
                    if (in_any_spr) begin
                        // Latch which sprites overlap THIS output word
                        spr_mask_lat <= {in_spr3, in_spr2, in_spr1, in_spr0};

                        // Choose which sprite to process on this pass (sel_spr is mask-safe)
                        active_spr_lat <= sel_spr;

                        // Latch geometry needed by the glyph fetch/build pipeline
                        glyph_row_lat      <= sel_glyph_row;
                        char_col_lat       <= sel_digit_col;
                        right_char_col_lat <= sel_right_digit_col;
                        third_char_col_lat <= sel_third_digit_col;

                        clip_l_lat <= sel_clip_l;
                        clip_r_lat <= sel_clip_r;

                        double_size_lat   <= double_size_f;
                        bit_off_lat       <= sel_bit_off;
                        need_third_lat    <= sel_need_third;
                        need_next_lat     <= sel_need_next;
                        next_char_col_lat <= sel_next_digit_col;

                        // Pick sprite color:
                        //   - display disabled => black
                        //   - sprite 0/2 optionally red (highlight_13)
                        //   - sprite 1/3 optionally green (highlight_24)
                        //   - otherwise white
                        spr_color_lat <= (!display_en) ? 4'h0 :
                                         (((sel_spr == 2'd0) || (sel_spr == 2'd2)) && highlight_13) ? 4'h2 :
                                         (((sel_spr == 2'd1) || (sel_spr == 2'd3)) && highlight_24) ? 4'h3 :
                                         4'h1;

                        // Request FIRST char from ROM for the selected sprite/digit
                        char_index <= get_digit(
                            get_value(sel_spr, value0, value1, value2, value3),
                            sel_digit_col
                        );
                        char_row   <= sel_glyph_row;

                        state <= S_WAIT0;
                    end else begin
                        // No sprite overlap: write black
                        wr_addr <= wr_addr_cnt;
                        wr_data <= 64'h0;
                        wr_req  <= ~wr_req;
                        state   <= S_WR_ACK;
                    end
                end

                S_WAIT0: begin
                    // Wait one cycle for registered ROM output
                    state <= S_LCAP;
                end

                S_LCAP: begin
                    // Capture the first requested glyph row
                    if (double_size_lat) begin
                        left_pixel_row <= pixel_row;

                        // In double mode, fetch digit N+1 only if the word spans into it
                        if (need_next_lat) begin
                            char_index <= get_digit(
                                get_value(active_spr_lat, value0, value1, value2, value3),
                                next_char_col_lat
                            );
                            char_row <= glyph_row_lat;
                            state    <= S_WAIT1;
                        end else begin
                            mid_pixel_row <= 8'h00;
                            state         <= S_WR_REQ;
                        end
                    end else begin
                        // Normal mode always fetches left + right; may fetch a third if shifted
                        left_pixel_row <= pixel_row;

                        char_index <= get_digit(
                            get_value(active_spr_lat, value0, value1, value2, value3),
                            right_char_col_lat
                        );
                        char_row <= glyph_row_lat;

                        state <= S_WAIT1;
                    end
                end

                S_WAIT1: begin
                    // Wait one cycle for the second requested ROM output
                    state <= S_RCAP;
                end

                S_RCAP: begin
                    // Capture the second glyph row and decide if a third is needed
                    if (double_size_lat) begin
                        mid_pixel_row <= pixel_row;
                        state         <= S_WR_REQ;
                    end else begin
                        mid_pixel_row <= pixel_row;

                        if (need_third_lat) begin
                            char_index <= get_digit(
                                get_value(active_spr_lat, value0, value1, value2, value3),
                                third_char_col_lat
                            );
                            char_row <= glyph_row_lat;
                            state    <= S_WAIT2;
                        end else begin
                            state <= S_WR_REQ;
                        end
                    end
                end

                S_WAIT2: begin
                    // Wait one cycle for the third requested ROM output
                    state <= S_TREADY;
                end

                S_TREADY: begin
                    // Capture third glyph row (normal mode shifted case)
                    third_pixel_row <= pixel_row;
                    state           <= S_WR_REQ;
                end

                S_WR_REQ: begin
                    // Build the current sprite's 16px contribution word.
                    // This does NOT write DDR yet; we may still need to process more sprites
                    // that overlap this same output word.
                    if (double_size_lat) begin
                        // Double-size: build from digit N and optionally digit N+1
                        case (active_spr_lat)
                            2'd0: spr_word0 <= build_word_double_shifted(left_pixel_row, mid_pixel_row, spr_color_lat,
                                                                        bit_off_lat, need_next_lat, clip_l_lat, clip_r_lat);
                            2'd1: spr_word1 <= build_word_double_shifted(left_pixel_row, mid_pixel_row, spr_color_lat,
                                                                        bit_off_lat, need_next_lat, clip_l_lat, clip_r_lat);
                            2'd2: spr_word2 <= build_word_double_shifted(left_pixel_row, mid_pixel_row, spr_color_lat,
                                                                        bit_off_lat, need_next_lat, clip_l_lat, clip_r_lat);
                            2'd3: spr_word3 <= build_word_double_shifted(left_pixel_row, mid_pixel_row, spr_color_lat,
                                                                        bit_off_lat, need_next_lat, clip_l_lat, clip_r_lat);
                            default: begin
                                spr_word0 <= spr_word0;
                                spr_word1 <= spr_word1;
                                spr_word2 <= spr_word2;
                                spr_word3 <= spr_word3;
                            end
                        endcase
                    end else begin
                        // Normal-size: build from 2 glyph rows, optionally 3 when shifted
                        case (active_spr_lat)
                            2'd0: spr_word0 <= build_word_normal_shifted(left_pixel_row, mid_pixel_row,
                                                                         need_third_lat ? third_pixel_row : 8'h00,
                                                                         bit_off_lat[2:0], need_third_lat,
                                                                         clip_l_lat, clip_r_lat, spr_color_lat);
                            2'd1: spr_word1 <= build_word_normal_shifted(left_pixel_row, mid_pixel_row,
                                                                         need_third_lat ? third_pixel_row : 8'h00,
                                                                         bit_off_lat[2:0], need_third_lat,
                                                                         clip_l_lat, clip_r_lat, spr_color_lat);
                            2'd2: spr_word2 <= build_word_normal_shifted(left_pixel_row, mid_pixel_row,
                                                                         need_third_lat ? third_pixel_row : 8'h00,
                                                                         bit_off_lat[2:0], need_third_lat,
                                                                         clip_l_lat, clip_r_lat, spr_color_lat);
                            2'd3: spr_word3 <= build_word_normal_shifted(left_pixel_row, mid_pixel_row,
                                                                         need_third_lat ? third_pixel_row : 8'h00,
                                                                         bit_off_lat[2:0], need_third_lat,
                                                                         clip_l_lat, clip_r_lat, spr_color_lat);
                            default: begin
                                spr_word0 <= spr_word0;
                                spr_word1 <= spr_word1;
                                spr_word2 <= spr_word2;
                                spr_word3 <= spr_word3;
                            end
                        endcase
                    end

                    // Decide whether to process another overlapping sprite or move to compose.
                    // If nxt_spr_wire == cur_spr, there is no additional sprite to render for this word.
                    if (nxt_spr_wire != cur_spr) begin
                        next_spr_reg <= nxt_spr_wire;
                        state        <= S_SETSPR;
                    end else begin
                        // Give the last spr_wordX nonblocking assignment one cycle to land
                        state <= S_CWAIT;
                    end
                end

                S_SETSPR: begin
                    // Commit the next sprite cursor and go back to generate its contribution
                    cur_spr <= next_spr_reg;
                    state   <= S_CALC1;
                end

                S_CWAIT: begin
                    // One-cycle spacer so spr_word regs are stable before composition
                    state <= S_COMPOSE;
                end

                S_COMPOSE: begin
                    // Composite all sprite contribution words into the final 64-bit output word
                    wr_addr <= wr_addr_cnt;
                    wr_data <= composite_4_words(spr_word0, spr_word1, spr_word2, spr_word3);
                    wr_req  <= ~wr_req;
                    state   <= S_WR_ACK;
                end

                S_WR_ACK: begin
                    // Wait for the DDR controller to acknowledge the write toggle
                    if (wr_ack_pulse) begin
                        // End-of-frame check
                        if (word_cnt == (TOTAL_WORDS - 1)) begin
                            rendering      <= 1'b0;
                            frame_done_req <= ~frame_done_req;
                            state          <= S_IDLE;
                        end else begin
                            // Advance scan position to the next output word
                            word_cnt    <= word_cnt + 1'b1;
                            wr_addr_cnt <= wr_addr_cnt + ADDR_STEP;

                            if (word_col == 6'd39) begin
                                word_col <= 6'd0;
                                pixel_y  <= pixel_y + 1'b1;
                            end else begin
                                word_col <= word_col + 1'b1;
                            end

                            // Clear contributions so each output word starts clean
                            spr_word0 <= 64'h0;
                            spr_word1 <= 64'h0;
                            spr_word2 <= 64'h0;
                            spr_word3 <= 64'h0;

                            // Restart sprite iteration for the next output word
                            cur_spr <= 2'd0;
                            state   <= S_CALC1;
                        end
                    end else begin
                        state <= S_WR_ACK;
                    end
                end

                default: begin
                    // Safety: recover to idle if state ever goes invalid
                    state <= S_IDLE;
                end

            endcase
        end
    end

endmodule