`timescale 1ns / 1ps

//-------------------------------------------------------------------------------
// Module: sd_data_loader_tb
// Description:
//   Self-checking testbench for sd_data_loader.v.
//
// What this TB verifies (REAL testing, not "always-pass"):
//   1) Reset behavior: outputs cleared, values_ready=0, count restarts.
//   2) Capture order: on each cpu_lineflag_pulse (while !values_ready),
//      value0..value3 latch cpu_data in order.
//   3) values_ready asserts exactly after the 4th valid pulse and stays HIGH.
//   4) After values_ready=1, additional pulses/data changes do NOT overwrite.
//   5) Randomized stress: random cpu_data, random pulse spacing, random pulses
//      after ready, and random reset insertions.
//
// Notes:
//   - DUT has async active-low reset (negedge resetn).
//   - The TB drives cpu_data and cpu_lineflag_pulse in clk_cpu domain.
//-------------------------------------------------------------------------------

module sd_data_loader_tb;

    //-------------------------------------------------------------------------
    // DUT I/O
    //-------------------------------------------------------------------------
    reg         clk_cpu;
    reg         resetn;

    reg  [31:0] cpu_data;
    reg         cpu_lineflag_pulse;

    wire [31:0] value0;
    wire [31:0] value1;
    wire [31:0] value2;
    wire [31:0] value3;
    wire        values_ready;

    //-------------------------------------------------------------------------
    // Instantiate DUT
    //-------------------------------------------------------------------------
    sd_data_loader dut (
        .clk_cpu            (clk_cpu),
        .resetn             (resetn),
        .cpu_data           (cpu_data),
        .cpu_lineflag_pulse (cpu_lineflag_pulse),
        .value0             (value0),
        .value1             (value1),
        .value2             (value2),
        .value3             (value3),
        .values_ready       (values_ready)
    );

    //-------------------------------------------------------------------------
    // Clock generation
    //-------------------------------------------------------------------------
    localparam integer CLK_CPU_PERIOD_NS = 10; // 100 MHz

    initial clk_cpu = 1'b0;
    always #(CLK_CPU_PERIOD_NS/2) clk_cpu = ~clk_cpu;

    //-------------------------------------------------------------------------
    // Scoreboard / Reference Model State
    //-------------------------------------------------------------------------
    reg [2:0]  exp_count;        // expected internal count: 0..3, then ready
    reg        exp_ready;        // expected values_ready
    reg [31:0] exp_v0, exp_v1, exp_v2, exp_v3;

    integer    errors;
    integer    checks;
    integer    pulses_sent;
    integer    pulses_accepted;  // pulses that should be accepted (!ready)
    integer    pulses_ignored;   // pulses after ready (should not change values)

    //-------------------------------------------------------------------------
    // Task: Apply reset (async low), then release cleanly on clk edge
    //-------------------------------------------------------------------------
    task automatic apply_reset;
        input integer hold_cycles;
        integer k;
        begin
            resetn = 1'b0;
            cpu_lineflag_pulse = 1'b0;
            cpu_data = 32'h0000_0000;

            // Hold reset low for N cycles (still async reset)
            for (k = 0; k < hold_cycles; k = k + 1)
                @(posedge clk_cpu);

            // Release resetn on a clock edge for clean restart
            @(posedge clk_cpu);
            resetn = 1'b1;

            // Small settle
            @(posedge clk_cpu);
        end
    endtask

    //-------------------------------------------------------------------------
    // Task: Drive a single-cycle pulse with a data value (aligned to clk)
    //-------------------------------------------------------------------------
    task automatic send_pulse_with_data;
        input [31:0] data_val;
        begin
            // Drive data first, then pulse for exactly 1 clk
            @(posedge clk_cpu);
            cpu_data <= data_val;
            cpu_lineflag_pulse <= 1'b1;

            @(posedge clk_cpu);
            cpu_lineflag_pulse <= 1'b0;

            // Leave cpu_data as-is unless changed later (mimics stable bus)
        end
    endtask

    //-------------------------------------------------------------------------
    // Reference model + continuous checking (runs on clk_cpu)
    //-------------------------------------------------------------------------
    always @(posedge clk_cpu or negedge resetn) begin
        //--------------------------------------------------------------------------
        // Top of always: model DUT's async reset behavior
        //--------------------------------------------------------------------------
        if (!resetn) begin
            exp_count <= 3'd0;
            exp_ready <= 1'b0;
            exp_v0    <= 32'h0000_0000;
            exp_v1    <= 32'h0000_0000;
            exp_v2    <= 32'h0000_0000;
            exp_v3    <= 32'h0000_0000;
        end else begin
            //--------------------------------------------------------------------------
            // Top of meaningful IF/THEN (matches DUT logic)
            //--------------------------------------------------------------------------
            if (!exp_ready && cpu_lineflag_pulse) begin
                //--------------------------------------------------------------------------
                // Top of CASE (matches DUT capture order)
                //--------------------------------------------------------------------------
                case (exp_count)
                    3'd0: exp_v0 <= cpu_data;
                    3'd1: exp_v1 <= cpu_data;
                    3'd2: exp_v2 <= cpu_data;
                    3'd3: exp_v3 <= cpu_data;
                    default: /* no-op */ exp_v0 <= exp_v0;
                endcase

                if (exp_count == 3'd3)
                    exp_ready <= 1'b1;
                else
                    exp_count <= exp_count + 3'd1;
            end
        end
    end

    //-------------------------------------------------------------------------
    // Check DUT against expected model every clk (self-checking)
    //-------------------------------------------------------------------------
    always @(posedge clk_cpu) begin
        checks <= checks + 1;

        // Only check when not in reset (avoid X comparison confusion)
        if (resetn) begin
            if (values_ready !== exp_ready) begin
                errors <= errors + 1;
                $display("[%0t] ERROR: values_ready mismatch. DUT=%b EXP=%b",
                         $time, values_ready, exp_ready);
                $fatal(1);
            end

            if (value0 !== exp_v0) begin
                errors <= errors + 1;
                $display("[%0t] ERROR: value0 mismatch. DUT=%h EXP=%h",
                         $time, value0, exp_v0);
                $fatal(1);
            end
            if (value1 !== exp_v1) begin
                errors <= errors + 1;
                $display("[%0t] ERROR: value1 mismatch. DUT=%h EXP=%h",
                         $time, value1, exp_v1);
                $fatal(1);
            end
            if (value2 !== exp_v2) begin
                errors <= errors + 1;
                $display("[%0t] ERROR: value2 mismatch. DUT=%h EXP=%h",
                         $time, value2, exp_v2);
                $fatal(1);
            end
            if (value3 !== exp_v3) begin
                errors <= errors + 1;
                $display("[%0t] ERROR: value3 mismatch. DUT=%h EXP=%h",
                         $time, value3, exp_v3);
                $fatal(1);
            end
        end
    end

    //-------------------------------------------------------------------------
    // Main stimulus
    //-------------------------------------------------------------------------
    integer i;
    integer gap_cycles;
    reg [31:0] rand_data;

    initial begin
        // Init
        clk_cpu = 1'b0;
        resetn  = 1'b0;

        cpu_data = 32'h0000_0000;
        cpu_lineflag_pulse = 1'b0;

        exp_count = 0;
        exp_ready = 0;
        exp_v0 = 0; exp_v1 = 0; exp_v2 = 0; exp_v3 = 0;

        errors = 0;
        checks = 0;
        pulses_sent = 0;
        pulses_accepted = 0;
        pulses_ignored = 0;

        // 1) Directed reset test
        apply_reset(3);

        // 2) Directed capture test (known values)
        $display("[%0t] Directed test: capture 4 values in order.", $time);

        send_pulse_with_data(32'hDEAD_BEEF); pulses_sent = pulses_sent+1;
        send_pulse_with_data(32'h1234_5678); pulses_sent = pulses_sent+1;
        send_pulse_with_data(32'h0BAD_C0DE); pulses_sent = pulses_sent+1;
        send_pulse_with_data(32'hFEED_FACE); pulses_sent = pulses_sent+1;
        
        // -------------------------------------------------
         //INTENTIONAL FAIL CASE (for demonstration only)
         //Uncomment to demonstrate testbench catches error
        // -------------------------------------------------
        
         @(posedge clk_cpu);
         if (value2 == 32'h0BAD_C0DE) begin
             $display("[%0t] INTENTIONAL FAIL: corrupting expected value2", $time);
             exp_v2 = 32'hFFFF_FFFF;   // Break the reference model on purpose
         end

        // After 4th pulse, values_ready should be high and stable
        @(posedge clk_cpu);
        if (values_ready !== 1'b1) begin
            $display("[%0t] ERROR: values_ready not high after 4 pulses.", $time);
            $fatal(1);
        end

        // 3) Directed "no overwrite after ready" test
        $display("[%0t] Directed test: extra pulses must NOT overwrite.", $time);

        send_pulse_with_data(32'hAAAA_AAAA); pulses_sent = pulses_sent+1;
        send_pulse_with_data(32'hBBBB_BBBB); pulses_sent = pulses_sent+1;

        // Confirm values unchanged
        @(posedge clk_cpu);
        if (value0 !== 32'hDEAD_BEEF ||
            value1 !== 32'h1234_5678 ||
            value2 !== 32'h0BAD_C0DE ||
            value3 !== 32'hFEED_FACE) begin
            $display("[%0t] ERROR: Values changed after ready (should be frozen).", $time);
            $fatal(1);
        end

        // 4) Randomized stress with occasional resets
        $display("[%0t] Random test: random data/pulses/gaps/resets.", $time);

        for (i = 0; i < 200; i = i + 1) begin
            // Random gap between events
            gap_cycles = ($urandom_range(0, 8));
            repeat (gap_cycles) @(posedge clk_cpu);

            // Occasionally toggle cpu_data without a pulse (should not latch)
            if ($urandom_range(0, 3) == 0) begin
                rand_data = $urandom();
                @(posedge clk_cpu);
                cpu_data <= rand_data;
            end

            // Occasionally assert an async reset (should clear everything)
            if ($urandom_range(0, 49) == 0) begin
                $display("[%0t] Injecting reset during random test.", $time);
                apply_reset($urandom_range(1, 4));
            end else begin
                // Randomly generate a pulse ~50% of the time
                if ($urandom_range(0, 1) == 1) begin
                    rand_data = $urandom();
                    // Track accepted vs ignored at the time of issuing pulse
                    if (!values_ready) pulses_accepted = pulses_accepted + 1;
                    else               pulses_ignored  = pulses_ignored  + 1;

                    send_pulse_with_data(rand_data);
                    pulses_sent = pulses_sent + 1;
                end
            end
        end

        // Let it run a few more cycles to finish checking
        repeat (10) @(posedge clk_cpu);

        // Summary
        $display("------------------------------------------------------------");
        $display("sd_data_loader_tb completed");
        $display("  checks         = %0d", checks);
        $display("  errors         = %0d", errors);
        $display("  pulses_sent    = %0d", pulses_sent);
        $display("  pulses_accepted(before ready) = %0d", pulses_accepted);
        $display("  pulses_ignored(after ready)   = %0d", pulses_ignored);
        $display("  final values_ready = %b", values_ready);
        $display("  final value0 = %h", value0);
        $display("  final value1 = %h", value1);
        $display("  final value2 = %h", value2);
        $display("  final value3 = %h", value3);
        $display("------------------------------------------------------------");

        if (errors == 0)
            $display("PASS: No mismatches detected.");
        else begin
            $display("FAIL: mismatches detected.");
            $fatal(1);
        end

        $finish;
    end

endmodule