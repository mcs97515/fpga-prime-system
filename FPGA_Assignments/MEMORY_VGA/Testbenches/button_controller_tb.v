`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// Module: button_controller_tb
// Description:
//   Self-checking testbench for button_controller.v (uses REAL debounce.v).
//
// What this TB verifies (not an "always-pass" TB):
//   1) Reset behavior: all outputs return to defaults.
//   2) BTNU:
//        - First debounced rising edge enables display_en
//        - Subsequent debounced rising edges toggle highlight_13
//   3) BTND toggles highlight_24 on each debounced rising edge.
//   4) BTNL toggles double_size on each debounced rising edge.
//   5) BTNR sequence per RTL:
//        - If sprite_mode != 0: next press returns sprite_mode to 0
//        - If sprite_mode == 0: enter pingpong(1) then next time enter wrap(2)
//        - next_motion flips ONLY when ENTERING motion (from 0 -> 1 or 2)
//   6) BTNC priority: on c_rise, everything resets even if other rises occur.
//   7) Stress: multiple presses with different spacing.
//
// Intentional FAIL case (for report evidence):
//   - This TB can deliberately CORRUPT the DUT output register using "force"
//     for one cycle so the scoreboard detects a real mismatch.
//     This is NOT an if-statement "exit"; it is intentionally breaking the
//     DUT's state/data to prove the TB catches errors.
//
// Notes:
//   - DUT instantiates debounce.v with default COUNTER_MAX=1_000_000.
//     Therefore a "real" press must hold the raw button long enough
//     (about 10ms at 100MHz) to be accepted by debounce.



//------------------------------------------------------------------------------
// Testbench
//------------------------------------------------------------------------------
module button_controller_tb;

  //----------------------------------------------------------------------------
  // Clock / Reset
  //----------------------------------------------------------------------------
  reg clk    = 1'b0;
  reg resetn = 1'b0;

  localparam integer CLK_PERIOD_NS = 10; // 100 MHz
  always #(CLK_PERIOD_NS/2) clk = ~clk;

  //----------------------------------------------------------------------------
  // Raw button inputs (async in real life; we drive them in sim)
  //----------------------------------------------------------------------------
  reg BTNC, BTNU, BTND, BTNL, BTNR;

  //----------------------------------------------------------------------------
  // DUT outputs
  //----------------------------------------------------------------------------
  wire        display_en;
  wire        highlight_13;
  wire        highlight_24;
  wire        double_size;
  wire [1:0]  sprite_mode;
  wire [4:0]  dbg_btn;

  //----------------------------------------------------------------------------
  // Instantiate DUT
  //----------------------------------------------------------------------------
  button_controller dut (
    .clk          (clk),
    .resetn       (resetn),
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

  //----------------------------------------------------------------------------
  // Scoreboard / expected model state
  //----------------------------------------------------------------------------
  reg        exp_display_en;
  reg        exp_highlight_13;
  reg        exp_highlight_24;
  reg        exp_double_size;
  reg [1:0]  exp_sprite_mode;
  reg        exp_next_motion;

  integer checks;
  integer errors;

  //----------------------------------------------------------------------------
  // Intentional fail control:
  //   0 = normal PASS run
  //   1 = intentionally corrupt DUT for 1 cycle so TB FAILs
  //----------------------------------------------------------------------------
  localparam integer FORCE_FAIL = 1;

  //----------------------------------------------------------------------------
  // Debounce timing helpers
  //----------------------------------------------------------------------------
  // Real debounce.v default parameter:
  //   COUNTER_MAX = 1_000_000 (10ms at 100MHz)
  //
  // The debounce has a 2-FF synchronizer, then counter acceptance.
  // We hold the raw button high long enough to guarantee acceptance.
  localparam integer DEB_COUNT_MAX  = 1_000_000;
  localparam integer PRESS_HOLD_CLKS = DEB_COUNT_MAX + 20; // margin
  localparam integer RELEASE_HOLD_CLKS = 50;               // settle low

  //----------------------------------------------------------------------------
  // Helper: wait for N rising edges
  //----------------------------------------------------------------------------
  task automatic wait_clks;
    input integer n;
    integer k;
    begin
      for (k = 0; k < n; k = k + 1)
        @(posedge clk);
    end
  endtask

  //----------------------------------------------------------------------------
  // Helper: apply async active-low reset
  //----------------------------------------------------------------------------
  task automatic apply_reset;
    input integer hold_cycles;
    begin
      resetn = 1'b0;

      BTNC = 1'b0; BTNU = 1'b0; BTND = 1'b0; BTNL = 1'b0; BTNR = 1'b0;

      wait_clks(hold_cycles);

      @(posedge clk);
      resetn = 1'b1;

      // allow debounce synchronizers to settle
      wait_clks(10);
    end
  endtask

  //----------------------------------------------------------------------------
  // Helper: press one button "for real" (long enough to pass debounce)
  //----------------------------------------------------------------------------
  task automatic press_button;
    input integer which; // 0=C,1=U,2=D,3=L,4=R
    begin
      // drive high
      case (which)
        0: BTNC = 1'b1;
        1: BTNU = 1'b1;
        2: BTND = 1'b1;
        3: BTNL = 1'b1;
        4: BTNR = 1'b1;
      endcase

      // hold long enough for debounce acceptance
      wait_clks(PRESS_HOLD_CLKS);

      // release low
      case (which)
        0: BTNC = 1'b0;
        1: BTNU = 1'b0;
        2: BTND = 1'b0;
        3: BTNL = 1'b0;
        4: BTNR = 1'b0;
      endcase

      // settle time
      wait_clks(RELEASE_HOLD_CLKS);
    end
  endtask

  //----------------------------------------------------------------------------
  // Helper: overlap two real presses (tests BTNC priority, etc.)
  //----------------------------------------------------------------------------
  task automatic press_two_buttons_overlap;
    input integer a; // 0..4
    input integer b; // 0..4
    begin
      // drive both high
      case (a)
        0: BTNC = 1'b1; 1: BTNU = 1'b1; 2: BTND = 1'b1; 3: BTNL = 1'b1; 4: BTNR = 1'b1;
      endcase
      case (b)
        0: BTNC = 1'b1; 1: BTNU = 1'b1; 2: BTND = 1'b1; 3: BTNL = 1'b1; 4: BTNR = 1'b1;
      endcase

      wait_clks(PRESS_HOLD_CLKS);

      // release both
      case (a)
        0: BTNC = 1'b0; 1: BTNU = 1'b0; 2: BTND = 1'b0; 3: BTNL = 1'b0; 4: BTNR = 1'b0;
      endcase
      case (b)
        0: BTNC = 1'b0; 1: BTNU = 1'b0; 2: BTND = 1'b0; 3: BTNL = 1'b0; 4: BTNR = 1'b0;
      endcase

      wait_clks(RELEASE_HOLD_CLKS);
    end
  endtask

  //----------------------------------------------------------------------------
  // Reference model update
  //
  // IMPORTANT:
  // We do NOT guess when debounced events occur.
  // We use the DUT's internal debounced rise pulses so the model matches
  // the DUT's actual event timing with the real debounce implementation.
  //----------------------------------------------------------------------------
  always @(posedge clk or negedge resetn) begin
    if (!resetn) begin
      exp_display_en   <= 1'b0;
      exp_highlight_13 <= 1'b0;
      exp_highlight_24 <= 1'b0;
      exp_double_size  <= 1'b0;
      exp_sprite_mode  <= 2'd0;
      exp_next_motion  <= 1'b0;
    end else begin
      // BTNC priority reset
      if (dut.c_rise) begin
        exp_display_en   <= 1'b0;
        exp_highlight_13 <= 1'b0;
        exp_highlight_24 <= 1'b0;
        exp_double_size  <= 1'b0;
        exp_sprite_mode  <= 2'd0;
        exp_next_motion  <= 1'b0;
      end else begin
        // BTNU: enable display then toggle highlight_13
        if (dut.u_rise) begin
          if (!exp_display_en)
            exp_display_en <= 1'b1;
          else
            exp_highlight_13 <= ~exp_highlight_13;
        end

        // BTND: toggle highlight_24
        if (dut.d_rise)
          exp_highlight_24 <= ~exp_highlight_24;

        // BTNL: toggle double_size
        if (dut.l_rise)
          exp_double_size <= ~exp_double_size;

        // BTNR sequence
        if (dut.r_rise) begin
          if (exp_sprite_mode != 2'd0) begin
            exp_sprite_mode <= 2'd0;
            // do not change exp_next_motion when exiting motion
          end else begin
            if (!exp_next_motion) begin
              exp_sprite_mode <= 2'd1; // pingpong
              exp_next_motion <= 1'b1;
            end else begin
              exp_sprite_mode <= 2'd2; // wrap
              exp_next_motion <= 1'b0;
            end
          end
        end
      end
    end
  end

  //----------------------------------------------------------------------------
  // Scoreboard checks
  //----------------------------------------------------------------------------
  always @(posedge clk) begin
    checks = checks + 1;

    if (!resetn) begin
      // reset defaults (immediate)
      if (display_en   !== 1'b0) begin errors = errors + 1; $display("[%0t] ERROR: display_en not 0 during reset", $time); end
      if (highlight_13 !== 1'b0) begin errors = errors + 1; $display("[%0t] ERROR: highlight_13 not 0 during reset", $time); end
      if (highlight_24 !== 1'b0) begin errors = errors + 1; $display("[%0t] ERROR: highlight_24 not 0 during reset", $time); end
      if (double_size  !== 1'b0) begin errors = errors + 1; $display("[%0t] ERROR: double_size not 0 during reset", $time); end
      if (sprite_mode  !== 2'd0) begin errors = errors + 1; $display("[%0t] ERROR: sprite_mode not 0 during reset", $time); end
    end else begin
      // compare DUT to expected
      if (display_en !== exp_display_en) begin
        errors = errors + 1;
        $display("[%0t] ERROR: display_en mismatch DUT=%b EXP=%b", $time, display_en, exp_display_en);
      end
      if (highlight_13 !== exp_highlight_13) begin
        errors = errors + 1;
        $display("[%0t] ERROR: highlight_13 mismatch DUT=%b EXP=%b", $time, highlight_13, exp_highlight_13);
      end
      if (highlight_24 !== exp_highlight_24) begin
        errors = errors + 1;
        $display("[%0t] ERROR: highlight_24 mismatch DUT=%b EXP=%b", $time, highlight_24, exp_highlight_24);
      end
      if (double_size !== exp_double_size) begin
        errors = errors + 1;
        $display("[%0t] ERROR: double_size mismatch DUT=%b EXP=%b", $time, double_size, exp_double_size);
      end
      if (sprite_mode !== exp_sprite_mode) begin
        errors = errors + 1;
        $display("[%0t] ERROR: sprite_mode mismatch DUT=%0d EXP=%0d", $time, sprite_mode, exp_sprite_mode);
      end

      // dbg_btn is literally assigned from internal debounced outs in the DUT
      if (dbg_btn !== {dut.r_out, dut.l_out, dut.d_out, dut.u_out, dut.c_out}) begin
        errors = errors + 1;
        $display("[%0t] ERROR: dbg_btn mismatch to internal outs. dbg_btn=%b internal=%b",
                 $time, dbg_btn, {dut.r_out, dut.l_out, dut.d_out, dut.u_out, dut.c_out});
      end
    end

    // stop if too many errors (keeps logs manageable)
    if (errors > 20) begin
      $fatal(1, "[TB] Too many errors, stopping.");
    end
  end

  //----------------------------------------------------------------------------
  // Timeout guard (prevents infinite sim)
  //----------------------------------------------------------------------------
  initial begin
    // Each real press is ~10ms. This TB does ~10-20 presses.
    // Give enough margin but still fail if stuck.
    #500_000_000; // 500 ms sim time
    $fatal(1, "[TB] TIMEOUT: simulation did not finish.");
  end

  //----------------------------------------------------------------------------
  // Main stimulus
  //----------------------------------------------------------------------------
  integer i;
  integer which;

  initial begin
    checks = 0;
    errors = 0;

    BTNC = 0; BTNU = 0; BTND = 0; BTNL = 0; BTNR = 0;

    $display("------------------------------------------------------------");
    $display("[TB] button_controller_tb starting (REAL debounce timing)...");
    $display("[TB] NOTE: each press holds ~10ms to satisfy debounce.");
    $display("------------------------------------------------------------");

    // 1) Reset test
    $display("[TB] Applying reset...");
    apply_reset(20);

    // 2) Directed: BTNU first enables display
    $display("[TB] Directed: BTNU first press -> display_en=1");
    press_button(1);

    // 3) Directed: BTNU second toggles highlight_13
    $display("[TB] Directed: BTNU second press -> toggle highlight_13");
    press_button(1);

    // 4) Directed: BTND toggles highlight_24
    $display("[TB] Directed: BTND press -> toggle highlight_24");
    press_button(2);

    // 5) Directed: BTNL toggles double_size
    $display("[TB] Directed: BTNL press -> toggle double_size");
    press_button(3);

    // 6) Directed: BTNR pingpong->default->wrap->default
    $display("[TB] Directed: BTNR sequence pingpong->default->wrap->default");
    press_button(4); // enter pingpong (1)
    press_button(4); // back to default (0)
    press_button(4); // enter wrap (2)
    press_button(4); // back to default (0)

    // 7) Directed: BTNC priority over other
    $display("[TB] Directed: BTNC priority test (BTNC+BTNU overlap)");
    press_two_buttons_overlap(0, 1);

    // 8) Small stress: random presses with occasional reset
    $display("[TB] Stress: random presses + occasional reset");
    for (i = 0; i < 8; i = i + 1) begin
      // occasional reset
      if ($urandom_range(0, 5) == 0) begin
        $display("[%0t] [TB] Stress: injecting reset", $time);
        apply_reset(10);
      end else begin
        which = $urandom_range(0, 4);
        $display("[%0t] [TB] Stress: pressing button %0d", $time, which);
        press_button(which);
      end
    end

    //--------------------------------------------------------------------------
    // Intentional fail for report evidence:
    //   We deliberately corrupt the DUT's register for one cycle.
    //   The scoreboard SHOULD detect a mismatch and report errors > 0.
    //--------------------------------------------------------------------------
    if (FORCE_FAIL) begin
      $display("------------------------------------------------------------");
      $display("[TB] INTENTIONAL FAIL ENABLED: corrupting DUT sprite_mode for 1 cycle");
      $display("------------------------------------------------------------");

      @(posedge clk);
      force dut.sprite_mode = 2'd3;  // illegal/unexpected value for this design path
      @(posedge clk);
      release dut.sprite_mode;

      // give scoreboard a couple cycles to log it
      wait_clks(5);
    end

    // Final settle
    wait_clks(20);

    // Summary
    $display("------------------------------------------------------------");
    $display("[TB] button_controller_tb completed");
    $display("[TB] checks = %0d", checks);
    $display("[TB] errors = %0d", errors);
    $display("[TB] final outputs:");
    $display("     display_en   = %b", display_en);
    $display("     highlight_13 = %b", highlight_13);
    $display("     highlight_24 = %b", highlight_24);
    $display("     double_size  = %b", double_size);
    $display("     sprite_mode  = %0d", sprite_mode);
    $display("     dbg_btn      = %b", dbg_btn);
    $display("------------------------------------------------------------");

    if (errors == 0) begin
      $display("[TB][PASS] No mismatches detected.");
      $finish;
    end else begin
      $display("[TB][FAIL] Mismatches detected.");
      $finish;
    end
  end

endmodule