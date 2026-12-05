// top_v.v
`timescale 1ns / 1ps

// top_v
// System integration wrapper.
// - Generates internal clocks from the 100 MHz input
// - Wires SD → CDC → loader values into the renderer
// - Wires renderer writes into DDR2 framebuffer controller
// - Streams DDR2 readout through an async FIFO into VGA timing/palette
// - Wires button controller + sprite controller into the renderer
//
// Top-level is intended to be "plumbing": mostly instances and connections.

module top_v (
    // ── Board clock/reset ─────────────────────────────────────────────
    input  wire        clk100mhz,
    input  wire        resetn,           // active-low system reset from board
    output wire [15:0] led,

    // ── DDR2 interface (MIG) ─────────────────────────────────────────
    inout  [15:0]      ddr2_dq,
    inout  [1:0]       ddr2_dqs_n,
    inout  [1:0]       ddr2_dqs_p,
    output [12:0]      ddr2_addr,
    output [2:0]       ddr2_ba,
    output             ddr2_ras_n,
    output             ddr2_cas_n,
    output             ddr2_we_n,
    output [0:0]       ddr2_ck_p,
    output [0:0]       ddr2_ck_n,
    output [0:0]       ddr2_cke,
    output [0:0]       ddr2_cs_n,
    output [1:0]       ddr2_dm,
    output [0:0]       ddr2_odt,

    // ── VGA DAC pins ────────────────────────────────────────────────
    output [3:0]       RED,
    output [3:0]       GRN,
    output [3:0]       BLU,
    output             HSYNC,
    output             VSYNC,

    // ── Pushbuttons (raw) ───────────────────────────────────────────
    input  wire        BTNC,
    input  wire        BTNU,
    input  wire        BTND,
    input  wire        BTNL,
    input  wire        BTNR,

    // ── SD card interface ───────────────────────────────────────────
    input  wire        sddat0,
    output wire        sdcard_pwr_n,
    output wire        sdclk,
    inout  wire        sdcmd,
    output wire        sddat1, sddat2, sddat3
);

    // =================================================================
    // Clocks / reset
    // =================================================================
    wire clk_mem, clk_vga, clk_cpu, clk_sd;
    wire pll_locked;

    // PLL: derives all internal clocks from clk100mhz
    pll pll1 (
        .resetn  (resetn),
        .locked  (pll_locked),
        .clk_in  (clk100mhz),
        .clk_mem (clk_mem),
        .clk_vga (clk_vga),
        .clk_cpu (clk_cpu),
        .clk_sd  (clk_sd)
    );

    // System reset gating:
    // Hold the design in reset until both resetn is released and PLL is locked.
    wire sys_resetn = resetn & pll_locked;

    // =================================================================
    // Button controller (debounce + mode toggles)
    // =================================================================
    wire display_en, highlight_13, highlight_24, double_size;
    wire [1:0] sprite_mode;
    wire [4:0] dbg_btn;

    button_controller btn_ctrl (
        .clk          (clk_cpu),
        .resetn       (sys_resetn),
        .BTNC         (BTNC),
        .BTNU         (BTNU),
        .BTND         (BTND),
        .BTNL         (BTNL),
        .BTNR         (BTNR),
        .display_en   (display_en),
        .highlight_13 (highlight_13),
        .highlight_24 (highlight_24),
        .double_size  (double_size),
        .sprite_mode  (sprite_mode),
        .dbg_btn      (dbg_btn)
    );

    // =================================================================
    // Sprite controller (center-based positions, updated on vsync)
    // =================================================================
    wire        sp_hb;
    wire [1:0]  sp_mode_dbg;
    wire [10:0] sp_x0, sp_x1, sp_x2, sp_x3;
    wire [9:0]  sp_y0, sp_y1, sp_y2, sp_y3;

    // VGA vsync pulse (clk_vga domain) and a synchronized pulse in clk_cpu domain
    wire vsync_pulse_vga;
    wire vsync_pulse_cpu;

    sprite_ctrl #(
        .CLK_HZ             (100_000_000),
        .HB_HZ              (2),
        .MOVE_EVERY_N_VSYNC (1)          // 1 = move every frame
    ) sp_ctrl (
        .clk            (clk_cpu),
        .resetn         (sys_resetn),
        .sprite_mode_in (sprite_mode),
        .double_size    (double_size),
        .vsync_pulse    (vsync_pulse_cpu),

        .hb             (sp_hb),
        .mode_dbg       (sp_mode_dbg),

        .x0             (sp_x0), .y0 (sp_y0),
        .x1             (sp_x1), .y1 (sp_y1),
        .x2             (sp_x2), .y2 (sp_y2),
        .x3             (sp_x3), .y3 (sp_y3)
    );

    // =================================================================
    // SD → CDC → values loader (4x 32-bit words)
    // =================================================================
    wire [31:0] sd_data;
    wire        sd_lineflag;
    wire        sd_finish;
    wire [15:0] sd_led;

    sd_interface sd_if (
        .clk_sd       (clk_sd),
        .resetn       (sys_resetn),
        .sdcard_pwr_n (sdcard_pwr_n),
        .sdclk        (sdclk),
        .sdcmd        (sdcmd),
        .sddat0       (sddat0),
        .sddat1       (sddat1),
        .sddat2       (sddat2),
        .sddat3       (sddat3),
        .led          (sd_led),
        .data         (sd_data),
        .sd_finish    (sd_finish),
        .lineflag     (sd_lineflag)
    );

    wire [31:0] cpu_data;
    wire        cpu_lineflag_pulse;

    // CDC of the SD "line complete" toggle + 32-bit data into clk_cpu domain
    sd_sync sd_cdc (
        .clk_cpu           (clk_cpu),
        .resetn            (sys_resetn),
        .sd_data           (sd_data),
        .sd_lineflag       (sd_lineflag),
        .cpu_lineflag_pulse(cpu_lineflag_pulse),
        .cpu_data          (cpu_data)
    );

    wire [31:0] value0, value1, value2, value3;
    wire        values_ready;

    // Captures first 4 lines from SD and holds them forever
    sd_data_loader sd_loader (
        .clk_cpu           (clk_cpu),
        .resetn            (sys_resetn),
        .cpu_data          (cpu_data),
        .cpu_lineflag_pulse(cpu_lineflag_pulse),
        .value0            (value0),
        .value1            (value1),
        .value2            (value2),
        .value3            (value3),
        .values_ready      (values_ready)
    );

    // =================================================================
    // DDR2 framebuffer controller + async FIFO bridge
    // =================================================================
    wire        ui_clk, ui_rst;
    wire        fb_ready;
    wire        calib_done;
    wire        ready_toggle;

    // DDR2 → FIFO write side
    wire [63:0] fifo_wr_data;
    wire        fifo_wr_en;
    wire        fifo_full;
    wire        fifo_rst;

    // FIFO read side → VGA
    wire [63:0] fifo_rd_data;
    wire        fifo_rd_en;
    wire        fifo_empty;

    // Renderer write channel into DDR2 controller
    wire [26:0] wr_addr;
    wire [63:0] wr_data;
    wire        wr_req;
    wire        wr_ack;

    // Frame swap handshake
    wire        frame_done_req;
    wire        frame_done_ack;
    wire [26:0] back_buf_base;

    // Debug signals from DDR2 controller (kept for LED probing)
    wire        debug_rd_active;
    wire [3:0]  debug_state;
    wire        debug_vsync_seen;
    wire        debug_front_buf;
    wire        debug_wr_pending;
    wire        debug_app_wdf_rdy;
    wire        debug_app_rdy;
    wire        debug_drain_active;

    ddr2_fb_ctrl fb (
        .clk_mem           (clk_mem),
        .sys_rst_n          (sys_resetn),

        .ddr2_dq            (ddr2_dq),
        .ddr2_dqs_n         (ddr2_dqs_n),
        .ddr2_dqs_p         (ddr2_dqs_p),
        .ddr2_addr          (ddr2_addr),
        .ddr2_ba            (ddr2_ba),
        .ddr2_ras_n         (ddr2_ras_n),
        .ddr2_cas_n         (ddr2_cas_n),
        .ddr2_we_n          (ddr2_we_n),
        .ddr2_ck_p          (ddr2_ck_p),
        .ddr2_ck_n          (ddr2_ck_n),
        .ddr2_cke           (ddr2_cke),
        .ddr2_cs_n          (ddr2_cs_n),
        .ddr2_dm            (ddr2_dm),
        .ddr2_odt           (ddr2_odt),

        .ui_clk             (ui_clk),
        .ui_rst             (ui_rst),
        .ready              (fb_ready),

        .fifo_wr_data       (fifo_wr_data),
        .fifo_wr_en         (fifo_wr_en),
        .fifo_full          (fifo_full),
        .fifo_rst           (fifo_rst),

        // vsync from VGA output is used to trigger readout / buffer swap timing
        .vsync_in           (VSYNC),

        .wr_addr            (wr_addr),
        .wr_data            (wr_data),
        .wr_req             (wr_req),
        .wr_ack             (wr_ack),

        .frame_done_req     (frame_done_req),
        .frame_done_ack     (frame_done_ack),
        .back_buf_base      (back_buf_base),

        .ready_toggle       (ready_toggle),

        .calib_done         (calib_done),
        .debug_rd_active    (debug_rd_active),
        .debug_state        (debug_state),
        .debug_vsync_seen   (debug_vsync_seen),
        .debug_front_buf    (debug_front_buf),
        .debug_wr_pending   (debug_wr_pending),
        .debug_app_wdf_rdy  (debug_app_wdf_rdy),
        .debug_app_rdy      (debug_app_rdy),
        .debug_drain_active (debug_drain_active)
    );

    // Async FIFO bridges MIG ui_clk → VGA clk_vga
    async_fifo #(
        .DATA_WIDTH (64),
        .ADDR_WIDTH (4)
    ) pixel_fifo (
        // Write side (DDR2/MIG clock domain)
        .wr_clk   (ui_clk),
        .wr_rst   (fifo_rst | ui_rst),
        .wr_data  (fifo_wr_data),
        .wr_en    (fifo_wr_en),
        .wr_full  (fifo_full),

        // Read side (VGA clock domain)
        .rd_clk   (clk_vga),
        .rd_rst   ((~sys_resetn) | fifo_rst),
        .rd_data  (fifo_rd_data),
        .rd_en    (fifo_rd_en),
        .rd_empty (fifo_empty)
    );

    // =================================================================
    // VGA output (timing + palette + FIFO shifter)
    // =================================================================
    vga_output #(
        .DEBUG_OVERLAY_ONLY (1'b0)
    ) vga (
        .clk_vga     (clk_vga),
        .resetn      (sys_resetn),

        .fifo_data   (fifo_rd_data),
        .fifo_empty  (fifo_empty),
        .fifo_rd_en  (fifo_rd_en),

        .RED         (RED),
        .GRN         (GRN),
        .BLU         (BLU),
        .HSYNC       (HSYNC),
        .VSYNC       (VSYNC),

        .vsync_pulse (vsync_pulse_vga)
    );

    // Synchronize vsync_pulse from clk_vga into clk_cpu so sprite motion updates are tear-free
    pulse_sync vsync_cdc (
        .src_clk   (clk_vga),
        .src_rst   (~sys_resetn),     // pulse_sync uses active-high reset
        .src_pulse (vsync_pulse_vga),

        .dst_clk   (clk_cpu),
        .dst_rst   (~sys_resetn),     // pulse_sync uses active-high reset
        .dst_pulse (vsync_pulse_cpu)
    );

    // =================================================================
    // Character ROM + frame renderer (writes back buffer)
    // =================================================================
    wire [3:0] char_index;
    wire [3:0] char_row_addr;
    wire [7:0] pixel_row;

    char_rom_8x16 char_rom (
        .clk        (clk_cpu),
        .char_index (char_index),
        .row        (char_row_addr),
        .pixel_row  (pixel_row)
    );

    wire rendering;
    wire debug_fda_pending;
    wire debug_fda_sync2;

    frame_renderer renderer (
        .clk_cpu          (clk_cpu),
        .resetn           (sys_resetn),

        .value0           (value0),
        .value1           (value1),
        .value2           (value2),
        .value3           (value3),
        .values_ready     (values_ready),

        .char_index       (char_index),
        .char_row         (char_row_addr),
        .pixel_row        (pixel_row),

        .wr_addr          (wr_addr),
        .wr_data          (wr_data),
        .wr_req           (wr_req),
        .wr_ack           (wr_ack),

        .frame_done_req   (frame_done_req),
        .frame_done_ack   (frame_done_ack),
        .back_buf_base    (back_buf_base),

        .ready_toggle     (ready_toggle),

        .display_en       (display_en),
        .highlight_13     (highlight_13),
        .highlight_24     (highlight_24),
        .double_size      (double_size),
        .sprite_mode      (sprite_mode),

        // Sprite centers are produced as 11-bit x and 10-bit y; renderer takes 10-bit x/y.
        .sprite0_x        (sp_x0[9:0]), .sprite0_y (sp_y0),
        .sprite1_x        (sp_x1[9:0]), .sprite1_y (sp_y1),
        .sprite2_x        (sp_x2[9:0]), .sprite2_y (sp_y2),
        .sprite3_x        (sp_x3[9:0]), .sprite3_y (sp_y3),

        .rendering        (rendering),
        .debug_fda_pending(debug_fda_pending),
        .debug_fda_sync2  (debug_fda_sync2)
    );

    // -----------------------------------------------------------------
    // LED debug hookups 
    // -----------------------------------------------------------------
    // assign led[11:0] = { sp_x0[9:4], sp_y0[9:4] };  // coarse x0/y0
//    assign led[11:8] = sp_x0[3:0];   // show low 4 bits of x0 (should count smoothly 0..15 then wrap)
//    assign led[7] = rendering;

//    reg vs_tog;
//    always @(posedge clk_vga or negedge sys_resetn) begin
//        if (!sys_resetn) vs_tog <= 1'b0;
//        else if (vsync_pulse_vga) vs_tog <= ~vs_tog;
//    end

//    assign led[0] = vs_tog;
//    assign led[1] = pll_locked;
//    assign led[2] = sys_resetn;
//    assign led[3] = fifo_empty;         // FIFO underflow indicator (VGA side)
//    assign led[4] = fifo_full;          // FIFO overflow indicator (DDR side)
//    assign led[5] = fifo_rst;           // FIFO being reset/stretched
//    assign led[6] = debug_drain_active; // drain window inside ddr2_fb_ctrl

endmodule