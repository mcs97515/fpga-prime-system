`timescale 1ns / 1ps

module top(
    input wire clk, 
    input wire BTNC,
    input wire [15:0] SW,
    output wire [4:1] JA,
    output wire [6:0] seg,     
    output wire [7:0] an,
    output wire R,
    output wire G,
    output wire B  
);
    
    pwm_ssd top_ssd(
        .clk(clk), 
        .BTNC(BTNC), 
        .SW(SW), 
        .seg(seg),            
        .an(an)                 
    );
    
    // RGB controller
    rgb_controller main_rgb_controller(
        .r_in({SW[15:11], 3'b0}), 
        .g_in({SW[10:5], 2'b0}), 
        .b_in({SW[4:0], 3'b0}),
        .rst_in(BTNC),
        .clk_in(clk),
        .r_out(R),
        .g_out(G),
        .b_out(B)
    );
    
    // PMOD interface module
    pmod pmod_interface(
        .Red(R),
        .Green(G),
        .Blue(B),
        .clk(clk),
        .J1(JA[1]),
        .J2(JA[2]),
        .J3(JA[3]),
        .J4(JA[4])
    );
    
endmodule