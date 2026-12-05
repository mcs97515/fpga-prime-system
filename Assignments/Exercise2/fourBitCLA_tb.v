`timescale 1ns/1ps

module fourBitCLA_tb;

	//Testbench signals
	reg [3:0] A;
	reg [3:0] B;
	wire [3:0] S;
	wire C4;
	
	reg[4:0] expected;
	
	integer i, j;
	integer errors;
	
	// Instantiate DUT
	fourBitCLA dut(
		.A(A),
		.B(B),
		.S(S),
		.C4(C4)
	);
	
	initial begin
		$dumpfile("fourBitCLA.vcd");
		$dumpvars(0, fourBitCLA_tb);

		errors = 0;
		
		// Exhaustive Test
		for(i = 0; i < 16; i++) begin
			for(j = 0; j < 16; j++) begin
				A = i[3:0];
				B = j[3:0];
				
				#1; // time for signals to settle
				
				expected = A + B;
				
				if(S !== expected[3:0] || C4 !== expected[4]) begin
					$display("ERROR: A=%0d B=%0d | Expected S=%b C4=%b | Got S=%b C4=%b",
					A, B, expected[3:0], expected[4], S, C4);
					
					errors = errors + 1;
				end
			end
		end
	
	if(errors == 0)
		$display("ALL TESTS PASSED!");
	else
		$display("TEST FAILED - %0d errors", errors);
	
	$finish;
end
endmodule
		
	
	