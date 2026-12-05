`timescale 1ns / 1ps

module Adder_8Bit (
    input wire a0, a1, a2, a3,
    input wire b0, b1, b2, b3,
    input wire a4, a5, a6, a7,
    input wire b4, b5, b6, b7,
    input wire cIn,
    output wire s0, s1, s2, s3, s4, s5, s6, s7,
    output wire cOut
);

    wire c4;
    
    // Lower 4-bit adder (bits 0-3)
    Adder_4Bit lower_adder (
        .a0(a0),
        .a1(a1),
        .a2(a2),
        .a3(a3),
        .b0(b0),
        .b1(b1),
        .b2(b2),
        .b3(b3),
        .cIn(cIn),
        .s0(s0),
        .s1(s1),
        .s2(s2),
        .s3(s3),
        .cOut(c4)    
    );
    
    // Upper 4-bit adder (bits 4-7)
    Adder_4Bit upper_adder (
        .a0(a4),
        .a1(a5),
        .a2(a6),
        .a3(a7),
        .b0(b4),
        .b1(b5),
        .b2(b6),
        .b3(b7),
        .cIn(c4),    
        .s0(s4),
        .s1(s5),
        .s2(s6),
        .s3(s7),
        .cOut(cOut)  // Final carry out
    );

endmodule