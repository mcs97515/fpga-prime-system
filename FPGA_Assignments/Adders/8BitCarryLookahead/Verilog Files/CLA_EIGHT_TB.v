`timescale 1ns / 1ps
module EIGHT_BIT_ADDER_tb;
    reg  [7:0] A, B;
    reg        Cin;
    wire       S0, S1, S2, S3, S4, S5, S6, S7;
    wire       Cout;
    integer tests  = 0;
    integer errors = 0;
    
    eightBitCLA testAdder (
        .A(A),
        .B(B),
        .Cin(Cin),
        .S0(S0),
        .S1(S1),
        .S2(S2),
        .S3(S3),
        .S4(S4),
        .S5(S5),
        .S6(S6),
        .S7(S7),
        .Cout(Cout)
    );
    
    // Combine individual sum bits into a vector for easy checking
    wire [7:0] S = {S7, S6, S5, S4, S3, S2, S1, S0};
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