`timescale 1ns / 1ps

module pmod(
    input wire Red,
    input wire Green,
    input wire Blue,
    input wire clk,
    output wire J1,
    output wire J2,
    output wire J3,
    output wire J4
);

    assign J1 = Red;    
    assign J2 = Green; 
    assign J3 = Blue;  
    assign J4 = clk;   
endmodule