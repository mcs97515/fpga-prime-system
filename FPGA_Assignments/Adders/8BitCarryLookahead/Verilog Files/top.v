`timescale 1ns / 1ps

module top (
    input  wire        clk,      
    input  wire        BTNC,       
    input  wire        BTNU,      
    input  wire [15:0] SW,         
    output wire [7:0]  an,       
    output wire [6:0]  seg,     
    output wire        LED         
);

    wire [7:0] A;
    wire [7:0] B;

    assign A = SW[7:0];   
    assign B = SW[15:8]; 

    CLA_BLOCK_EIGHT_BIT_wrapper cla8 (
        .A        (A),
        .B        (B),
        .SW       (SW),
        .Cin      (1'b0), //Tie Down Cin
        .BTNC     (BTNC),
        .clk      (clk),
        .rst      (BTNU),
        .AN       (an),
        .seg      (seg),
        .carryLed (LED)
    );

endmodule

