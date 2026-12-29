module sobel (
    input  wire        clk,
    input  wire        win_valid,
    input  wire [7:0]  p00, p01, p02,
    input  wire [7:0]  p10, p11, p12,
    input  wire [7:0]  p20, p21, p22,
    input  wire [10:0] thresh,        // edge sensitivity (try 150)

    output reg         edge_valid,
    output reg  [10:0] mag,           // edge strength
    output reg         edge_bin       // 1 = edge, 0 = no edge
);
    // weighted sums of each side (x2 = shift left by 1)
    wire [10:0] r_sum = p02 + {p12,1'b0} + p22;   // right column
    wire [10:0] l_sum = p00 + {p10,1'b0} + p20;   // left column
    wire [10:0] b_sum = p20 + {p21,1'b0} + p22;   // bottom row
    wire [10:0] t_sum = p00 + {p01,1'b0} + p02;   // top row

    reg signed [11:0] gx, gy;
    reg        [10:0] mag_r;
    reg               v1, v2;

    wire [11:0] ax = gx[11] ? (~gx + 1'b1) : gx;  // |Gx|
    wire [11:0] ay = gy[11] ? (~gy + 1'b1) : gy;  // |Gy|

    always @(posedge clk) begin
        // stage 1: differences
        gx <= $signed({1'b0, r_sum}) - $signed({1'b0, l_sum});
        gy <= $signed({1'b0, b_sum}) - $signed({1'b0, t_sum});
        v1 <= win_valid;

        // stage 2: |Gx| + |Gy|
        mag_r <= ax[10:0] + ay[10:0];
        v2    <= v1;

        // stage 3: threshold
        mag        <= mag_r;
        edge_bin   <= (mag_r > thresh);
        edge_valid <= v2;
    end
endmodule
