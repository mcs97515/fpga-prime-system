//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 13:43:59 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target Adder_4Bit_wrapper.bd
//Design      : Adder_4Bit_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module Adder_4Bit_wrapper
   (a0,
    a1,
    a2,
    a3,
    b0,
    b1,
    b2,
    b3,
    cIn,
    cOut,
    s0,
    s1,
    s2,
    s3);
  input a0;
  input a1;
  input a2;
  input a3;
  input b0;
  input b1;
  input b2;
  input b3;
  input cIn;
  output cOut;
  output s0;
  output s1;
  output s2;
  output s3;

  wire a0;
  wire a1;
  wire a2;
  wire a3;
  wire b0;
  wire b1;
  wire b2;
  wire b3;
  wire cIn;
  wire cOut;
  wire s0;
  wire s1;
  wire s2;
  wire s3;

  Adder_4Bit Adder_4Bit_i
       (.a0(a0),
        .a1(a1),
        .a2(a2),
        .a3(a3),
        .b0(b0),
        .b1(b1),
        .b2(b2),
        .b3(b3),
        .cIn(cIn),
        .cOut(cOut),
        .s0(s0),
        .s1(s1),
        .s2(s2),
        .s3(s3));
endmodule
