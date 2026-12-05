`timescale 1ns/1ps

module PWM_Gen_tb;

	// DUT signals
	reg SysClk;				// 1 GHz clock
	reg Reset;				// Active-high synchronous reset
	reg [15:0] Period;		// Power-of-2 period
	reg DutySel;			// 0 = 50/50, 1 = 25/75
	reg BurstEn;			// 0 = no burst, 1 = burst
	reg BurstType;			// 0 = 8 pulses, 1 = 16 pulses
	wire PWM;				// DUT output

	// Instantiate DUT
	PWM_Gen dut(
		.SysClk(SysClk),
		.Reset(Reset),
		.Period(Period),
		.DutySel(DutySel),
		.BurstEn(BurstEn),
		.BurstType(BurstType),
		.PWM(PWM)
	);

	// 1 GHz clock: toggle every 0.5ns (500ps)
	initial begin
		SysClk = 1'b0;
		forever #0.5 SysClk = ~SysClk;
	end

	// VCD dump for GTKWave
	initial begin
		$dumpfile("dump.vcd");
		$dumpvars(0, PWM_Gen_tb);
	end

	// Self-check variables
	integer errors;
	reg pwm_prev;

	// For measuring one full PWM cycle (outer PWM period)
	integer outer_cycle_len;
	integer outer_high_cnt;

	// For burst pulse counting during high window
	integer burst_rise_cnt;

	// Window control
	reg measuring_outer;
	reg measuring_high_window;
	reg found_first_outer_rise;
	reg found_high_start;

	integer high_window_len;
	integer high_rise_cnt;

	// Helper to compute expected high cycles from Period and DutySel
	function integer exp_high_cycles;
		input integer p;
		input integer duty;
		begin
			if (duty == 0)
				exp_high_cycles = (p >> 1);	// 50%
			else
				exp_high_cycles = (p >> 2);	// 25%
		end
	endfunction

	// Reset measurement state
	task reset_measurements;
		begin
			outer_cycle_len = 0;
			outer_high_cnt = 0;
			burst_rise_cnt = 0;

			measuring_outer = 0;
			measuring_high_window = 0;
			found_first_outer_rise = 0;
			found_high_start = 0;

			high_window_len = 0;
			high_rise_cnt = 0;
		end
	endtask


	// Run one scenario and self-check it
	// Notes:
	//  - We measure OUTER PWM period from one "start-of-cycle" rising edge
	//    to the next "start-of-cycle" rising edge.
	//  - In burst mode, there are many rising edges; we must identify the
	//    first rising edge of the HIGH window as the "start-of-cycle" edge.
	//    We do that by detecting a rising edge after a long LOW gap.
	task run_and_check;
		input integer p;
		input integer duty;
		input integer burst_en;
		input integer burst_type;
		input integer exp_burst_pulses;	// use -1 if no burst expected
		integer exp_high;
		integer exp_period;
		integer timeout_cnt;
		integer timeout_lim;
		begin
			// Apply settings
			Period = p[15:0];
			DutySel = duty[0];
			BurstEn = burst_en[0];
			BurstType = burst_type[0];

			// Expected values
			exp_period = p;
			exp_high = exp_high_cycles(p, duty);

			// Reset measurement state
			reset_measurements();

			// Let signals settle for a few cycles
			@(posedge SysClk);
			@(posedge SysClk);

			// Identify "start-of-cycle" rising edge
			// Strategy:
			//   - For a guaranteed cycle boundary, we align to the DUT period counter
			//     rolling over to 0. That avoids burst-mode ambiguity.
			timeout_cnt = 0;
			timeout_lim = 5*p;

			while (dut.period_cnt_r !== 16'd0) begin
				@(posedge SysClk);
				timeout_cnt = timeout_cnt + 1;
				if (timeout_cnt > timeout_lim) begin
					$display("ERROR: Timeout waiting for period_cnt_r == 0 (Period=%0d DutySel=%0d BurstEn=%0d BurstType=%0d)",
							 p, duty, burst_en, burst_type);
					errors = errors + 1;
					disable run_and_check_done;
				end
			end

			// Now we measure exactly one full period worth of cycles (p cycles)
			pwm_prev = PWM;
			outer_cycle_len = 0;

			begin : end_measure
				while (outer_cycle_len < exp_period) begin
					@(posedge SysClk);
					outer_cycle_len = outer_cycle_len + 1;

					// Count PWM high cycles (only meaningful to compare in no-burst mode)
					if (PWM == 1'b1)
						outer_high_cnt = outer_high_cnt + 1;

					// Count length of the HIGH window using DUT FSM state (robust in burst mode)
					if (dut.state_r == 2'd2 || dut.state_r == 2'd3)
						high_window_len = high_window_len + 1;

					// Count rising edges in HIGH (no-burst should have exactly 1 per cycle)
					if (dut.state_r == 2'd2) begin
						if (pwm_prev == 1'b0 && PWM == 1'b1)
							high_rise_cnt = high_rise_cnt + 1;
					end

					// Count burst rising edges during high window (burst mode)
					if (dut.state_r == 2'd3) begin
						if (pwm_prev == 1'b0 && PWM == 1'b1)
							burst_rise_cnt = burst_rise_cnt + 1;
					end

					pwm_prev = PWM;
				end
			end


			// Checks
			$display("TEST: Period=%0d DutySel=%0d BurstEn=%0d BurstType=%0d",
					 p, duty, burst_en, burst_type);
			$display("MEAS: outer_cycle_len=%0d high_window_len=%0d outer_high_cnt=%0d high_rise_cnt=%0d burst_rise_cnt=%0d",
					 outer_cycle_len, high_window_len, outer_high_cnt, high_rise_cnt, burst_rise_cnt);

			// Check outer period length
			if (outer_cycle_len !== exp_period) begin
				$display("ERROR: Period mismatch. Got %0d, Expected %0d", outer_cycle_len, exp_period);
				errors = errors + 1;
			end else begin
				$display("PASS: Period correct (%0d cycles)", exp_period);
			end

			// Check high window length (this is the correct check for BOTH burst and no-burst)
			if (high_window_len !== exp_high) begin
				$display("ERROR: High-window mismatch. Got %0d, Expected %0d", high_window_len, exp_high);
				errors = errors + 1;
			end else begin
				$display("PASS: High-window correct (%0d cycles)", exp_high);
			end

			// Check burst pulse count (rising edges during burst state)
			// In no-burst mode, expect exactly 1 rising edge in ST_HIGH per cycle.
			if (exp_burst_pulses < 0) begin
				if (high_rise_cnt !== 1) begin
					$display("ERROR: No-burst expected 1 rising edge in HIGH, got %0d", high_rise_cnt);
					errors = errors + 1;
				end else begin
					$display("PASS: No-burst rising edge count correct (1)");
				end

				// In no-burst mode, PWM high cycles should match high_time
				if (outer_high_cnt !== exp_high) begin
					$display("ERROR: No-burst PWM high cycles mismatch. Got %0d, Expected %0d", outer_high_cnt, exp_high);
					errors = errors + 1;
				end else begin
					$display("PASS: No-burst PWM high cycles correct (%0d)", exp_high);
				end
			end else begin
				if (burst_rise_cnt !== exp_burst_pulses) begin
					$display("ERROR: Burst pulse count mismatch. Got %0d, Expected %0d",
							 burst_rise_cnt, exp_burst_pulses);
					errors = errors + 1;
				end else begin
					$display("PASS: Burst pulse count correct (%0d)", exp_burst_pulses);
				end
			end

			begin : run_and_check_done
			end
		end
	endtask

	// Main test program
	initial begin
		errors = 0;

		// Initial conditions
		Reset = 1'b1;
		Period = 16'd2048;
		DutySel = 1'b0;
		BurstEn = 1'b0;
		BurstType = 1'b0;

		// Hold reset for a few clocks
		repeat (10) @(posedge SysClk);
		Reset = 1'b0;

		// Required tests (Period = closest power of 2)
		// a) 500KHz, 50/50, no burst -> Period = 2048
		// b) 1MHz,  25/75, no burst -> Period = 1024
		// c) 2MHz,  25/75, no burst -> Period = 512
		// d) repeat a-c with burst 8
		// e) repeat a-c with burst 16

		// a) 500 kHz, 50/50, no burst
		run_and_check(2048, 0, 0, 0, -1);

		// b) 1 MHz, 25/75, no burst
		run_and_check(1024, 1, 0, 0, -1);

		// c) 2 MHz, 25/75, no burst
		run_and_check(512,  1, 0, 0, -1);

		// d) burst 8
		run_and_check(2048, 0, 1, 0, 8);
		run_and_check(1024, 1, 1, 0, 8);
		run_and_check(512,  1, 1, 0, 8);

		// e) burst 16
		run_and_check(2048, 0, 1, 1, 16);
		run_and_check(1024, 1, 1, 1, 16);
		run_and_check(512,  1, 1, 1, 16);
		
		// additional check-sheet cases

		// No-burst additional frequencies/duties (check sheet)
		// 1MHz, 50/50 no burst
		run_and_check(1024, 0, 0, 0, -1);

		// 4MHz, 50/50 no burst (Period = 256)
		run_and_check(256,  0, 0, 0, -1);

		// 500KHz, 25/75 no burst
		run_and_check(2048, 1, 0, 0, -1);

		// 4MHz, 25/75 no burst (Period = 256)
		run_and_check(256,  1, 0, 0, -1);

		// Burst-8 additional frequencies/duties (check sheet)
		// 1MHz, 50/50 8 burst
		run_and_check(1024, 0, 1, 0, 8);

		// 4MHz, 50/50 8 burst
		run_and_check(256,  0, 1, 0, 8);

		// 500KHz, 25/75 8 burst
		run_and_check(2048, 1, 1, 0, 8);

		// 4MHz, 25/75 8 burst
		run_and_check(256,  1, 1, 0, 8);

		// Burst-16 additional frequencies/duties (check sheet)
		// 1MHz, 50/50 16 burst
		run_and_check(1024, 0, 1, 1, 16);

		// 4MHz, 50/50 16 burst
		run_and_check(256,  0, 1, 1, 16);

		// 500KHz, 25/75 16 burst
		run_and_check(2048, 1, 1, 1, 16);

		// 4MHz, 25/75 16 burst
		run_and_check(256,  1, 1, 1, 16);

		// run_and_check(512, 0, 1, 1, 15);   // INTENTIONAL FAIL DEMO: expects 15 pulses but DUT generates 16

		// Final result
		$display("==================================================");
		if (errors == 0)
			$display("ALL TESTS PASSED");
		else
			$display("TESTS FAILED: %0d errors", errors);
		$display("==================================================");

		#10;
		$finish;
	end

endmodule
