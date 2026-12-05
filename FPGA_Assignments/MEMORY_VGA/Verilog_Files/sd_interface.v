`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// sd_interface.v
//
// Purpose:
//   Wrapper around fpga_top SD/FS logic that:
//     1) Exposes SD physical pins (sdclk/sdcmd/sddat* and power enable)
//     2) Mirrors fpga_top LEDs to top-level LEDs
//     3) Watches filesystem_state to raise sd_finish when parsing is done
//     4) Converts outgoing ASCII hex characters (outbyte) into a 32-bit word
//        and toggles lineflag exactly when a full word has been latched.
//
// Data capture convention:
//   - fpga_top asserts outen when outbyte is valid.
//   - We collect 8 hex nibbles (32 bits). On the 8th nibble, we atomically
//     update 'data' and toggle 'lineflag' in the same clock edge.
//------------------------------------------------------------------------------

module sd_interface (
    // SD clock / reset
    input  wire        clk_sd,
    input  wire        resetn,          // active-low reset

    // SD physical interface
    output wire        sdcard_pwr_n,
    output wire        sdclk,
    inout  wire        sdcmd,
    input  wire        sddat0,
    output wire        sddat1, sddat2, sddat3,

    // Debug / status outputs
    output wire [15:0] led,
    output reg  [31:0] data,            // latched 32-bit word from 8 ASCII hex chars
    output reg         sd_finish,        // asserted when filesystem_state hits terminal value
    output wire        lineflag          // toggles each time 'data' is updated
);

    //--------------------------------------------------------------------------
    // fpga_top wiring
    //--------------------------------------------------------------------------
    wire sd_run = resetn;               // fpga_top uses active-low reset named resetn
    wire [7:0]  outbyte;                // outgoing byte (ASCII hex + separators)
    wire [15:0] ledout;
    wire [2:0]  filesystem_state;       // internal state machine from fpga_top
    wire        outen;                  // qualifies outbyte as valid

    assign led = ledout;

    fpga_top u_fpga_top (
        .clk              (clk_sd),
        .resetn           (sd_run),
        .sdcard_pwr_n     (sdcard_pwr_n),
        .sdclk            (sdclk),
        .sdcmd            (sdcmd),
        .sddat0           (sddat0),
        .sddat1           (sddat1),
        .sddat2           (sddat2),
        .sddat3           (sddat3),
        .ledout           (ledout),
        .outen            (outen),
        .outbyte          (outbyte),
        .filesystem_state (filesystem_state)
    );

    //--------------------------------------------------------------------------
    // sd_finish generation
    //
    // Meaning:
    //   sd_finish goes high when fpga_top reaches the "done" filesystem state.
    //--------------------------------------------------------------------------
    reg sd_finish_n;

    //--------------------------------------------------------------------------
    // lineflag (toggles once per completed 32-bit word)
    //--------------------------------------------------------------------------
    reg lineflag_toggle, lineflag_toggle_n;
    assign lineflag = lineflag_toggle;

    //--------------------------------------------------------------------------
    // ASCII -> nibble conversion
    //
    // Assumes fpga_top emits lowercase hex ('0'..'9','a'..'f').
    // For characters <= '9' (57), subtract '0' (48).
    // For characters >= 'a' (97), subtract 87 to map 'a'->10.
    //--------------------------------------------------------------------------
    wire [3:0] nibble = (outbyte > 8'd60) ? (outbyte - 8'd87) : (outbyte - 8'd48);

    //--------------------------------------------------------------------------
    // Hex-word capture FSM
    //
    // The FSM consumes bytes only when outen=1.
    // Sequence:
    //   FIRST..SEVENTH  : store first 7 nibbles into data_build
    //   EIGHTH          : latch full 32-bit data and toggle lineflag
    //   NINTH,TENTH     : consume separator/newline/next char (two cycles)
    //   then repeat
    //--------------------------------------------------------------------------
    localparam [3:0]
        FIRST   = 4'd0,  SECOND  = 4'd1,  THIRD   = 4'd2,
        FOURTH  = 4'd3,  FIFTH   = 4'd4,  SIXTH   = 4'd5,
        SEVENTH = 4'd6,  EIGHTH  = 4'd7,  NINTH   = 4'd8,
        TENTH   = 4'd9;

    reg  [3:0]  sdstate, sdstate_n;
    reg  [27:0] data_build, data_build_n;  // holds first 7 nibbles
    reg  [31:0] data_n;

    //--------------------------------------------------------------------------
    // Combinational next-state logic
    //
    // Default behavior each cycle:
    //   Hold current register values.
    // When outen=1:
    //   Advance FSM and capture nibble(s) as needed.
    //--------------------------------------------------------------------------
    always @* begin
        // Default: hold values
        sd_finish_n       = sd_finish;
        lineflag_toggle_n = lineflag_toggle;

        sdstate_n     = sdstate;
        data_build_n  = data_build;
        data_n        = data;

        // sd_finish is purely a function of filesystem_state
        sd_finish_n = (filesystem_state == 3'd6);

        //-----------------------------
        // Only consume bytes when valid
        //-----------------------------
        if (outen) begin
            // FSM: collect 8 nibbles, then skip two bytes, then repeat
            case (sdstate)

                // First 7 nibbles are buffered in data_build
                FIRST: begin
                    data_build_n[27:24] = nibble;
                    sdstate_n           = SECOND;
                end

                SECOND: begin
                    data_build_n[23:20] = nibble;
                    sdstate_n           = THIRD;
                end

                THIRD: begin
                    data_build_n[19:16] = nibble;
                    sdstate_n           = FOURTH;
                end

                FOURTH: begin
                    data_build_n[15:12] = nibble;
                    sdstate_n           = FIFTH;
                end

                FIFTH: begin
                    data_build_n[11:8]  = nibble;
                    sdstate_n           = SIXTH;
                end

                SIXTH: begin
                    data_build_n[7:4]   = nibble;
                    sdstate_n           = SEVENTH;
                end

                SEVENTH: begin
                    data_build_n[3:0]   = nibble;
                    sdstate_n           = EIGHTH;
                end

                // 8th nibble completes the word: latch and flag in same cycle
                EIGHTH: begin
                    // Atomically latch the full 32-bit value and toggle lineflag
                    data_n              = {data_build, nibble};
                    lineflag_toggle_n   = ~lineflag_toggle;
                    sdstate_n           = NINTH;
                end

                // Consume separator/newline/next byte (two bytes total)
                NINTH: begin
                    sdstate_n = TENTH;
                end

                TENTH: begin
                    sdstate_n = FIRST;
                end

                // Safety: return to known state if corrupted
                default: begin
                    sdstate_n = FIRST;
                end

            endcase
        end
        else begin
            // outen=0: no valid byte this cycle, hold state and data
            sdstate_n    = sdstate;
            data_build_n = data_build;
            data_n       = data;
        end
    end

    //--------------------------------------------------------------------------
    // Sequential registers (clk_sd domain)
    //--------------------------------------------------------------------------
    always @(posedge clk_sd or negedge resetn) begin
        if (!resetn) begin
            // Reset: clear status and restart FSM
            sd_finish       <= 1'b0;
            sdstate         <= FIRST;
            data_build      <= 28'h0;
            data            <= 32'h0;
            lineflag_toggle <= 1'b0;
        end else begin
            sd_finish       <= sd_finish_n;

            sdstate         <= sdstate_n;
            data_build      <= data_build_n;
            data            <= data_n;
            lineflag_toggle <= lineflag_toggle_n;
        end
    end

endmodule