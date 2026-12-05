//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 21:40:13 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target CLA_BLOCK_EIGHT_BIT.bd
//Design      : CLA_BLOCK_EIGHT_BIT
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CORE_GENERATION_INFO = "CLA_BLOCK_EIGHT_BIT,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=CLA_BLOCK_EIGHT_BIT,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=2,numReposBlks=2,numNonXlnxBlks=0,numHierBlks=0,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=2,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "CLA_BLOCK_EIGHT_BIT.hwdef" *) 
module CLA_BLOCK_EIGHT_BIT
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
  wire eightBitCLA_0_Cout;
  wire eightBitCLA_0_S0;
  wire eightBitCLA_0_S1;
  wire eightBitCLA_0_S2;
  wire eightBitCLA_0_S3;
  wire eightBitCLA_0_S4;
  wire eightBitCLA_0_S5;
  wire eightBitCLA_0_S6;
  wire eightBitCLA_0_S7;
  wire rst;
  wire [6:0]seg;

  CLA_BLOCK_EIGHT_BIT_eightBitCLA_0_0 eightBitCLA_0
       (.A(A),
        .B(B),
        .Cin(Cin),
        .Cout(eightBitCLA_0_Cout),
        .S0(eightBitCLA_0_S0),
        .S1(eightBitCLA_0_S1),
        .S2(eightBitCLA_0_S2),
        .S3(eightBitCLA_0_S3),
        .S4(eightBitCLA_0_S4),
        .S5(eightBitCLA_0_S5),
        .S6(eightBitCLA_0_S6),
        .S7(eightBitCLA_0_S7));
  CLA_BLOCK_EIGHT_BIT_ssd_both_digits_0_0 ssd_both_digits_0
       (.AN(AN),
        .SW(SW),
        .carry(eightBitCLA_0_Cout),
        .carryLed(carryLed),
        .centerButton(BTNC),
        .clk(clk),
        .rst(rst),
        .seg(seg),
        .sum_0(eightBitCLA_0_S0),
        .sum_1(eightBitCLA_0_S1),
        .sum_2(eightBitCLA_0_S2),
        .sum_3(eightBitCLA_0_S3),
        .sum_4(eightBitCLA_0_S4),
        .sum_5(eightBitCLA_0_S5),
        .sum_6(eightBitCLA_0_S6),
        .sum_7(eightBitCLA_0_S7));
endmodule
