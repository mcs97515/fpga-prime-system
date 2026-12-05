`timescale 1ns / 1ps
module top (
    input  wire        clk,   
    input  wire        BTNC,    
    input  wire        BTNU,      
    input  wire [15:0] SW,      
    output wire [7:0]  an,       
    output wire [6:0]  seg,      
    output wire        LED         
);
    CLA_BLOCK_4B cla_block (
        .A(SW[3:0]),        
        .B(SW[11:8]),      
        .Cin(1'b0),        
        .BTNC(BTNC),        
        .clk(clk),          
        .rst(BTNU),       
        .SW(SW),            
        .AN(an),            
        .seg(seg),         
        .carryLed(LED)      
    );
endmodule