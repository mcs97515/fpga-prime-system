`timescale 1ns / 1ps

module tb_fourBitAdder();

    // Inputs
    reg clk = 0; //No Need for this
    reg BTNC = 0; 
    reg BTNU = 0; 
    reg [15:0] SW   = 0;   // no need for this
    reg cIn  = 0;

    reg a_0, a_1, a_2, a_3; //This is how we will force our adder inputs 
    reg b_0, b_1, b_2, b_3;

    // Outputs
    wire [7:0] AN;
    wire [6:0] seg;
    wire       LED;
    
    
    fourBitAdder adder (
        .clk(clk),
        .BTNC(BTNC),
        .BTNU(BTNU),
        .SW(SW),
        .cIn(cIn),

        .a_0(a_0), .a_1(a_1), .a_2(a_2), .a_3(a_3),
        .b_0(b_0), .b_1(b_1), .b_2(b_2), .b_3(b_3),

        .AN(AN),
        .seg(seg),
        .LED(LED)
    );

    // Clock (not critical for adder, but safe)
    always #5 clk = ~clk;

    integer a, b;
    reg [4:0] expected;

    initial begin
        // reset
        BTNU = 1; #10; BTNU = 0;

        // -------- Exhaustive test (CIN = 0) --------
        for (a = 0; a < 16; a = a + 1) begin
            for (b = 0; b < 16; b = b + 1) begin
                {a_3,a_2,a_1,a_0} = a[3:0];
                {b_3,b_2,b_1,b_0} = b[3:0];
                cIn = 0;

                #10;

                expected = a + b;

                //This is a way to access internal wires in a module, this cannot be used OUTSIDE simulation
                if ({LED,
                     adder.A_3_result,
                     adder.A_2_result,
                     adder.A_1_result,
                     adder.A_0_result} != expected) begin
                    $display("FAIL: A=%0h B=%0h | expected=%0h", a, b, expected);
                    $fatal;
                end
            end
        end

        // -------- One carry-in sanity check --------
        {a_3,a_2,a_1,a_0} = 4'hF;
        {b_3,b_2,b_1,b_0} = 4'h1;
        cIn = 1;
        #10;

        if ({LED,
             adder.A_3_result,
             adder.A_2_result,
             adder.A_1_result,
             adder.A_0_result} != 5'd17) begin
            $display("FAIL: carry-in case");
        end

        $display("PASS: 4-bit ripple-carry adder verified");
        $finish;
    end

endmodule
