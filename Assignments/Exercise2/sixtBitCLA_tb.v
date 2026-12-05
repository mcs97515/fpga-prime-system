`timescale 1ns/1ns

module sixtBitCLA_tb;

	// Testbench signals
	reg [15:0] A;
	reg [15:0] B;
	wire [15:0] S;
	wire C16;
	
	// self-checking helpers
	integer errors;
	integer k;
	reg [16:0] expected; // 16-bit sum plus carry
	
	// Instantiate DUT
	sixtBitCLA dut(
		.A(A),
		.B(B),
		.S(S),
		.C16(C16)
	);
	
	// Used for Special Case Waveform Screenshot
/* 	initial begin
	$dumpfile("sixtBitCLA.vcd");
	$dumpvars(0, sixtBitCLA_tb);
    // Force A = CBA9 and B = 8765
    A = 16'hCBA9;
    B = 16'h8765;
	
	
    #1; // delay for combinational logic to settle

    $display("Special Case: A=%h B=%h => S=%h C16=%b", A, B, S, C16);
	end */

	initial begin
		errors = 0;
		$dumpfile("sixtBitCLA.vcd");
		$dumpvars(0, sixtBitCLA_tb);
		
		// Running 50 random test cases
		for(k = 0; k < 50; k++) begin
			// random 16-bit values
			A = $random;
			B = $random;
			
			#1; // delay for combinational logic to settle
			
			expected = A + B; // reference sum
			
			if(S !== expected[15:0] || C16 !== expected[16]) begin
				$display("ERROR: A=%h B=%h | Expected S=%h C16=%b | Got S=%h C16=%b",
				A, B, expected[15:0], expected[16], S, C16);
				
				errors = errors + 1;
			end
		end

	if(errors == 0)
		$display("ALL TEST PASSED!");
	else
		$display("TEST FAILED - %d errors", errors);

	$finish;
end
endmodule

		
	