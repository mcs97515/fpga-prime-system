// ddr2_fb_ctrl.v
`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// ddr2_fb_ctrl.v
//
// Purpose:
//   DDR2 frame-buffer controller built around the Xilinx MIG user interface.
//   This module does three main jobs in the MIG ui_clk domain:
//
//   1) Initialization / Clear:
//        - Wait for MIG calibration
//        - Clear both frame buffers to 0 (black) using burst writes
//        - Assert 'ready' when memory is usable and buffers are cleared
//
//   2) Video Read Path (front buffer -> FIFO):
//        - On each vsync_in, arm a tear-free read of the *front* buffer
//        - Push DDR read data into an external FIFO (fifo_wr_*)
//        - Read start is delayed until after FIFO reset + drain windows
//
//   3) Renderer Write Path (back buffer writes):
//        - Accept single write requests (wr_req) carrying absolute DDR address
//        - Write 64-bit words into DDR through MIG
//        - wr_ack toggles when a queued write has completed
//
// Buffering model:
//   - Two frame buffers in DDR: FRAME0_BASE and FRAME1_BASE
//   - front_buf selects which buffer is being read for display
//   - back_buf_base tells renderer where to write the next frame
//   - Swap occurs on vsync_pulse after renderer signals frame_done_req
//
// Notes on clocks/resets:
//   - MIG generates ui_clk_i and ui_clk_sync_rst (reset for ui_clk domain).
//   - All DDR transactions and frame-buffer control run in ui_clk_i domain.
//------------------------------------------------------------------------------

module ddr2_fb_ctrl (

    // DDR2 reference clock / reset into MIG
    input  wire        clk_mem,
    input  wire        sys_rst_n,

    // DDR2 physical interface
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

    // MIG user clock + reset (exported)
    output wire        ui_clk,
    output wire        ui_rst,
    output reg         ready,

    // Read FIFO write interface (ui_clk domain)
    output reg  [63:0] fifo_wr_data,
    output reg         fifo_wr_en,
    input  wire        fifo_full,
    output reg         fifo_rst,

    // Video timing input (async to ui_clk; synchronized inside)
    input  wire        vsync_in,

    // Renderer write request (async to ui_clk; synchronized inside)
    input  wire [26:0] wr_addr,
    input  wire [63:0] wr_data,
    input  wire        wr_req,
    output reg         wr_ack,

    // Frame done handshake (async to ui_clk; synchronized inside)
    input  wire        frame_done_req,
    output reg         frame_done_ack,
    output reg  [26:0] back_buf_base,

    // Debug / visibility
    output wire        debug_drain_active,

    // ready_toggle: flips once when ready first rises (ui_clk domain)
    output reg         ready_toggle,

    output wire        calib_done,
    output wire        debug_rd_active,
    output wire [3:0]  debug_state,
    output wire        debug_vsync_seen,
    output wire        debug_front_buf,
    output wire        debug_wr_pending,
    output wire        debug_app_wdf_rdy,
    output wire        debug_app_rdy
);

    //--------------------------------------------------------------------------
    // Frame layout constants
    //
    // FRAME_WORDS: number of 64-bit words per full frame
    // ADDR_STEP  : byte address increment per 64-bit word (8 bytes)
    //
    // FRAME0_BASE/FRAME1_BASE:
    //   Base DDR addresses of the two buffers (byte-addressed for MIG app_addr)
    //--------------------------------------------------------------------------
    localparam FRAME_WORDS  = 19200;
    localparam ADDR_STEP    = 27'd8;
    localparam FRAME0_BASE  = 27'd0;
    localparam FRAME1_BASE  = 27'd153600;
    localparam TOTAL_CLEAR  = FRAME_WORDS * 2;  // clear both buffers

    // Read-start compensation:
    //   The design intentionally skips the first 8 words (128 pixels worth) to
    //   account for downstream pipeline alignment.
    localparam RD_OFFSET    = 27'd64;   // 8 words * 8 bytes/word
    localparam RD_CNT_START = 15'd8;    // start count at "already read 8 words"

    // MIG command encodings
    localparam CMD_WRITE = 3'b000;
    localparam CMD_READ  = 3'b001;

    //--------------------------------------------------------------------------
    // Main control FSM states (ui_clk domain)
    //
    // INIT/CLEAR sequence:
    //   S_INIT -> S_CLEAR_CMD -> S_CLEAR_D0 -> S_CLEAR_D1 -> S_CLEAR_NEXT ...
    //
    // Normal operation:
    //   S_IDLE <-> (S_RD_CMD -> S_RD_WAIT) and (S_WR_CMD -> S_WR_D0 -> S_WR_D1 -> S_WR_NEXT)
    //--------------------------------------------------------------------------
    localparam S_INIT       = 4'd0;
    localparam S_CLEAR_CMD  = 4'd1;
    localparam S_CLEAR_D0   = 4'd2;
    localparam S_CLEAR_D1   = 4'd3;
    localparam S_CLEAR_NEXT = 4'd4;
    localparam S_IDLE       = 4'd5;
    localparam S_RD_CMD     = 4'd6;
    localparam S_RD_WAIT    = 4'd7;
    localparam S_WR_CMD     = 4'd8;
    localparam S_WR_D0      = 4'd9;
    localparam S_WR_D1      = 4'd10;
    localparam S_WR_NEXT    = 4'd11;

    //--------------------------------------------------------------------------
    // MIG user interface signals (ui_clk domain)
    //--------------------------------------------------------------------------
    wire ui_clk_i;
    wire ui_clk_sync_rst;
    wire init_calib_complete;

    reg  [26:0] app_addr;
    reg  [2:0]  app_cmd;
    reg         app_en;

    reg  [63:0] app_wdf_data;
    reg         app_wdf_end;
    reg  [7:0]  app_wdf_mask;
    reg         app_wdf_wren;

    wire [63:0] app_rd_data;
    wire        app_rd_data_end;
    wire        app_rd_data_valid;
    wire        app_rdy;
    wire        app_wdf_rdy;

    // Export MIG clock/reset and debug taps
    assign ui_clk            = ui_clk_i;
    assign ui_rst            = ui_clk_sync_rst;
    assign calib_done        = init_calib_complete;
    assign debug_app_wdf_rdy = app_wdf_rdy;
    assign debug_app_rdy     = app_rdy;

    //--------------------------------------------------------------------------
    // FIFO reset / drain controls
    //
    // fifo_rst_cnt:
    //   Stretches fifo_rst high for a fixed number of ui_clk cycles.
    //
    // drain_cnt:
    //   Temporary window where read data is ignored (prevents stale data from
    //   leaking into a freshly reset FIFO).
    //--------------------------------------------------------------------------
    reg [4:0] fifo_rst_cnt;
    reg [7:0] drain_cnt;

    assign debug_drain_active = (drain_cnt != 0);

    //--------------------------------------------------------------------------
    // MIG instance
    //--------------------------------------------------------------------------
    mig mig_inst (
        .ddr2_dq              (ddr2_dq),
        .ddr2_dqs_n           (ddr2_dqs_n),
        .ddr2_dqs_p           (ddr2_dqs_p),
        .ddr2_addr            (ddr2_addr),
        .ddr2_ba              (ddr2_ba),
        .ddr2_ras_n           (ddr2_ras_n),
        .ddr2_cas_n           (ddr2_cas_n),
        .ddr2_we_n            (ddr2_we_n),
        .ddr2_ck_p            (ddr2_ck_p),
        .ddr2_ck_n            (ddr2_ck_n),
        .ddr2_cke             (ddr2_cke),
        .ddr2_cs_n            (ddr2_cs_n),
        .ddr2_dm              (ddr2_dm),
        .ddr2_odt             (ddr2_odt),
        .sys_clk_i            (clk_mem),
        .sys_rst              (sys_rst_n),

        // Application interface
        .app_addr             (app_addr),
        .app_cmd              (app_cmd),
        .app_en               (app_en),
        .app_wdf_data         (app_wdf_data),
        .app_wdf_end          (app_wdf_end),
        .app_wdf_mask         (app_wdf_mask),
        .app_wdf_wren         (app_wdf_wren),
        .app_rd_data          (app_rd_data),
        .app_rd_data_end      (app_rd_data_end),
        .app_rd_data_valid    (app_rd_data_valid),
        .app_rdy              (app_rdy),
        .app_wdf_rdy          (app_wdf_rdy),

        // UI clock/reset
        .ui_clk               (ui_clk_i),
        .ui_clk_sync_rst      (ui_clk_sync_rst),
        .init_calib_complete  (init_calib_complete),

        // Not used in this design
        .app_sr_req           (1'b0),
        .app_ref_req          (1'b0),
        .app_zq_req           (1'b0)
    );

    //--------------------------------------------------------------------------
    // VSYNC synchronizer (into ui_clk domain)
    //
    // vsync_pulse:
    //   1 ui_clk cycle pulse when vsync_in falls (high->low transition).
    //--------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg vs1, vs2;
    reg vs_prev;

    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst) begin
            vs1 <= 1'b1;
            vs2 <= 1'b1;
            vs_prev <= 1'b1;
        end else begin
            vs1 <= vsync_in;
            vs2 <= vs1;
            vs_prev <= vs2;
        end
    end

    wire vsync_pulse = vs_prev & ~vs2;

    // Stretch vsync_seen for debug visibility (so it doesn't disappear instantly)
    reg [23:0] vs_stretch;
    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst)           vs_stretch <= 24'd0;
        else if (vsync_pulse)          vs_stretch <= 24'hFFFFFF;
        else if (vs_stretch != 0)      vs_stretch <= vs_stretch - 24'd1;
        else                           vs_stretch <= vs_stretch;
    end

    assign debug_vsync_seen = (vs_stretch != 0);

    //--------------------------------------------------------------------------
    // Front/back buffer selection
    //
    // front_buf=0 -> front is FRAME0, back is FRAME1
    // front_buf=1 -> front is FRAME1, back is FRAME0
    //--------------------------------------------------------------------------
    reg front_buf;
    assign debug_front_buf = front_buf;

    wire [26:0] front_base  = front_buf ? FRAME1_BASE : FRAME0_BASE;
    wire [26:0] back_base_i = front_buf ? FRAME0_BASE : FRAME1_BASE;

    //--------------------------------------------------------------------------
    // frame_done_req synchronizer + pulse detect (into ui_clk domain)
    //
    // fd_pulse:
    //   toggling change on frame_done_req after 2-flop sync.
    //--------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg fd_sync1, fd_sync2;
    reg fd_prev;

    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst) begin
            fd_sync1 <= 1'b0;
            fd_sync2 <= 1'b0;
            fd_prev  <= 1'b0;
        end else begin
            fd_sync1 <= frame_done_req;
            fd_sync2 <= fd_sync1;
            fd_prev  <= fd_sync2;
        end
    end

    wire fd_pulse = fd_sync2 ^ fd_prev;

    //--------------------------------------------------------------------------
    // Buffer swap handshake (tear-free)
    //
    // frame_done_pending:
    //   Arms a swap request once renderer says frame is done.
    //
    // Swap rule:
    //   Only swap on vsync_pulse AND ready AND frame_done_pending.
    //
    // ready_toggle:
    //   One-time pulse (toggle) when ready first rises. Used as a "kick" for
    //   frame renderer so it starts writing without needing an initial swap.
    //--------------------------------------------------------------------------
    reg frame_done_pending;
    reg ready_prev;

    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst) begin
            frame_done_pending <= 1'b0;
            front_buf          <= 1'b0;
            frame_done_ack     <= 1'b0;
            back_buf_base      <= FRAME1_BASE;  // back=Frame1 initially
            ready_toggle       <= 1'b0;
            ready_prev         <= 1'b0;
        end else begin
            // Detect first rising edge of ready and create a one-shot toggle
            ready_prev <= ready;
            if (ready & ~ready_prev)
                ready_toggle <= ~ready_toggle;

            // Renderer signals that it has finished building a frame
            if (fd_pulse)
                frame_done_pending <= 1'b1;

            // Tear-free swap: only at VSYNC and only if a frame is pending
            if (vsync_pulse && ready && frame_done_pending) begin
                front_buf          <= ~front_buf;
                frame_done_pending <= 1'b0;
                frame_done_ack     <= ~frame_done_ack;

                // After swap, back becomes the old front
                back_buf_base      <= front_buf ? FRAME1_BASE : FRAME0_BASE;
            end
        end
    end

    //--------------------------------------------------------------------------
    // wr_req synchronizer + pulse detect (into ui_clk domain)
    //
    // wr_req_pulse:
    //   toggling change on wr_req after 2-flop sync.
    //--------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg wr_req_sync1, wr_req_sync2;
    reg wr_req_prev;

    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst) begin
            wr_req_sync1 <= 1'b0;
            wr_req_sync2 <= 1'b0;
            wr_req_prev  <= 1'b0;
        end else begin
            wr_req_sync1 <= wr_req;
            wr_req_sync2 <= wr_req_sync1;
            wr_req_prev  <= wr_req_sync2;
        end
    end

    wire wr_req_pulse = wr_req_sync2 ^ wr_req_prev;

    //--------------------------------------------------------------------------
    // Write request latching
    //
    // wr_pending:
    //   Holds one queued write request until the main FSM completes the write.
    // wr_ack:
    //   Toggles when the write is fully accepted and completed by the FSM.
    //--------------------------------------------------------------------------
    reg [26:0] wr_addr_lat;
    reg [63:0] wr_data_lat;
    reg        wr_pending;

    assign debug_wr_pending = wr_pending;

    // state is declared below and used here as the completion indicator
    reg [3:0]  state;

    always @(posedge ui_clk_i or posedge ui_clk_sync_rst) begin
        if (ui_clk_sync_rst) begin
            wr_addr_lat <= 27'd0;
            wr_data_lat <= 64'd0;
            wr_pending  <= 1'b0;
            wr_ack      <= 1'b0;
        end else begin
            // Latch a new write request only if we aren't already holding one
            if (wr_req_pulse && !wr_pending) begin
                // Renderer provides absolute DDR address
                wr_addr_lat <= wr_addr;
                wr_data_lat <= wr_data;
                wr_pending  <= 1'b1;
            end
            // Clear pending after the FSM finishes the write and reaches S_WR_NEXT
            else if (wr_pending && (state == S_WR_NEXT)) begin
                wr_pending <= 1'b0;
                wr_ack     <= ~wr_ack;
            end
        end
    end

    //--------------------------------------------------------------------------
    // Read control registers (ui_clk domain)
    //
    // rd_addr/rd_count:
    //   Track where we are in the current front-buffer read scan.
    //
    // rd_active:
    //   When 1, the FSM is allowed to issue READ commands until the frame ends.
    //
    // rd_in_flight:
    //   Indicates a DDR read command has been accepted and we're waiting for
    //   app_rd_data_end to mark completion.
    //--------------------------------------------------------------------------
    reg [26:0] rd_addr;
    reg [14:0] rd_count;
    reg        rd_active;
    reg        rd_in_flight;

    // Clear engine counters
    reg [26:0] clear_addr;
    reg [15:0] clear_count;

    // Read-start arm (delays actual reads until FIFO has been reset/drained)
    reg rd_start_pending;

    assign debug_rd_active = rd_active;
    assign debug_state     = state;

    //--------------------------------------------------------------------------
    // Main FSM next-state signals (explicit "hold" defaults)
    //--------------------------------------------------------------------------
    reg [3:0]  state_n;
    reg        ready_n;

    reg [26:0] app_addr_n;
    reg [2:0]  app_cmd_n;
    reg        app_en_n;

    reg [63:0] app_wdf_data_n;
    reg        app_wdf_end_n;
    reg [7:0]  app_wdf_mask_n;
    reg        app_wdf_wren_n;

    reg        fifo_wr_en_n;
    reg [63:0] fifo_wr_data_n;

    reg        fifo_rst_n;
    reg [4:0]  fifo_rst_cnt_n;
    reg [7:0]  drain_cnt_n;

    reg [26:0] rd_addr_n;
    reg [14:0] rd_count_n;
    reg        rd_active_n;
    reg        rd_in_flight_n;
    reg        rd_start_pending_n;

    reg [26:0] clear_addr_n;
    reg [15:0] clear_count_n;

    //--------------------------------------------------------------------------
    // Combinational next-state logic (ui_clk domain)
    //
    // Structure:
    //   - Default: hold current values
    //   - Generate fifo_wr_en as a one-cycle pulse when read data is accepted
    //   - VSYNC event arms a new front-buffer read (with FIFO reset/drain)
    //   - FSM drives MIG command/data handshakes
    //--------------------------------------------------------------------------
    always @* begin
        // Default: hold everything
        state_n = state;
        ready_n = ready;

        app_addr_n     = app_addr;
        app_cmd_n      = app_cmd;
        app_en_n       = app_en;

        app_wdf_data_n = app_wdf_data;
        app_wdf_end_n  = app_wdf_end;
        app_wdf_mask_n = app_wdf_mask;
        app_wdf_wren_n = app_wdf_wren;

        fifo_wr_en_n   = 1'b0;              // pulse only
        fifo_wr_data_n = fifo_wr_data;

        fifo_rst_n     = fifo_rst;
        fifo_rst_cnt_n = fifo_rst_cnt;
        drain_cnt_n    = drain_cnt;

        rd_addr_n          = rd_addr;
        rd_count_n         = rd_count;
        rd_active_n        = rd_active;
        rd_in_flight_n     = rd_in_flight;
        rd_start_pending_n = rd_start_pending;

        clear_addr_n   = clear_addr;
        clear_count_n  = clear_count;

        //--------------------------------------------------------------------------
        // Accept incoming DDR read data into FIFO
        //
        // Rule:
        //   Only write when FIFO is not being reset and drain window is over.
        //--------------------------------------------------------------------------
        if (app_rd_data_valid) begin
            if ((fifo_rst_cnt == 0) && (drain_cnt == 0)) begin
                fifo_wr_data_n = app_rd_data;
                fifo_wr_en_n   = 1'b1;
            end

            // End-of-read burst marks that the command is fully completed
            if (app_rd_data_end)
                rd_in_flight_n = 1'b0;
        end

        //--------------------------------------------------------------------------
        // VSYNC-triggered read cycle setup
        //
        // On each vsync, reset FIFO/drain old data, then start reading the front
        // buffer after the delay windows expire.
        //--------------------------------------------------------------------------
        if (vsync_pulse && ready) begin
            rd_addr_n          = front_base + RD_OFFSET;
            rd_count_n         = RD_CNT_START;

            rd_active_n        = 1'b0;        // start later, after FIFO cleanup
            rd_start_pending_n = 1'b1;

            fifo_rst_cnt_n     = 5'd20;       // FIFO reset stretch
            drain_cnt_n        = 8'd80;       // ignore incoming read data for a while
        end

        // Drain window countdown
        if (drain_cnt != 0)
            drain_cnt_n = drain_cnt - 8'd1;

        // FIFO reset stretcher
        if (fifo_rst_cnt != 0) begin
            fifo_rst_cnt_n = fifo_rst_cnt - 5'd1;
            fifo_rst_n     = 1'b1;
        end else begin
            fifo_rst_n     = 1'b0;
        end

        // Delayed read start (only after FIFO is stable and drain window ends)
        if (rd_start_pending && (fifo_rst_cnt == 5'd0) && (drain_cnt == 0)) begin
            rd_active_n        = 1'b1;
            rd_start_pending_n = 1'b0;
        end

        //--------------------------------------------------------------------------
        // Main control FSM (MIG command/data handshakes)
        //
        // This FSM arbitrates between:
        //   - Clear writes (during startup)
        //   - Reads to feed FIFO (when rd_active=1)
        //   - Writes from renderer (when wr_pending=1)
        //--------------------------------------------------------------------------
        case (state)

            //==============================================================
            // S_INIT: wait for MIG calibration, then start clearing DDR
            //==============================================================
            S_INIT: begin
                if (init_calib_complete) begin
                    app_addr_n   = 27'd0;
                    clear_addr_n = 27'd0;
                    app_cmd_n    = CMD_WRITE;
                    app_en_n     = 1'b1;
                    state_n      = S_CLEAR_CMD;
                end
            end

            //==============================================================
            // S_CLEAR_CMD: issue write command and wait for app_rdy
            //==============================================================
            S_CLEAR_CMD: begin
                if (app_rdy) begin
                    app_en_n <= 1'b0;
                    state_n  <= S_CLEAR_D0;
                end
            end

            //==============================================================
            // S_CLEAR_D0: first half of write data handshake
            //==============================================================
            S_CLEAR_D0: begin
                if (app_wdf_rdy) begin
                    app_wdf_data_n <= 64'h0;
                    app_wdf_mask_n <= 8'h00;
                    app_wdf_wren_n <= 1'b1;
                    app_wdf_end_n  <= 1'b0;
                    state_n        <= S_CLEAR_D1;
                end
            end

            //==============================================================
            // S_CLEAR_D1: finalize write beat, update clear counters
            //==============================================================
            S_CLEAR_D1: begin
                app_wdf_data_n <= 64'h0;
                app_wdf_mask_n <= 8'h00;
                app_wdf_wren_n <= 1'b1;
                app_wdf_end_n  <= 1'b1;

                clear_count_n  <= clear_count + 16'd1;
                clear_addr_n   <= clear_addr + ADDR_STEP;

                state_n        <= S_CLEAR_NEXT;
            end

            //==============================================================
            // S_CLEAR_NEXT: stop wdf_wren and either finish or queue next write
            //==============================================================
            S_CLEAR_NEXT: begin
                app_wdf_wren_n <= 1'b0;

                if (clear_count == TOTAL_CLEAR) begin
                    ready_n <= 1'b1;
                    state_n <= S_IDLE;
                end else begin
                    app_addr_n <= clear_addr;
                    app_cmd_n  <= CMD_WRITE;
                    app_en_n   <= 1'b1;
                    state_n    <= S_CLEAR_CMD;
                end
            end

            //==============================================================
            // S_IDLE: choose next action (reads have priority over writes)
            //==============================================================
            S_IDLE: begin
                // Read path: feed FIFO as long as we are active and there is space
                if (rd_active && !fifo_full && !rd_in_flight) begin
                    app_addr_n <= rd_addr;
                    app_cmd_n  <= CMD_READ;
                    app_en_n   <= 1'b1;
                    state_n    <= S_RD_CMD;
                end
                // Write path: service renderer write if one is pending
                else if (wr_pending) begin
                    app_addr_n <= wr_addr_lat;
                    app_cmd_n  <= CMD_WRITE;
                    app_en_n   <= 1'b1;
                    state_n    <= S_WR_CMD;
                end
            end

            //==============================================================
            // S_RD_CMD: wait for app_rdy to accept the READ command
            //==============================================================
            S_RD_CMD: begin
                if (app_rdy) begin
                    app_en_n       <= 1'b0;
                    rd_in_flight_n <= 1'b1;

                    // Advance read address and word count
                    rd_addr_n      <= rd_addr + ADDR_STEP;
                    rd_count_n     <= rd_count + 15'd1;

                    // Stop after the last word of the frame
                    if (rd_count == FRAME_WORDS - 1)
                        rd_active_n <= 1'b0;

                    state_n <= S_RD_WAIT;
                end
            end

            //==============================================================
            // S_RD_WAIT: wait until the read burst returns data_end
            //==============================================================
            S_RD_WAIT: begin
                if (!rd_in_flight)
                    state_n <= S_IDLE;
            end

            //==============================================================
            // S_WR_CMD: wait for app_rdy to accept the WRITE command
            //==============================================================
            S_WR_CMD: begin
                if (app_rdy) begin
                    app_en_n <= 1'b0;
                    state_n  <= S_WR_D0;
                end
            end

            //==============================================================
            // S_WR_D0: first half of write data handshake
            //==============================================================
            S_WR_D0: begin
                if (app_wdf_rdy) begin
                    app_wdf_data_n <= wr_data_lat;
                    app_wdf_mask_n <= 8'h00;
                    app_wdf_wren_n <= 1'b1;
                    app_wdf_end_n  <= 1'b0;
                    state_n        <= S_WR_D1;
                end
            end

            //==============================================================
            // S_WR_D1: finalize write beat
            //==============================================================
            S_WR_D1: begin
                app_wdf_data_n <= wr_data_lat;
                app_wdf_mask_n <= 8'h00;
                app_wdf_wren_n <= 1'b1;
                app_wdf_end_n  <= 1'b1;
                state_n        <= S_WR_NEXT;
            end

            //==============================================================
            // S_WR_NEXT: deassert wdf_wren and return to idle
            //==============================================================
            S_WR_NEXT: begin
                app_wdf_wren_n <= 1'b0;
                state_n        <= S_IDLE;
            end

            default: begin
                state_n <= S_INIT;
            end

        endcase
    end

    //--------------------------------------------------------------------------
    // Sequential state update (ui_clk domain)
    //
    // ui_clk_sync_rst is treated as the reset source for this clock domain.
    //--------------------------------------------------------------------------
    always @(posedge ui_clk_i) begin
        if (ui_clk_sync_rst) begin
            // Core state
            state        <= S_INIT;
            ready        <= 1'b0;

            // Read path control
            rd_active    <= 1'b0;
            rd_in_flight <= 1'b0;

            // FIFO interface
            fifo_wr_en   <= 1'b0;
            fifo_wr_data <= 64'd0;

            fifo_rst     <= 1'b0;
            fifo_rst_cnt <= 5'd0;
            drain_cnt    <= 8'd0;

            // MIG command/data strobes
            app_en       <= 1'b0;
            app_wdf_wren <= 1'b0;

            // Clear counters
            clear_addr   <= 27'd0;
            clear_count  <= 16'd0;

            // Read scan counters
            rd_addr          <= 27'd0;
            rd_count         <= 15'd0;
            rd_start_pending <= 1'b0;

            // (Other MIG fields reset to known values)
            app_addr     <= 27'd0;
            app_cmd      <= CMD_WRITE;
            app_wdf_data <= 64'd0;
            app_wdf_end  <= 1'b0;
            app_wdf_mask <= 8'h00;
        end else begin
            // FSM / top-level control
            state <= state_n;
            ready <= ready_n;

            // MIG interface
            app_addr     <= app_addr_n;
            app_cmd      <= app_cmd_n;
            app_en       <= app_en_n;

            app_wdf_data <= app_wdf_data_n;
            app_wdf_end  <= app_wdf_end_n;
            app_wdf_mask <= app_wdf_mask_n;
            app_wdf_wren <= app_wdf_wren_n;

            // FIFO write pulse + data
            fifo_wr_en   <= fifo_wr_en_n;
            fifo_wr_data <= fifo_wr_data_n;

            // FIFO reset / drain bookkeeping
            fifo_rst     <= fifo_rst_n;
            fifo_rst_cnt <= fifo_rst_cnt_n;
            drain_cnt    <= drain_cnt_n;

            // Read scan bookkeeping
            rd_addr          <= rd_addr_n;
            rd_count         <= rd_count_n;
            rd_active        <= rd_active_n;
            rd_in_flight     <= rd_in_flight_n;
            rd_start_pending <= rd_start_pending_n;

            // Clear bookkeeping
            clear_addr   <= clear_addr_n;
            clear_count  <= clear_count_n;
        end
    end

endmodule