`timescale 1ns/1ps

module PWM_Gen(
	input SysClk,			// 1 GHz system clock
	input Reset,			// Active-high synchronous Reset
	input [15:0] Period,	// PWM periof (power of 2)
	input DutySel,			// 0 = 50/50, 1 = 25/75
	input BurstEn,			// Enable burst mode
	input BurstType,		// 0 = 8 pulses, 1 = 16 pulses
	output reg PWM			// PWM output
);

// FSM State Encoding
localparam ST_RESET = 2'd0;
localparam ST_LOW = 2'd1;
localparam ST_HIGH = 2'd2;
localparam ST_BURST = 2'd3;

reg [1:0] state_r;
reg [1:0] state_n;

// Counters
reg [15:0] period_cnt_r;	// Full period Counters
reg [15:0] high_cnt_r;		// counts HIGH portion
reg [15:0] slice_cnt_r;		// Burst slice timing
reg [4:0] pulse_cnt_r;		// Burst pulse counter

// Derived Timing (Combinational)
reg [15:0] high_time;
reg [15:0] low_time;
reg [15:0] slice_time;

reg pwm_n;

// Derived Timing Logic
always @(*) begin
	// Default values
	high_time = 16'd0;
	low_time = 16'd0;
	slice_time = 16'd0;
	
	// Duty Cycle selection
	if(DutySel == 1'b0)
		high_time = Period >> 1; // 50%
	else
		high_time = Period >> 2; // 25%
		
	low_time = Period - high_time;
	
	// Burst slice timing
	if(BurstType == 1'b0)
		slice_time = high_time >> 4; //16 slices (8 pulses)
	else	
		slice_time = high_time >> 5; //32 slices (16 pulses)
end

// State Register
always @(posedge SysClk) begin
	if(Reset)
		state_r <= ST_RESET;
	else
		state_r <= state_n;
end

// Counter Logic (Sequential)
always @(posedge SysClk) begin
	if(Reset) begin
		period_cnt_r <= 16'd0;
		high_cnt_r <= 16'd0;
		slice_cnt_r <= 16'd0;
		pulse_cnt_r <= 5'd0;
		PWM <= 1'b0;
	end else begin
		// Period counter
		if(period_cnt_r == Period - 1)
			period_cnt_r <= 16'd0;
		else
			period_cnt_r <= period_cnt_r + 1'b1;
		
		// High counter
		if(state_r == ST_HIGH || state_r == ST_BURST)
			high_cnt_r <= high_cnt_r + 1'b1;
		else
			high_cnt_r <= 16'd0;
			
		// Burst Counters
		if(state_r == ST_BURST) begin
			// Slice counter
			if(slice_time == 16'd0) begin
				slice_cnt_r <= 16'd0;
			end else if(slice_cnt_r == slice_time - 1)
				slice_cnt_r <= 16'd0;
			else
				slice_cnt_r <= slice_cnt_r + 1'b1;

			// count pulses on rising edge (when we are about to toggle 0->1)
			if(slice_time != 16'd0) begin
				if(slice_cnt_r == slice_time - 1) begin
					if(PWM == 1'b0)
						pulse_cnt_r <= pulse_cnt_r + 1'b1;
				end
			end
		end else begin
			slice_cnt_r <= 16'd0;
			pulse_cnt_r <= 5'd0;
		end

		PWM <= pwm_n;
	end
end

// Next State Logic
always @(*) begin
	state_n = state_r;
	
	case(state_r)
	
		// RESET State
		ST_RESET: begin
			state_n = ST_LOW;
		end
		
		// LOW State
		ST_LOW: begin
			if(period_cnt_r == low_time - 1) begin
				if(BurstEn)
					state_n = ST_BURST;
				else
					state_n = ST_HIGH;
			end
		end
		
		// HIGH State
		ST_HIGH: begin
			if(high_cnt_r == high_time - 1)
				state_n = ST_LOW;
		end
		
		// BURST State
		ST_BURST: begin
			if(high_cnt_r == high_time - 1)
				state_n = ST_LOW;
		end
		
		// Default (safety)
		default: begin
			state_n = ST_RESET;
		end
	endcase
end

// Output Logic (Moore FSM)
always @(*) begin
	pwm_n = PWM;
	
	// PWM = 1 only on high/burst
	case(state_r)
	
		ST_RESET: pwm_n = 1'b0;
		
		ST_LOW: pwm_n = 1'b0;
		
		ST_HIGH: pwm_n = 1'b1;
		
		ST_BURST: begin
			// Default PWM value maintained via toggle Logic
			if(slice_time == 16'd0)
				pwm_n = 1'b0;
			else if(slice_cnt_r == slice_time - 1)
				pwm_n = ~PWM;
			else
				pwm_n = PWM;
		end
		
		default: pwm_n = 1'b0; // default case (safety)
		
	endcase
end

endmodule
