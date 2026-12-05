//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 21:31:52 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target CLA_BLOCK_EIGHT_BIT_wrapper.bd
//Design      : CLA_BLOCK_EIGHT_BIT_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module CLA_BLOCK_EIGHT_BIT_wrapper
   (A,
    AN,
    B,
    BTNC,
    Cin,
    SW,
    carryLed,
    clk,
    rst,
    seg);
  input [7:0]A;
  output [7:0]AN;
  input [7:0]B;
  input BTNC;
  input Cin;
  input [15:0]SW;
  output carryLed;
  input clk;
  input rst;
  output [6:0]seg;

  wire [7:0]A;
  wire [7:0]AN;
  wire [7:0]B;
  wire BTNC;
  wire Cin;
  wire [15:0]SW;
  wire carryLed;
  wire clk;
  wire rst;
  wire [6:0]seg;

  CLA_BLOCK_EIGHT_BIT CLA_BLOCK_EIGHT_BIT_i
       (.A(A),
        .AN(AN),
        .B(B),
        .BTNC(BTNC),
        .Cin(Cin),
        .SW(SW),
        .carryLed(carryLed),
        .clk(clk),
        .rst(rst),
        .seg(seg));
endmodule