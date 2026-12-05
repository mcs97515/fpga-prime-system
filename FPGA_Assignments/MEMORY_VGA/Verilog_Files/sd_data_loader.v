`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// sd_data_loader.v
//
// Purpose:
//   Collects the first four 32-bit words coming from the SD path (through sd_sync)
//   and exposes them as value0..value3.
//
// Behavior:
//   - Each cpu_lineflag_pulse indicates "cpu_data is a new complete 32-bit word".
//   - On the first 4 pulses, the module latches cpu_data into value0..value3.
//   - After the 4th word is captured, values_ready is asserted and stays high.
//   - Once values_ready=1, additional pulses are ignored (read-once behavior).
//
// Notes:
//   - The SD file content is expected to be static for the run, so we do not
//     support reloading without a reset.
//   - All outputs are registered in clk_cpu domain.
//------------------------------------------------------------------------------

module sd_data_loader (
    // CPU clock / reset
    input  wire        clk_cpu,
    input  wire        resetn,            // active-low reset

    // From sd_sync (clk_cpu domain)
    input  wire [31:0] cpu_data,          // stable data word associated with pulse
    input  wire        cpu_lineflag_pulse,// 1-cycle strobe: new word available

    // Captured values (stable after values_ready asserts)
    output reg  [31:0] value0,
    output reg  [31:0] value1,
    output reg  [31:0] value2,
    output reg  [31:0] value3,
    output reg         values_ready       // stays high after 4 values captured
);

    //--------------------------------------------------------------------------
    // Capture counter
    //
    // count selects which register gets the next incoming word:
    //   0 -> value0, 1 -> value1, 2 -> value2, 3 -> value3
    // After capturing index 3, values_ready is raised.
    //--------------------------------------------------------------------------
    reg [2:0] count;

    // Next-state signals (explicit hold behavior + clean separation)
    reg [2:0]  count_n;
    reg        values_ready_n;
    reg [31:0] value0_n, value1_n, value2_n, value3_n;

    //--------------------------------------------------------------------------
    // Combinational next-state logic
    //
    // Default behavior each cycle:
    //   Hold current register values.
    // Capture behavior:
    //   Only when values_ready=0 and cpu_lineflag_pulse=1.
    //--------------------------------------------------------------------------
    always @* begin
        // Default: hold
        count_n        = count;
        values_ready_n = values_ready;

        value0_n       = value0;
        value1_n       = value1;
        value2_n       = value2;
        value3_n       = value3;

        //-----------------------------------------
        // Accept new SD word only until we're done
        //-----------------------------------------
        if (!values_ready && cpu_lineflag_pulse) begin

            // FSM-like selection: choose which slot to fill
            case (count)
                3'd0: value0_n = cpu_data;
                3'd1: value1_n = cpu_data;
                3'd2: value2_n = cpu_data;
                3'd3: value3_n = cpu_data;
                default: begin
                    // If count ever gets corrupted, restart capture cleanly
                    count_n  = 3'd0;
                    value0_n = cpu_data;
                end
            endcase

            // After the 4th capture, lock the outputs permanently
            if (count == 3'd3) begin
                values_ready_n = 1'b1;
            end else begin
                count_n = count + 3'd1;
            end
        end
    end

    //--------------------------------------------------------------------------
    // Sequential registers (clk_cpu domain)
    //--------------------------------------------------------------------------
    always @(posedge clk_cpu or negedge resetn) begin
        if (!resetn) begin
            // Reset clears captured values and restarts the capture process
            count        <= 3'd0;
            values_ready <= 1'b0;

            value0       <= 32'd0;
            value1       <= 32'd0;
            value2       <= 32'd0;
            value3       <= 32'd0;
        end else begin
            count        <= count_n;
            values_ready <= values_ready_n;

            value0       <= value0_n;
            value1       <= value1_n;
            value2       <= value2_n;
            value3       <= value3_n;
        end
    end

endmodule