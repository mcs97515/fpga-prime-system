//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 13:45:45 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target EIGHT_BIT_ADDER_BLOCK.bd
//Design      : EIGHT_BIT_ADDER_BLOCK
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CORE_GENERATION_INFO = "EIGHT_BIT_ADDER_BLOCK,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=EIGHT_BIT_ADDER_BLOCK,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=3,numReposBlks=3,numNonXlnxBlks=0,numHierBlks=0,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=3,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "EIGHT_BIT_ADDER_BLOCK.hwdef" *) 
module EIGHT_BIT_ADDER_BLOCK
   (AN,
    BTNC,
    BTNU,
    LED,
    SW,
    a_0,
    a_1,
    a_2,
    a_3,
    a_4,
    a_5,
    a_6,
    a_7,
    b_0,
    b_1,
    b_2,
    b_3,
    b_4,
    b_5,
    b_6,
    b_7,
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
  input a_4;
  input a_5;
  input a_6;
  input a_7;
  input b_0;
  input b_1;
  input b_2;
  input b_3;
  input b_4;
  input b_5;
  input b_6;
  input b_7;
  input cIn;
  input clk;
  output [6:0]seg;

  wire [7:0]AN;
  wire Adder_4Bit_wrapper_0_cOut;
  wire Adder_4Bit_wrapper_0_s0;
  wire Adder_4Bit_wrapper_0_s1;
  wire Adder_4Bit_wrapper_0_s2;
  wire Adder_4Bit_wrapper_0_s3;
  wire Adder_4Bit_wrapper_1_cOut;
  wire Adder_4Bit_wrapper_1_s0;
  wire Adder_4Bit_wrapper_1_s1;
  wire Adder_4Bit_wrapper_1_s2;
  wire Adder_4Bit_wrapper_1_s3;
  wire BTNC;
  wire BTNU;
  wire LED;
  wire [15:0]SW;
  wire a_0;
  wire a_1;
  wire a_2;
  wire a_3;
  wire a_4;
  wire a_5;
  wire a_6;
  wire a_7;
  wire b_0;
  wire b_1;
  wire b_2;
  wire b_3;
  wire b_4;
  wire b_5;
  wire b_6;
  wire b_7;
  wire cIn;
  wire clk;
  wire [6:0]seg;

  EIGHT_BIT_ADDER_BLOCK_Adder_4Bit_wrapper_0_0 Adder_4Bit_wrapper_0
       (.a0(a_0),
        .a1(a_1),
        .a2(a_2),
        .a3(a_3),
        .b0(b_0),
        .b1(b_1),
        .b2(b_2),
        .b3(b_3),
        .cIn(cIn),
        .cOut(Adder_4Bit_wrapper_0_cOut),
        .s0(Adder_4Bit_wrapper_0_s0),
        .s1(Adder_4Bit_wrapper_0_s1),
        .s2(Adder_4Bit_wrapper_0_s2),
        .s3(Adder_4Bit_wrapper_0_s3));
  EIGHT_BIT_ADDER_BLOCK_Adder_4Bit_wrapper_1_0 Adder_4Bit_wrapper_1
       (.a0(a_4),
        .a1(a_5),
        .a2(a_6),
        .a3(a_7),
        .b0(b_4),
        .b1(b_5),
        .b2(b_6),
        .b3(b_7),
        .cIn(Adder_4Bit_wrapper_0_cOut),
        .cOut(Adder_4Bit_wrapper_1_cOut),
        .s0(Adder_4Bit_wrapper_1_s0),
        .s1(Adder_4Bit_wrapper_1_s1),
        .s2(Adder_4Bit_wrapper_1_s2),
        .s3(Adder_4Bit_wrapper_1_s3));
  EIGHT_BIT_ADDER_BLOCK_ssd_both_digits_0_0 ssd_both_digits_0
       (.AN(AN),
        .SW(SW),
        .carry(Adder_4Bit_wrapper_1_cOut),
        .carryLed(LED),
        .centerButton(BTNC),
        .clk(clk),
        .rst(BTNU),
        .seg(seg),
        .sum_0(Adder_4Bit_wrapper_0_s0),
        .sum_1(Adder_4Bit_wrapper_0_s1),
        .sum_2(Adder_4Bit_wrapper_0_s2),
        .sum_3(Adder_4Bit_wrapper_0_s3),
        .sum_4(Adder_4Bit_wrapper_1_s0),
        .sum_5(Adder_4Bit_wrapper_1_s1),
        .sum_6(Adder_4Bit_wrapper_1_s2),
        .sum_7(Adder_4Bit_wrapper_1_s3));
endmodule
