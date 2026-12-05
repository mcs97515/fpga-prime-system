`timescale 1ns / 1ps

module fourBitCLA(
	input wire [3:0] A,
	input wire [3:0] B,
	input wire Cin,
	output wire S0, S1, S2, S3,
	output wire Cout
);

	wire [3:0] P; 
	wire [3:0] G;
	
	assign P = A ^ B;
	assign G = A & B;
	
	// Carry signals (Assuming C0 is 0)
	wire C1, C2, C3;
	
    // Carry lookahead logic using Cin
    assign C1 = G[0] | (P[0] & Cin);
    assign C2 = G[1] | (P[1] & G[0]) | (P[1] & P[0] & Cin);
    assign C3 = G[2] | (P[2] & G[1]) | (P[2] & P[1] & G[0]) | (P[2] & P[1] & P[0] & Cin);
    assign Cout = G[3] | (P[3] & G[2]) | (P[3] & P[2] & G[1]) | (P[3] & P[2] & P[1] & G[0]) | (P[3] & P[2] & P[1] & P[0] & Cin);

	// Sum Logic
	assign S0 = P[0] ^ Cin; 
	assign S1 = P[1] ^ C1;
	assign S2 = P[2] ^ C2;
	assign S3 = P[3] ^ C3;
	
endmodule
