// Module: fourBitCLA
// Description:
//	4-bit carry lookahead adder
//	- Combinational Logic Only
//	- Positive operands only
//	- No '+' operator
//	- generates S[3:0] and C4

module fourBitCLA(
	input wire [3:0] A,
	input wire [3:0] B,
	input wire Cin,
	output wire [3:0] S,
	output wire Cout
);

	// Propagate and Generate Signals
	wire [3:0] P; // Propogate
	wire [3:0] G; // Generate
	
	assign P = A ^ B;
	assign G = A & B;
	
	// Carry signals (C0 is assumed 0)
	wire C1, C2, C3;
	
    // Carry lookahead logic using Cin
    assign C1 = G[0] | (P[0] & Cin);
    assign C2 = G[1] | (P[1] & G[0]) | (P[1] & P[0] & Cin);
    assign C3 = G[2] | (P[2] & G[1]) | (P[2] & P[1] & G[0]) | (P[2] & P[1] & P[0] & Cin);
    assign Cout = G[3] | (P[3] & G[2]) | (P[3] & P[2] & G[1]) | (P[3] & P[2] & P[1] & G[0]) | (P[3] & P[2] & P[1] & P[0] & Cin);

	// Sum Logic
	assign S[0] = P[0] ^ Cin; // C0 = 0
	assign S[1] = P[1] ^ C1;
	assign S[2] = P[2] ^ C2;
	assign S[3] = P[3] ^ C3;
	
endmodule



	
	