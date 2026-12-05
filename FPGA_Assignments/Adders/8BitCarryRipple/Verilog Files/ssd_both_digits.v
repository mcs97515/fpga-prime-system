`timescale 1ns / 1ps
// A Modification of ssd, which displays both digits based on the sum of both 8-bit inputs.
//
//
module ssd_both_digits(
    input  wire clk,
    input  wire rst,
    input  wire carry,
    input  wire centerButton,
    input  wire sum_0,
    input  wire sum_1,
    input  wire sum_2,
    input  wire sum_3,
    input  wire sum_4,
    input  wire sum_5,
    input  wire sum_6,
    input  wire sum_7,
    input [15:0] SW, 
    output reg  [6:0] seg,
    output reg  [7:0] AN,
    output reg  carryLed
);
    // Combine individual sum bits into nibbles
    wire [3:0] sum_lower = {sum_3, sum_2, sum_1, sum_0};  // bits 3:0
    wire [3:0] sum_upper = {sum_7, sum_6, sum_5, sum_4};  // bits 7:4
    
    // 7-seg encoding (active-low)
    function [6:0] seg_encode;
        input [3:0] val;
        begin
            case (val)
                4'h0: seg_encode = 7'b1000000;
                4'h1: seg_encode = 7'b1111001;
                4'h2: seg_encode = 7'b0100100;
                4'h3: seg_encode = 7'b0110000;
                4'h4: seg_encode = 7'b0011001;
                4'h5: seg_encode = 7'b0010010;
                4'h6: seg_encode = 7'b0000010;
                4'h7: seg_encode = 7'b1111000;
                4'h8: seg_encode = 7'b0000000;
                4'h9: seg_encode = 7'b0010000;
    
                // Hex characters
                4'hA: seg_encode = 7'b0001000; // A
                4'hB: seg_encode = 7'b0000011; // b
                4'hC: seg_encode = 7'b1000110; // C
                4'hD: seg_encode = 7'b0100001; // d
                4'hE: seg_encode = 7'b0000110; // E
                4'hF: seg_encode = 7'b0001110; // F
    
                default: seg_encode = 7'b1111111; // blank
            endcase
        end
    endfunction
    
    // refresh logic
    reg [17:0] timer;
    
    // 2 bits for 4 states
    reg [1:0] sel;  
    
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            timer <= 0;
            sel <= 0;
        end else if (timer == 100_000) begin
            timer <= 0;
            sel <= sel + 1;
        end else
            timer <= timer + 1;
    end
    
    // drive segments and digits
    wire [2:0] combine = {centerButton, sel};
    always @(*) begin
        AN  = 8'b1111_1111;
        seg = 7'b1111111;
        
        case (combine)
            // Display inputs when button not pressed
            3'b000: begin  // A[3:0] on digit 0
                seg = seg_encode(SW[3:0]);
                AN  = 8'b1111_1110;
            end
            3'b001: begin  // A[7:4] on digit 1
                seg = seg_encode(SW[7:4]);
                AN  = 8'b1111_1101;
            end
            3'b010: begin  // B[3:0] on digit 4
                seg = seg_encode(SW[11:8]);
                AN  = 8'b1110_1111;
            end
            3'b011: begin  // B[7:4] on digit 5
                seg = seg_encode(SW[15:12]);
                AN  = 8'b1101_1111;
            end
            
            // Display results when button pressed
            3'b100: begin  // sum[3:0] on digit 0
                seg = seg_encode(sum_lower);
                AN  = 8'b1111_1110;
            end
            3'b101: begin  // sum[7:4] on digit 1
                seg = seg_encode(sum_upper);
                AN  = 8'b1111_1101;
            end
            3'b110: begin  // sum[3:0] on digit 0 (repeat for refresh)
                seg = seg_encode(sum_lower);
                AN  = 8'b1111_1110;
            end
            3'b111: begin  // sum[7:4] on digit 1 (repeat for refresh)
                seg = seg_encode(sum_upper);
                AN  = 8'b1111_1101;
            end
        endcase
        carryLed = carry; 
    end
endmodule