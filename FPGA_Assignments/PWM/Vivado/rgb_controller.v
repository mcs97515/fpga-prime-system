`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 02/04/2026 03:16:32 PM
// Design Name: 
// Module Name: rgb_controller
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module rgb_controller(
    input wire [7:0] r_in, 
    input wire [7:0] g_in, 
    input wire [7:0] b_in,
    input wire rst_in,
    input wire clk_in,
    output wire r_out,
    output wire g_out,
    output wire b_out
);

// PWM Module Instances
pwm pwm_r (clk_in, rst_in, r_in, r_out);
pwm pwm_g (clk_in, rst_in, g_in, g_out);
pwm pwm_b (clk_in, rst_in, b_in, b_out);


endmodule
