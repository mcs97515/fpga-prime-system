//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Wed Jan 21 15:49:57 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target fourBitAdder.bd
//Design      : fourBitAdder
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CORE_GENERATION_INFO = "fourBitAdder,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=fourBitAdder,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=5,numReposBlks=5,numNonXlnxBlks=0,numHierBlks=0,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=5,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "fourBitAdder.hwdef" *) 
module fourBitAdder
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
  wire A_0_result;
  wire A_1_result;
  wire A_2_result;
  wire A_3_cOut;
  wire A_3_result;
  wire BTNC;
  wire BTNU;
  wire singleAdder2_cOut;
  wire singleAdder3_cOut;
  wire singleAdder_cOut;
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

  fourBitAdder_adder_0_0 A_0
       (.A(a_0),
        .B(b_0),
        .cIn(cIn),
        .cOut(singleAdder_cOut),
        .result(A_0_result));
  fourBitAdder_singleAdder_1 A_1
       (.A(a_1),
        .B(b_1),
        .cIn(singleAdder_cOut),
        .cOut(singleAdder2_cOut),
        .result(A_1_result));
  fourBitAdder_singleAdder1_0 A_2
       (.A(a_2),
        .B(b_2),
        .cIn(singleAdder2_cOut),
        .cOut(singleAdder3_cOut),
        .result(A_2_result));
  fourBitAdder_singleAdder_0 A_3
       (.A(a_3),
        .B(b_3),
        .cIn(singleAdder3_cOut),
        .cOut(A_3_cOut),
        .result(A_3_result));
  fourBitAdder_ssd_0_0 ssd_0
       (.AN(AN),
        .SW(SW),
        .carry(A_3_cOut),
        .carryLed(LED),
        .centerButton(BTNC),
        .clk(clk),
        .rst(BTNU),
        .seg(seg),
        .sum_0(A_0_result),
        .sum_1(A_1_result),
        .sum_2(A_2_result),
        .sum_3(A_3_result));
endmodule
