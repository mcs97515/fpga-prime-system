// Module: sixtBitCLA
// Description:
//	16-bit carry lookahead adder
//	- Combinational Logic Only
//	- Positive operands only
//	- No '+' operator
//	- Makes use of 4 4-bit CLA's

module sixtBitCLA(
	input wire [15:0] A,
	input wire [15:0] B,
	output wire [15:0] S,
	output wire C16
);

	wire C1, C2, C3; // intermediate carries between blocks

	// instantiating four 4-bit CLA's
	fourBitCLA u0 (
		.A(A[3:0]),
		.B(B[3:0]),
		.Cin(1'b0),
		.S(S[3:0]),
		.Cout(C1)
	);

	fourBitCLA u1 (
		.A(A[7:4]),
		.B(B[7:4]),
		.Cin(C1),
		.S(S[7:4]),
		.Cout(C2)
	);

	fourBitCLA u2 (
		.A(A[11:8]),
		.B(B[11:8]),
		.Cin(C2),
		.S(S[11:8]),
		.Cout(C3)
	);

	fourBitCLA u3 (
		.A(A[15:12]),
		.B(B[15:12]),
		.Cin(C3),
		.S(S[15:12]),
		.Cout(C16)
	);


endmodule

