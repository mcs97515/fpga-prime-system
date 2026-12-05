//-------------------------------------------------------------------------------
// Module: primes_tb
// Description:
//	Self-checking testbench for primes.v (Prime Number Finder).
//
// What this TB does:
//	- Generates SysClk and Reset
//	- Drives NumMax to required directed test cases (1, 2, 499, 1000)
//	- Adds randomized regression testing (random NumMax values)
//	- Monitors DUT outputs every clock (cycle-by-cycle checking)
//	- Confirms correct prime pulses, correct prime counter behavior,
//	  and stable outputs at completion
//	- Includes a commented-out forced-error demo (NumChecked=719)
//
// Self-checking strategy (high level):
//	1) Reference model function is_prime_sw(n) determines expected primeness.
//	2) During simulation, the TB watches NumberChecked.
//	3) For each candidate number, it verifies:
//		- Prime must assert at least once for primes
//		- Prime must never assert for non-primes
//		- Prime counter increments by exactly +1 when Prime pulses
//		- Prime counter does not change when Prime is low
//	4) run_case() waits for completion and verifies outputs hold final values.
//
// Example (NumMax=10):
//	Candidates checked by DUT: 2,3,5,7,9
//	Prime should pulse for: 2,3,5,7
//	Prime should be low for: 9
//	Final NumberofPrimesFound should be 4.
//----------------------------------------------------------------------------------
`timescale 1ns/1ps
module primes_tb;

    // DUT Interface Signals (Testbench "I/O")
    // SysClk: TB-generated clock
    // Reset : TB-generated active-high reset
    // NumMax: TB-driven upper bound input (1..1000)
    //
    // Prime: DUT output (asserts when NumberChecked is prime)
    // NumberChecked: DUT output candidate being tested
    // NumberofPrimesFound: DUT output running prime count
    reg SysClk;
    reg Reset;
    reg [9:0] NumMax;
    wire Prime;
    wire [9:0] NumberChecked;
    wire [9:0] NumberofPrimesFound;

    // DUT Instance
    //	Instantiate the primes module and connect TB-driven inputs
    //	and DUT-generated outputs for checking.
    primes dut (
        .SysClk(SysClk),
        .Reset(Reset),
        .NumMax(NumMax),
        .Prime(Prime),
        .NumberChecked(NumberChecked),
        .NumberofPrimesFound(NumberofPrimesFound)
    );

    // Clock Generation
    //	10 ns period clock (100 MHz equivalent for simulation timing).
    initial begin
        SysClk = 1'b0;
        forever #5 SysClk = ~SysClk;  // 100 MHz equivalent (10 ns period - 5 low, 5 high)
    end

    // Waveform Dump (VCD)
    //	Generates primes.vcd for GTKWave viewing.
    initial begin
        $dumpfile("primes.vcd");
        $dumpvars(0, primes_tb);
    end

    // Self-Check / Scoreboard Tracking Variables
    //
    // errors: total error count across ALL test cases
    // case_errors: error count for the CURRENT test case only
    // clocks: cycle counter (counts posedges while not in reset)
    //
    // prev_num: previous NumberChecked (used to detect candidate change)
    // prev_count: previous NumberofPrimesFound (used to detect increments)
    //
    // saw_prime_pulse_for_current:
    //	tracks whether Prime ever asserted while a specific candidate
    //	NumberChecked value was active (used to detect missed primes)
    //
    // expected_prime_for_current:
    //	reference-model expected primeness for the current candidate
    //
    // inject_fail :
    //	when 1, intentionally corrupts the reference expectation for 719
    //	to demonstrate the TB can detect errors (demo requirement)
    integer errors;
    integer case_errors;
    integer clocks;
	integer i;
	integer rand_maxn;

    reg [9:0] prev_num;
    reg [9:0] prev_count;
    reg saw_prime_pulse_for_current;
    reg expected_prime_for_current;

    reg inject_fail; // when 1, force "719 is NOT prime" in expected model

    // Reference Model: is_prime_sw(n)
    //	Software-style prime check used only by the TESTBENCH.
    //
    // Method: trial division
    //	- n < 2 => not prime
    //	- n == 2 => prime
    //	- even n => not prime
    //	- otherwise test odd divisors d=3,5,7,... while d*d <= n
    //
    // Example:
    //	n=29 -> check d=3 (29%3!=0), d=5 (29%5!=0),
    //	next d=7, but 7*7=49 > 29 => prime
    function is_prime_sw;
        input integer n;
        integer d;
        begin
			// Case: numbers less than 2 are not prime by definition
            if (n < 2) begin
                is_prime_sw = 0;
			
			// Case: 2 is the only even prime.
            end else if (n == 2) begin
                is_prime_sw = 1;
			
			// Case: even numbers greater than 2 are not prime.
            end else if ((n % 2) == 0) begin
                is_prime_sw = 0;
				
			// Case: odd n >= 3, try odd divisors up to sqrt(n).
            end else begin
                is_prime_sw = 1;
                d = 3;
				
				// Loop: stop once d*d exceeds n (no divisor exists).
                while (d*d <= n) begin
				
					// If divisible, n is not prime.
                    if ((n % d) == 0) begin
                        is_prime_sw = 0;
                        d = n; // break
                    end
                    d = d + 2;
                end
            end
        end
    endfunction

    // Helper: count_primes_upto_sw(maxn)
    //	Returns the number of primes in the range [2..maxn].
    //	Used to compute the expected final prime count for run_case().
    function integer count_primes_upto_sw;
        input integer maxn;
        integer k;
        begin
            count_primes_upto_sw = 0;
            for (k = 2; k <= maxn; k = k + 1) begin
                if (is_prime_sw(k))
                    count_primes_upto_sw = count_primes_upto_sw + 1;
            end
        end
    endfunction

    // Helper: last_checked_expected(maxn)
    //	Predicts what the DUT's final NumberChecked will be when it
    //	finishes, since the DUT skips even candidates > 2.
    //
    // Summary:
    //	maxn < 2  -> last checked = maxn
    //	maxn = 2  -> last checked = 2
    //	maxn odd  -> last checked = maxn
    //	maxn even -> last checked = maxn+1
    function integer last_checked_expected;
		input integer maxn;
        begin
            if (maxn < 2)
                last_checked_expected = maxn;
            else if (maxn == 2)
                last_checked_expected = 2;
            else if ((maxn % 2) == 1)
                last_checked_expected = maxn;
            else
                last_checked_expected = maxn + 1; // even 
        end
    endfunction


    // Cycle-by-Cycle Monitor / Scoreboard (posedge SysClk)
    //
    // This behaves like a "checker FSM" inside the testbench:
    //	- Tracks when NumberChecked changes (new candidate begins)
    //	- For each candidate, tracks whether Prime ever asserted
    //	- Validates Prime behavior and prime count behavior every cycle
    //
    // Key properties checked:
    //	1) Prime must never assert when reference says NOT prime
    //	2) If Prime asserts, NumberofPrimesFound must increment by exactly 1
    //	3) If Prime is low, NumberofPrimesFound must not change
    //	4) When candidate changes, verify Prime pulse was seen (or not) as expected
    always @(posedge SysClk) begin
        if (Reset) begin
            // Reset local tracking
            prev_num <= 10'd0;
            prev_count <= 10'd0;
            saw_prime_pulse_for_current <= 1'b0;
            expected_prime_for_current <= 1'b0;
            clocks <= 0;
        end else begin
            clocks <= clocks + 1;

            // If NumberChecked changed, previous candidate is finished; verify it.
            if (NumberChecked != prev_num) begin
			
                // Only validate once the previous candidate is meaningful (>=2).
                if (prev_num >= 2) begin
				
					// If reference says prime, we must have seen Prime asserted at least once.
                    if (expected_prime_for_current == 1'b1) begin
                        if (saw_prime_pulse_for_current == 1'b0) begin
                            errors = errors + 1;
                            case_errors = case_errors + 1;
                            $display("ERROR @clk=%0d: Expected PRIME pulse for %0d but never saw Prime=1 while it was current.", clocks, prev_num);
                        end
                    end else begin
                        if (saw_prime_pulse_for_current == 1'b1) begin
                            errors = errors + 1;
                            case_errors = case_errors + 1;
                            $display("ERROR @clk=%0d: Saw Prime=1 for %0d but reference says NOT prime.", clocks, prev_num);
                        end
                    end
                end

                // Start tracking the new candidate
                prev_num <= NumberChecked;
                saw_prime_pulse_for_current <= 1'b0;

                // Compute expected prime for this candidate (with optional injected failure)
                expected_prime_for_current <= is_prime_sw(NumberChecked);

                if (inject_fail && (NumberChecked == 10'd719))
                    expected_prime_for_current <= 1'b0; // force wrong expectation for required error case
            end

            // If Prime is asserted this cycle, validate count increment and legality.
            if (Prime == 1'b1) begin
                // Mark that we saw a pulse for current candidate
                saw_prime_pulse_for_current <= 1'b1;

                // Prime must only pulse when candidate is prime (unless we are injecting fail expectation)
                // (We still compare against expected_prime_for_current which includes injection)
                if (expected_prime_for_current == 1'b0) begin
                    errors = errors + 1;
                    case_errors = case_errors + 1;
                    $display("ERROR @clk=%0d: Prime asserted for NumberChecked=%0d, but expected_prime=0 (inject_fail=%0d).", clocks, NumberChecked, inject_fail);
                end

                // When Prime pulses, count MUST increment by exactly 1
                if (NumberofPrimesFound != (prev_count + 10'd1)) begin
                    errors = errors + 1;
                    case_errors = case_errors + 1;
                    $display("ERROR @clk=%0d: Count increment mismatch at NumberChecked=%0d. PrevCount=%0d, NewCount=%0d (expected %0d).", clocks, NumberChecked, prev_count, NumberofPrimesFound, (prev_count + 1));
                end
				
			// If Prime is low, count must hold constant this cycle.
            end else begin
                if (NumberofPrimesFound != prev_count) begin
                    errors = errors + 1;
                    case_errors = case_errors + 1;
                    $display("ERROR @clk=%0d: Count changed while Prime=0. NumberChecked=%0d PrevCount=%0d NewCount=%0d", clocks, NumberChecked, prev_count, NumberofPrimesFound);
                end
            end

            // Update prev_count after checks
            prev_count <= NumberofPrimesFound;
        end
    end


    // Task: apply_reset
    //	Applies an active-high reset for two clock edges, then releases.
    //	Requirement: DUT begins operation on the first valid clock after
    //	Reset deasserts.
    task apply_reset;
        begin
            Reset = 1'b1;
            @(posedge SysClk);
            @(posedge SysClk);
            Reset = 1'b0;
            @(posedge SysClk); // start cleanly on next clock after reset drops
        end
    endtask

    // Task: run_case(maxn, expected_final_count, do_inject_fail)
    //
    // Purpose:
    //	- Drives NumMax=maxn, resets the DUT, and runs until completion.
    //	- Uses reference model to validate correctness along the way.
    //	- Confirms final values hold steady after completion.
    //
    // Completion detection (TB assumption based on DUT behavior):
    //	- NumberChecked reaches last_checked_expected(maxn)
    //	- NumberofPrimesFound reaches expected_final_count
    //	- Outputs remain stable for several clocks (DONE hold behavior)
    task run_case;
        input [9:0] maxn;
        input integer expected_final_count;
        input integer do_inject_fail;
        integer timeout;
        integer final_checked;
		integer stable_count;
        begin
            case_errors = 0;
            inject_fail = do_inject_fail;

            // Drive NumMax and reset
            NumMax = maxn;
            apply_reset();

            // Initialize trackers to current outputs after reset
            prev_num = NumberChecked;
            prev_count = NumberofPrimesFound;
            saw_prime_pulse_for_current = 1'b0;

            expected_prime_for_current = is_prime_sw(NumberChecked);
            if (inject_fail && (NumberChecked == 10'd719))
                expected_prime_for_current = 1'b0;

            // determine what NumberChecked should be when DUT completes
            final_checked = last_checked_expected(maxn);
			
			// keeps output stable count
			stable_count = 0;

            // Run until completion or timeout
            timeout = 0;
			begin : run_case_done
				while (1) begin
					@(posedge SysClk);
					timeout = timeout + 1;

					// Completion detection:
					if ((NumberChecked == final_checked) &&
						(NumberofPrimesFound == expected_final_count[9:0]) &&
						(Prime == 1'b0)) begin
						stable_count = stable_count + 1;
					end else begin
						stable_count = 0;
					end

					if (stable_count >= 3) begin
						disable run_case_done;
					end

					// timeout protection (should never hit)
					if (timeout > 200000) begin
						errors = errors + 1;
						case_errors = case_errors + 1;
						$display("ERROR: TIMEOUT waiting for completion for NumMax=%0d. Current NumberChecked=%0d Count=%0d", maxn, NumberChecked, NumberofPrimesFound);
						disable run_case_done;
					end
				end
			end


            // Print summary for the case
            $display("CASE NumMax=%0d complete. ExpectedCount=%0d, DUTCount=%0d, Clocks=%0d, CaseErrors=%0d, inject_fail=%0d", maxn, expected_final_count, NumberofPrimesFound, clocks, case_errors, inject_fail);
        end
    endtask


    // Main Test Sequence
    //	Directed tests: required check sheet values
    //	Random tests: regression coverage beyond directed cases
    //	Forced error: commented out by default; used for demo
    initial begin
        errors = 0;
        case_errors = 0;
        clocks = 0;
        inject_fail = 0;

        // Default inputs
        Reset = 1'b0;
        NumMax = 10'd1;

        // Give time for init
        @(posedge SysClk);

        // 1) NumMax = 1
        // expect: Prime stays 0, NumberChecked=1, Count=0
        run_case(10'd1, 0, 0);

        // 2) NumMax = 2
        // Expect: Prime pulses for 2, Count=1
        run_case(10'd2, 1, 0);

        // 3) NumMax = 499
        // Expect final prime count = 95 (0x5F)
        run_case(10'd499, 95, 0);

        // 4) NumMax = 1000
        // expect final prime count = 168 (0xA8) and print total clocks
        run_case(10'd1000, 168, 0);
		
		// Additional random testing (beyond required directed cases)
		// NumMax legal range is 1..1000 inclusive
		// Expected prime count is computed using the TB reference model.
		for(i = 0; i < 50; i = i + 1) begin
			rand_maxn = (($random & 32'h7fffffff) % 1000) + 1;  // 1..1000
			run_case(rand_maxn[9:0], count_primes_upto_sw(rand_maxn), 0);
		end

        // 6) Forced error case:
        // When number to check = 719, force this to NOT be prime
        // Here we do it in the TB reference model, causing a deliberate mismatch.
        // expect: TB reports an error with details.
        // run_case(10'd1000, 168, 1);
		
         // Final summary: print pass/fail status for the entire regression run.
        if (errors == 0) begin
            $display("ALL TESTS PASSED.");
        end else begin
            $display("TESTS COMPLETE: TOTAL ERRORS = %0d", errors);
        end

        $finish;
    end

endmodule
