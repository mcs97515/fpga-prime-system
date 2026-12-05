//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Tue Feb  3 13:43:59 2026
//Host        : Cars-Soundtrack running 64-bit major release  (build 9200)
//Command     : generate_target Adder_4Bit.bd
//Design      : Adder_4Bit
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

(* CORE_GENERATION_INFO = "Adder_4Bit,IP_Integrator,{x_ipVendor=xilinx.com,x_ipLibrary=BlockDiagram,x_ipName=Adder_4Bit,x_ipVersion=1.00.a,x_ipLanguage=VERILOG,numBlks=4,numReposBlks=4,numNonXlnxBlks=0,numHierBlks=0,maxHierDepth=0,numSysgenBlks=0,numHlsBlks=0,numHdlrefBlks=4,numPkgbdBlks=0,bdsource=USER,synth_mode=Hierarchical}" *) (* HW_HANDOFF = "Adder_4Bit.hwdef" *) 
module Adder_4Bit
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
  wire adder_0_cOut;
  wire adder_1_cOut;
  wire adder_2_cOut;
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

  Adder_4Bit_adder_0_0 adder_0
       (.A(a0),
        .B(b0),
        .cIn(cIn),
        .cOut(adder_0_cOut),
        .result(s0));
  Adder_4Bit_adder_0_1 adder_1
       (.A(a1),
        .B(b1),
        .cIn(adder_0_cOut),
        .cOut(adder_1_cOut),
        .result(s1));
  Adder_4Bit_adder_0_2 adder_2
       (.A(a2),
        .B(b2),
        .cIn(adder_1_cOut),
        .cOut(adder_2_cOut),
        .result(s2));
  Adder_4Bit_adder_0_3 adder_3
       (.A(a3),
        .B(b3),
        .cIn(adder_2_cOut),
        .cOut(cOut),
        .result(s3));
endmodule
