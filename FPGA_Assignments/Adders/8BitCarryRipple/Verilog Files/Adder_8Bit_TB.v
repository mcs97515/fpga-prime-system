`timescale 1ns / 1ps

module Adder_8Bit_TB;

    reg  [7:0] A, B;
    reg        Cin;

    wire s0, s1, s2, s3, s4, s5, s6, s7;
    wire Cout;

    integer tests  = 0;
    integer errors = 0;

    Adder_8Bit testAdder (
        .a0(A[0]), .a1(A[1]), .a2(A[2]), .a3(A[3]),
        .a4(A[4]), .a5(A[5]), .a6(A[6]), .a7(A[7]),

        .b0(B[0]), .b1(B[1]), .b2(B[2]), .b3(B[3]),
        .b4(B[4]), .b5(B[5]), .b6(B[6]), .b7(B[7]),

        .cIn(Cin),

        .s0(s0), .s1(s1), .s2(s2), .s3(s3),
        .s4(s4), .s5(s5), .s6(s6), .s7(s7),

        .cOut(Cout)
    );

    wire [7:0] S = {s7, s6, s5, s4, s3, s2, s1, s0};
    wire [8:0] result = {Cout, S};

    initial begin
        repeat (40) begin
            A   = $random & 8'hFF;
            B   = $random & 8'hFF;
            Cin = $random & 1'b1;

            #1;

            if (result !== (A + B + Cin)) begin
                $display("FAIL: A=%h B=%h Cin=%b → %h (expected %h)",
                         A, B, Cin, result, A + B + Cin);
                errors = errors + 1;
            end

            tests = tests + 1;
        end

        $display("Tests: %0d  Errors: %0d", tests, errors);
        if (errors == 0)
            $display("ALL TESTS PASSED");

        $finish;
    end

endmodule
