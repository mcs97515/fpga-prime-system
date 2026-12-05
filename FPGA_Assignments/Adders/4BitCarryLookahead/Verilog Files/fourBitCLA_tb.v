`timescale 1ns / 1ps

module fourBitCLA_tb;

    reg  [3:0] A, B;
    reg        Cin;
    wire       S0, S1, S2, S3;
    wire       Cout;

    integer tests  = 0;
    integer errors = 0;

    fourBitCLA testAdder (
        .A   (A),
        .B   (B),
        .Cin (Cin),
        .S0  (S0),
        .S1  (S1),
        .S2  (S2),
        .S3  (S3),
        .Cout(Cout)
    );

    wire [4:0] result = {Cout, S3, S2, S1, S0};

    initial begin
        repeat (50) begin
            A   = $random & 4'hF;
            B   = $random & 4'hF;
            Cin = $random & 1'b1;
            #1;

            if (result !== (A + B + Cin)) begin
                $display("FAIL: A=%h B=%h Cin=%b → %h (expected %h)",
                         A, B, Cin, result, A + B + Cin);
                errors = errors + 1;
            end

            tests = tests + 1;
        end

        A = 4'hF; B = 4'h1; Cin = 0; #1;
        if (result !== 5'h10) begin
            $display("FAIL: F + 1 = %h (expected 10)", result);
            errors = errors + 1;
        end
        tests = tests + 1;

        A = 4'h0; B = 4'h0; Cin = 1; #1;
        if (result !== 5'h01) begin
            $display("FAIL: 0 + 0 + 1 = %h (expected 01)", result);
            errors = errors + 1;
        end
        tests = tests + 1;

        $display("Tests: %0d  Errors: %0d", tests, errors);
        if (errors == 0)
            $display("ALL TESTS PASSED");

        $finish;
    end

endmodule
