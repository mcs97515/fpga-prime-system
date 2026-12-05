module pwm (
    input  wire        clk,
    input  wire        rst,
    input  wire [7:0]  colorDutyCycle,
    output reg         pwmOut
);

    reg [7:0] counter;;

    always @(posedge clk) begin
        if (rst) begin
            counter <= 8'd0;
            pwmOut <= 1'b0;
        end else begin
            counter <= counter + 1'b1;
            pwmOut <= (counter < colorDutyCycle);
        end
    end

endmodule
