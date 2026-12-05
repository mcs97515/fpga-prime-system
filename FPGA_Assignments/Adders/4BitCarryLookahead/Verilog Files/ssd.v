`timescale 1ns / 1ps
module ssd(
    input  wire clk,
    input  wire rst,
    input  wire carry,
    input  wire centerButton,
    input  wire sum_0,
    input  wire sum_1,
    input  wire sum_2,
    input  wire sum_3,
    input [15:0] SW, 
    output reg  [6:0] seg,
    output reg  [7:0] AN,
    output reg  carryLed
);
    // combine the individual bits into one bus internally
    wire [3:0] sum = {sum_3, sum_2, sum_1, sum_0};
    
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
    reg [2:0] sel;  // Fixed: 3-bit selector for cycling through digits
    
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
    always @(*) begin
        AN  = 8'b1111_1111;
        seg = 7'b1111111;
        
        if (centerButton) begin
            // When button pressed, show sum on digit 0
            if (sel == 3'd0) begin
                seg = seg_encode(sum);
                AN  = 8'b1111_1110;
            end
        end else begin
            // Normal mode: show inputs and sum
            case (sel)
                3'd0: begin  // rightmost digit - show A (lower nibble of SW)
                    seg = seg_encode(SW[3:0]);
                    AN  = 8'b1111_1110;
                end
                3'd4: begin  // middle digit - show B (upper nibble of SW)
                    seg = seg_encode(SW[11:8]);
                    AN  = 8'b1110_1111;
                end
                default: begin
                    seg = 7'b1111111;
                    AN  = 8'b1111_1111;
                end
            endcase
        end
        
        carryLed = carry;
    end
endmodule