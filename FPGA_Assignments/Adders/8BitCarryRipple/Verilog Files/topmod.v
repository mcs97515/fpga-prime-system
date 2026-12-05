`timescale 1ns / 1ps

module topMod (
    input  wire        clk,        // board clock (e.g., 100MHz)
    input  wire        BTNC,       // center button
    input  wire        BTNU,       // up button (reset in your BD)
    input  wire [15:0] SW,         // switches
    output wire [6:0]  seg,        // seven-seg segments (active-low)
    output wire [7:0]  an,         // seven-seg anodes (active-low)
    output wire        LED         // carry LED
);

    // Map switches to 4-bit A and B
    wire a_0 = SW[0];
    wire a_1 = SW[1];
    wire a_2 = SW[2];
    wire a_3 = SW[3];
    wire a_4 = SW[4];
    wire a_5 = SW[5];
    wire a_6 = SW[6];
    wire a_7 = SW[7];

    wire b_0 = SW[8];
    wire b_1 = SW[9];
    wire b_2 = SW[10];
    wire b_3 = SW[11];
    wire b_4 = SW[12];
    wire b_5 = SW[13];
    wire b_6 = SW[14];
    wire b_7 = SW[15];

    wire cIn = 1'b0;
    
      EIGHT_BIT_ADDER_BLOCK EIGHT_BIT_ADDER_BLOCK_i
       (.AN(an),
        .BTNC(BTNC),
        .BTNU(BTNU),
        .LED(LED),
        .SW(SW),
        .a_0(a_0),
        .a_1(a_1),
        .a_2(a_2),
        .a_3(a_3),
        .a_4(a_4),
        .a_5(a_5),
        .a_6(a_6),
        .a_7(a_7),
        .b_0(b_0),
        .b_1(b_1),
        .b_2(b_2),
        .b_3(b_3),
        .b_4(b_4),
        .b_5(b_5),
        .b_6(b_6),
        .b_7(b_7),
        .cIn(cIn),
        .clk(clk),
        .seg(seg));

endmodule
