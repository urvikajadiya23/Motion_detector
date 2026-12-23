// Generates a 25 MHz clock (camera XCLK) from the Basys3 100 MHz system clock.
// 100 MHz / 4 = 25 MHz square wave (toggle every 2 input cycles).
module clk_div_25mhz (
    input  wire clk100,
    input  wire rst,
    output reg  xclk
);
    reg [1:0] cnt;

    always @(posedge clk100) begin
        if (rst) begin
            cnt  <= 2'd0;
            xclk <= 1'b0;
        end else begin
            if (cnt == 2'd1) begin
                cnt  <= 2'd0;
                xclk <= ~xclk;
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end
endmodule
