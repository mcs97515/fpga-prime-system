//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Wed Jan 21 15:49:57 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target fourBitAdder_wrapper.bd
//Design      : fourBitAdder_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module fourBitAdder_wrapper
   (AN,
    BTNC,
    BTNU,
    LED,
    SW,
    a_0,
    a_1,
    a_2,
    a_3,
    b_0,
    b_1,
    b_2,
    b_3,
    cIn,
    clk,
    seg);
  output [7:0]AN;
  input BTNC;
  input BTNU;
  output LED;
  input [15:0]SW;
  input a_0;
  input a_1;
  input a_2;
  input a_3;
  input b_0;
  input b_1;
  input b_2;
  input b_3;
  input cIn;
  input clk;
  output [6:0]seg;

  wire [7:0]AN;
  wire BTNC;
  wire BTNU;
  wire LED;
  wire [15:0]SW;
  wire a_0;
  wire a_1;
  wire a_2;
  wire a_3;
  wire b_0;
  wire b_1;
  wire b_2;
  wire b_3;
  wire cIn;
  wire clk;
  wire [6:0]seg;

  fourBitAdder fourBitAdder_i
       (.AN(AN),
        .BTNC(BTNC),
        .BTNU(BTNU),
        .LED(LED),
        .SW(SW),
        .a_0(a_0),
        .a_1(a_1),
        .a_2(a_2),
        .a_3(a_3),
        .b_0(b_0),
        .b_1(b_1),
        .b_2(b_2),
        .b_3(b_3),
        .cIn(cIn),
        .clk(clk),
        .seg(seg));
endmodule
