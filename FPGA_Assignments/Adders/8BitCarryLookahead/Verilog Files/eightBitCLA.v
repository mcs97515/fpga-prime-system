`timescale 1ns / 1ps
module eightBitCLA (
    input  wire [7:0] A,
    input  wire [7:0] B,
    input  wire       Cin,
    output wire       S0,
    output wire       S1,
    output wire       S2,
    output wire       S3,
    output wire       S4,
    output wire       S5,
    output wire       S6,
    output wire       S7,
    output wire       Cout
);
    wire [7:0] P;
    wire [7:0] G;
    assign P = A ^ B;
    assign G = A & B;
    
    // Bits 3:0
    wire P0, G0;
    
    // Bits 7:4
    wire P1, G1;
    
    assign P0 = P[3] & P[2] & P[1] & P[0];
    assign G0 = G[3] |
                (P[3] & G[2]) |
                (P[3] & P[2] & G[1]) |
                (P[3] & P[2] & P[1] & G[0]);
    
    assign P1 = P[7] & P[6] & P[5] & P[4];
    assign G1 = G[7] |
                (P[7] & G[6]) |
                (P[7] & P[6] & G[5]) |
                (P[7] & P[6] & P[5] & G[4]);
    
    wire C4;
    assign C4  = G0 | (P0 & Cin);
    assign Cout = G1 | (P1 & C4);
    
    fourBitCLA cla_low (
        .A   (A[3:0]),
        .B   (B[3:0]),
        .Cin (Cin),
        .S0  (S0),
        .S1  (S1),
        .S2  (S2),
        .S3  (S3),
        .Cout()        // DONT USE
    );
    
    fourBitCLA cla_high (
        .A   (A[7:4]),
        .B   (B[7:4]),
        .Cin (C4),
        .S0  (S4),
        .S1  (S5),
        .S2  (S6),
        .S3  (S7),
        .Cout()        // DONT USE
    );
endmodule