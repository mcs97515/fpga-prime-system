`timescale 1ns / 1ps
module rgb_controller_tb;

    reg clk_in, rst_in;
    reg [7:0] r_in, g_in, b_in;

    wire r_out, g_out, b_out;

    integer tests  = 0;
    integer errors = 0;

    reg [7:0] exp_r_wave, exp_g_wave, exp_b_wave;

    rgb_controller testbench_rgb_controller (
        .r_in  (r_in),
        .g_in  (g_in),
        .b_in  (b_in),
        .rst_in(rst_in),
        .clk_in(clk_in),
        .r_out (r_out),
        .g_out (g_out),
        .b_out (b_out)
    );

    initial clk_in = 0;
    always #5 clk_in = ~clk_in; // 100 MHz

    //PULSES RESET FOR ONE CLOCK
    task do_reset;
        begin
            rst_in = 1;
            @(posedge clk_in); #1;
            rst_in = 0;
        end
    endtask

    task check_rgb;
        input [7:0] exp_r, exp_g, exp_b;
        integer r_count, g_count, b_count;
        integer i;
        begin
            r_count = 0;
            g_count = 0;
            b_count = 0;

            for (i = 0; i < 256; i = i + 1) begin
                @(posedge clk_in); #1; 
                r_count = r_count + r_out;
                g_count = g_count + g_out;
                b_count = b_count + b_out;
            end

            if (r_count !== exp_r) begin
                $display("RED FAIL: testbench_rgb_controllery=%0d  high_cycles=%0d  expected=%0d",
                         r_in, r_count, exp_r);
                errors = errors + 1;
            end
            tests = tests + 1;

            if (g_count !== exp_g) begin
                $display("GREEN FAIL: testbench_rgb_controllery=%0d  high_cycles=%0d  expected=%0d",
                         g_in, g_count, exp_g);
                errors = errors + 1;
            end
            tests = tests + 1;

            if (b_count !== exp_b) begin
                $display("BLUE FAIL: testbench_rgb_controllery=%0d  high_cycles=%0d  expected=%0d",
                         b_in, b_count, exp_b);
                errors = errors + 1;
            end
            tests = tests + 1;
        end
    endtask

// FULL TESTING PROCEDURE FOR RGB
    initial begin
        // VCD dump for GTKWave
        $dumpfile("rgb_controller.vcd");
        $dumpvars(0, rgb_controller_tb);
        
        //TESTING ESSENTIAL CASES LIKE RESET, 100%, 0%, etc.
        $display("Beginning Reset Testing...");
        r_in = 8'd0; g_in = 8'd0; b_in = 8'd0;
        exp_r_wave = 0; exp_g_wave = 0; exp_b_wave = 0;
        do_reset;
        check_rgb(0, 0, 0);
        $display("Reset Test Complete!.");
        
        do_reset;
        $display("Beginning 100 Percent testbench_rgb_controllery Testing...");
        r_in = 8'd255; g_in = 8'd255; b_in = 8'd255;
        exp_r_wave = 255; exp_g_wave = 255; exp_b_wave = 255;
        check_rgb(255, 255, 255);
        $display("100 Percent testbench_rgb_controllery Test Complete!");
        
        do_reset;
        $display("Beginning 0 Percent testbench_rgb_controllery Testing...");
        r_in = 8'd0; g_in = 8'd0; b_in = 8'd0;
        exp_r_wave = 0; exp_g_wave = 0; exp_b_wave = 0;
        check_rgb(0, 0, 0);
        $display("0 Percent testbench_rgb_controllery Test Complete!");

        do_reset;
        $display("Beginning 50 Percent testbench_rgb_controllery Testing...");
        r_in = 8'd128; g_in = 8'd128; b_in = 8'd128;
        exp_r_wave = 128; exp_g_wave = 128; exp_b_wave = 128;
        check_rgb(128, 128, 128);
        $display("50 Percent testbench_rgb_controllery Test Complete!");
		
		do_reset;
        $display("Beginning Real Low Value (1,1,1) Testing...");
        r_in = 8'b0001000; g_in = 8'b00000100; b_in = 8'b0001000;
        exp_r_wave = 8'b0001000; exp_g_wave = 8'b00000100; exp_b_wave = 8'b0001000;
        check_rgb(8'b0001000, 8'b00000100, 8'b0001000);
        $display("Real Low Value (1,1,1) Test Complete!");

        do_reset;
        $display("Beginning Real High Value (1F,3F,1F) Testing...");
        r_in = 8'b11111000; g_in = 8'b11111100; b_in = 8'b11111000;
        exp_r_wave = 8'b11111000; exp_g_wave = 8'b11111100; exp_b_wave = 8'b11111000;
        check_rgb(8'b11111000, 8'b11111100, 8'b11111000);
        $display("Real High Value (1F,3F,1F) Test Complete!");

        do_reset;
        $display("Beginning Independent RGB Val Testing...");
        r_in = 8'd64; g_in = 8'd128; b_in = 8'd200;
        exp_r_wave = 64; exp_g_wave = 128; exp_b_wave = 200;
        check_rgb(64, 128, 200);
        $display("Independent RGB Val Test Complete!");

        // RANDOM TESTING
        $display("Beginning Randomized Testing...");
        repeat (30) begin
            do_reset;
            r_in = $random & 8'hFF;
            g_in = $random & 8'hFF;
            b_in = $random & 8'hFF;
            exp_r_wave = r_in;
            exp_g_wave = g_in;
            exp_b_wave = b_in;
            check_rgb(r_in, g_in, b_in);
        end
        $display("Random Tests Complete.");

// ---------------------------------------------------------------------------------------------
        //ERROR FORCING (COMMENT OUT IF NEEDED)
        //2 DOES NOT EQUAL 1 :) SHOULD RETURN ERROR.
        
//        $display("Beginning Error Forcing...");
          
//        $display("RED ONLY");
//        do_reset;
//        r_in = 1 & 8'hFF;
//        g_in = $random & 8'hFF;
//        b_in = $random & 8'hFF;
//        exp_r_wave = 2; exp_g_wave = g_in; exp_b_wave = b_in;
//        check_rgb(2, g_in, b_in);
//        $display("GREEN ONLY");
//        do_reset;
//        r_in = $random & 8'hFF;
//        g_in = 1 & 8'hFF;
//        b_in = $random & 8'hFF;
//        exp_r_wave = r_in; exp_g_wave = 2; exp_b_wave = b_in;
//        check_rgb(r_in, 2, b_in);
//        $display("BLUE ONLY");
//        do_reset;
//        r_in = $random & 8'hFF;
//        g_in = $random & 8'hFF;
//        b_in = 1 & 8'hFF;
//        exp_r_wave = r_in; exp_g_wave = g_in; exp_b_wave = 2;
//        check_rgb(r_in, g_in, 2);
//        $display("ALL COLORS");
//        do_reset;
//        r_in = 1 & 8'hFF;
//        g_in = 1 & 8'hFF;
//        b_in = 1 & 8'hFF;
//        exp_r_wave = 2; exp_g_wave = 2; exp_b_wave = 2;
//        check_rgb(2, 2, 2);
//        $display("Error Forcing Complete!");
        
        //HOLD RESULTS ON WAVEFORM
        #1000

// ---------------------------------------------------------------------------------------------

        // PRINTING OUT RESULTS
        $display("─────────────────────────────────────────");
        $display("Tests: %0d  Errors: %0d", tests, errors);
        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("SOME TESTS FAILED. CHECK ERRRORS.");
        $display("─────────────────────────────────────────");
        $finish;
    end

endmodule