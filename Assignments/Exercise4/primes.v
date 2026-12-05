// Module: primes
// Description:
//   Fully synchronous, Moore-style prime finder.
//   Finds all primes from 2 up to and including NumMax (1..1000).
//
// Key Requirements Met:
//   - Algorithmic prime check (NO LUT)
//   - Fully synchronous (posedge SysClk), no gated clocks
//   - Moore machine: outputs derived from registered signals only
//   - No for-loops in DUT (FSM iterates divisors across cycles)
//
// Algorithm (trial division):
//   - Special case: 2 is prime
//   - Skip even candidates > 2 (only check odd candidates)
//   - For odd candidate N:
//       Start divisor D=3 and increment by 2 (odd divisors only)
//       If (D*D > N) => N is prime (no divisor <= sqrt(N))
//       Else if (N % D == 0) => N is NOT prime
//       Else D = D + 2 and continue testing
//
// Example:
//   NumMax=10
//   Candidates checked: 2,3,5,7,9
//   Primes found: 2,3,5,7  (count = 4)
//   9 is rejected because 9 % 3 == 0
module primes (
	input  wire SysClk,						// system clock (posedge-triggered synchronous design)
	input  wire Reset,						// Active-high synchronous reset; design starts after Reset deasserts
	input  wire [9:0] NumMax,				// Upper bound (1..1000). Primes are found up to and including NumMax.
	output wire Prime,						// Moore output: asserted when current NumberChecked is confirmed prime
	output wire [9:0] NumberChecked,		// Current candidate value being tested for primality
	output wire [9:0] NumberofPrimesFound	// Running total of primes found so far
);

    // FSM Overview:
	// S_INIT: initialize/choose starting candidates
	// S_TEST_START: set up divisor or handle special case for N=2
	// S_TEST_DIV: trial division loop (iterates divisor across cycles)
	// S_DISPLAY_PRIME: latch Prime = 1 and increment count
	// S_DISPLAY_NOT: latch Prime = 0 for non-prime
	// S_ADVANCE: move to the next candidate (skip evens), check Done
	// S_DONE: hold final values stable
	localparam S_INIT = 3'd0;
	localparam S_TEST_START = 3'd1;
	localparam S_TEST_DIV = 3'd2;
	localparam S_DISPLAY_PRIME = 3'd3;
	localparam S_DISPLAY_NOT = 3'd4;
	localparam S_ADVANCE = 3'd5;
	localparam S_DONE = 3'd6;

	// current state and next state
	reg [2:0] state_r, state_n;

    // Internal registers
    reg [9:0] num_r, num_n;   	// candidate number
    reg [5:0] div_r, div_n;  	// trial divisor
    reg prime_r, prime_n; 		// Moore output
    reg [9:0] count_r, count_n; // prime counter

	// Output Registers (Moore outputs)
	assign Prime = prime_r;
	assign NumberChecked = num_r;
	assign NumberofPrimesFound = count_r;
	
	// Sequential (posedge SysClk) State/Register Update
	//	- Implements all flops in the design (state + datapath regs)
	//	- Reset initializes all registers to known values
	always @(posedge SysClk) begin
		if(Reset) begin
			state_r <= S_INIT;
			num_r <= 10'd0;
			div_r <= 6'd0;
			prime_r <= 1'b0;
			count_r <= 10'd0;
		end else begin
			state_r <= state_n;
			num_r <= num_n;
			div_r <= div_n;
			prime_r <= prime_n;
			count_r <= count_n;
		end
	end
	
	// Combinational Next-State / Next-Data Logic
	//	- Blocking assignments only
	//	- Defaults provide "hold previous value" mux behavior
	//	- State machine actions computed from current state + regs
	always @(*) begin
		// defaults (mux to hold prior values)
		state_n = state_r;
		num_n = num_r;
		div_n = div_r;
		prime_n = prime_r;
		count_n = count_r;
		
		// FSM state actions
		case(state_r)
		

			// S_INIT:
			// Purpose:
			//	- Initialize the Moore outputs and prime counter.
			//	- Select the first candidate to check based on NumMax.
			//
			// Behavior:
			//	- Prime must start low (no number has been validated yet).
			//	- Prime count resets to 0.
			//	- If NumMax < 2, then there are no primes to find.
			//	  In that case, go directly to S_DONE and show NumberChecked=NumMax.
			//	- Otherwise begin at candidate 2.
			S_INIT: begin
				prime_n = 1'b0;
				count_n = 10'd0;

				// If NumMax is 0 or 1, there are no primes to compute.
				// We finish immediately and hold outputs stable in S_DONE.
				if(NumMax < 10'd2) begin
					num_n = NumMax; // Display the input value (0 or 1)
					state_n = S_DONE;
				
				// Otherwise start prime search at 2 (first prime)
				end else begin
					num_n = 10'd2;
					state_n = S_TEST_START;
				end
			end
			
			// S_TEST_START:
			// Purpose:
			//	- Prepare to test the current candidate number (num_r).
			//	- Handle special-case candidate 2 (prime by definition).
			//
			// Behavior:
			//	- Prime output should be low during "work" states.
			//	- If candidate is 2, immediately declare prime.
			//	- Otherwise initialize the trial divisor to 3 and begin trial division.
			S_TEST_START: begin
				prime_n = 1'b0;
				
				// special case: 2 is prime and does not need trial division
				if(num_r == 10'd2) begin
					state_n = S_DISPLAY_PRIME;
				
				// for odd candidates, start trial division at divisor = 3
				end else begin
					div_n = 6'd3;
					state_n = S_TEST_DIV;
				end
			end
			
			// S_TEST_DIV:
			// Purpose:
			//	- Determine whether num_r is prime by trial division.
			//	- Only odd divisors are tested (3,5,7,...) because even divisors
			//	  are unnecessary once even candidates are skipped.
			//
			// Algorithm (for odd candidate N, odd divisor D):
			//	1) If D*D > N  => PRIME (no divisor exists <= sqrt(N))
			//	2) Else if N % D == 0 => NOT PRIME (divisor found)
			//	3) Else D = D + 2 and repeat
			//
			// Notes:
			//	- Prime output remains low while computing.
			//	- Each loop iteration takes one clock cycle.
			S_TEST_DIV: begin
				prime_n = 1'b0;
				
				// If divisor^2 exceeds candidate, we have tested all possible divisors.
				// Therefore candidate is PRIME.
				if ((div_r * div_r) > num_r) begin
					state_n = S_DISPLAY_PRIME;
				// If candidate divides evenly by current divisor, candidate is NOT PRIME.
				end else if ((num_r % div_r) == 10'd0) begin
					state_n = S_DISPLAY_NOT;
				// Otherwise, test the next odd divisor on the next cycle.
				end else begin
					div_n = div_r + 6'd2;
					state_n = S_TEST_DIV;
				end
			end
			
			// S_DISPLAY_PRIME:
			// Purpose:
			//	- Moore output state that indicates current candidate is PRIME.
			//	- Increment the running prime count.
			//
			// Behavior:
			//	- Prime is asserted in this state (Prime=1).
			//	- NumberChecked is held at num_r for this cycle.
			//	- Count increments by exactly 1 for each prime candidate.
			S_DISPLAY_PRIME: begin
				prime_n = 1'b1;
				
				// Guard: only count primes that are within the requested search range.
				// (Normally always true, but keeps counting logic safe.)
				if(num_r <= NumMax)
					count_n = count_r + 10'd1;
				else
					count_n = count_r;
					
				state_n = S_ADVANCE;
			end
			
			// S_DISPLAY_NOT:
			// Purpose:
			//	- Moore output state that indicates current candidate is NOT PRIME.
			//
			// Behavior:
			//	- Prime is deasserted in this state (Prime=0).
			//	- Prime count does NOT change.
			S_DISPLAY_NOT: begin
				prime_n = 1'b0;
				state_n = S_ADVANCE;
			end
			
			// S_ADVANCE:
			// Purpose:
			//	- Move to the next candidate number or finish computation.
			//
			// Candidate stepping strategy:
			//	- After checking 2, jump to 3.
			//	- After that, increment by +2 each time (check only odd numbers).
			//	  This skips even numbers because even numbers > 2 are never prime.
			//
			// Completion rules:
			//	- If current candidate >= NumMax, we are done.
			//	- If computed next candidate > NumMax, we are also done.
			//	- Otherwise, go test the next candidate.
			S_ADVANCE: begin
				prime_n = 1'b0;
				
				// If we have reached or exceeded NumMax, stop and hold outputs.
				if(num_r >= NumMax) begin
					state_n = S_DONE;
				
				// Compute next candidate:
				//   - 2 -> 3
				//   - odd -> odd+2 (skip evens)
				end else begin
					if(num_r == 10'd2)
						num_n = 10'd3;
					else
						num_n = num_r + 10'd2;
					
					// If next candidate exceeds NumMax, finish.
					if(num_n > NumMax)
						state_n = S_DONE;
					else
						state_n = S_TEST_START;
				end
			end
			
			// S_DONE:
			// Purpose:
			//	- Terminal hold state.
			//
			// Behavior:
			//	- All outputs must hold final values stable for completion.
			//	- Remain in S_DONE until Reset is asserted.
			S_DONE: begin
				state_n = S_DONE;
			end

			// default:
			// Purpose:
			//	- Safety recovery if state_r ever becomes invalid.
			default: begin
				state_n = S_INIT;
			end
			
		endcase
	end
endmodule

			
				