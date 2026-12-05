//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 12:58:21 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target CLA_BLOCK_4B.bd
//Design      : CLA_BLOCK_4B
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CORE_GENERATION_INFO = "CLA_BLOCK_4B,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=CLA_BLOCK_4B,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=2,numReposBlks=2,numNonXlnxBlks=0,numHierBlks=0,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=2,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "CLA_BLOCK_4B.hwdef" *) 
module CLA_BLOCK_4B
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
  input [3:0]A;
  output [7:0]AN;
  input [3:0]B;
  input BTNC;
  input Cin;
  input [15:0]SW;
  output carryLed;
  input clk;
  input rst;
  output [6:0]seg;

  wire [3:0]A;
  wire [7:0]AN;
  wire [3:0]B;
  wire BTNC;
  wire Cin;
  wire [15:0]SW;
  wire carryLed;
  wire clk;
  wire fourBitCLA_0_Cout;
  wire fourBitCLA_0_S0;
  wire fourBitCLA_0_S1;
  wire fourBitCLA_0_S2;
  wire fourBitCLA_0_S3;
  wire rst;
  wire [6:0]seg;

  CLA_BLOCK_4B_fourBitCLA_0_1 fourBitCLA_0
       (.A(A),
        .B(B),
        .Cin(Cin),
        .Cout(fourBitCLA_0_Cout),
        .S0(fourBitCLA_0_S0),
        .S1(fourBitCLA_0_S1),
        .S2(fourBitCLA_0_S2),
        .S3(fourBitCLA_0_S3));
  CLA_BLOCK_4B_ssd_0_0 ssd_0
       (.AN(AN),
        .SW(SW),
        .carry(fourBitCLA_0_Cout),
        .carryLed(carryLed),
        .centerButton(BTNC),
        .clk(clk),
        .rst(rst),
        .seg(seg),
        .sum_0(fourBitCLA_0_S0),
        .sum_1(fourBitCLA_0_S1),
        .sum_2(fourBitCLA_0_S2),
        .sum_3(fourBitCLA_0_S3));
endmodule
