`timescale 1ns / 1ps
module pwm_ssd(
    input wire clk,
    input wire BTNC,
    input wire [15:0] SW, 
    output reg  [6:0] seg,
    output reg  [7:0] an
);
    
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
    reg [2:0] sel;
    
    // Fixed: Use synchronous reset only
    always @(posedge clk) begin
        if (BTNC) begin
            timer <= 0;
            sel <= 0;
        end else if (timer == 100_000) begin
            timer <= 0;
            sel <= sel + 1;
        end else begin
            timer <= timer + 1;
        end
    end
    
    // drive segments and digits
    always @(*) begin
        an  = 8'b1111_1111;
        seg = 7'b1111111;
        
        if (BTNC) begin
            seg = 7'b1111111;
            an  = 8'b1111_1111;
        end else begin
            // Normal mode: show RGB values
            case (sel)
            
                //DISPLAY RED BRIGHTNESS (SW[15:11])
                // SSD 1
                3'd7: begin  
                    seg = seg_encode({3'b000, SW[15]});
                    an  = 8'b0111_1111;
                end
                // SSD 2
                3'd6: begin  
                    seg = seg_encode(SW[14:11]);
                    an  = 8'b1011_1111;
                end
                
                //DISPLAY GREEN BRIGHTNESS (SW[10:5])
                // SSD 4
                3'd4: begin  
                    seg = seg_encode({2'b00, SW[10:9]});
                    an  = 8'b1110_1111;
                end
                // SSD 5
                3'd3: begin  
                    seg = seg_encode(SW[8:5]);
                    an  = 8'b1111_0111;
                end
                
                //DISPLAY BLUE BRIGHTNESS (SW[4:0])
                // SSD 7
                3'd1: begin  
                    seg = seg_encode({3'b000, SW[4]});  // Fixed: was 2'b000
                    an  = 8'b1111_1101;
                end
                // SSD 8
                3'd0: begin  
                    seg = seg_encode(SW[3:0]);
                    an  = 8'b1111_1110;
                end
                default: begin
                    seg = 7'b1111111;
                    an  = 8'b1111_1111;
                end
            endcase
        end
    end
endmodule