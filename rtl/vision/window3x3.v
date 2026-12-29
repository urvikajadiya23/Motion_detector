module window3x3 #(
    parameter DW    = 8,
    parameter IMG_W = 320,
    parameter IMG_H = 240
)(
    input  wire          clk,        // pixel clock
    input  wire          rst,
    input  wire          frame_start,// pulse BEFORE the first pixel of a frame
    input  wire          pix_valid,  // 1 when pix_in is a real pixel
    input  wire [DW-1:0] pix_in,
    output reg           win_valid,  // 1 when the 3x3 window below is usable
    output reg  [DW-1:0] p00, p01, p02,   // top row
    output reg  [DW-1:0] p10, p11, p12,   // middle row (p11 = center)
    output reg  [DW-1:0] p20, p21, p22    // bottom row (newest pixel row)
);
    localparam AW = $clog2(IMG_W);

    // two line buffers: 1 row ago and 2 rows ago
    reg [DW-1:0] lb1 [0:IMG_W-1];
    reg [DW-1:0] lb2 [0:IMG_W-1];

    reg [AW-1:0] x;
    reg [9:0]    y;

    reg [DW-1:0] lb1_q, lb2_q, in_d;
    reg          v_d;
    reg [AW-1:0] x_d;
    reg [9:0]    y_d;

    // column / row counters
    always @(posedge clk) begin
        if (rst || frame_start) begin
            x <= 0;
            y <= 0;
        end else if (pix_valid) begin
            if (x == IMG_W-1) begin
                x <= 0;
                y <= y + 1;
            end else
                x <= x + 1;
        end
    end

    // line buffers + capture of the 3 vertical pixels
    always @(posedge clk) begin
        v_d <= 1'b0;
        if (pix_valid) begin
            lb1_q <= lb1[x];        // pixel 1 row above
            lb2_q <= lb2[x];        // pixel 2 rows above
            lb2[x] <= lb1[x];       // push down the chain
            lb1[x] <= pix_in;
            in_d  <= pix_in;        // current row
            v_d   <= 1'b1;
            x_d   <= x;
            y_d   <= y;
        end
    end

    // slide the 3x3 window one column to the right per pixel
    always @(posedge clk) begin
        win_valid <= 1'b0;
        if (v_d) begin
            p00 <= p01;  p01 <= p02;  p02 <= lb2_q;
            p10 <= p11;  p11 <= p12;  p12 <= lb1_q;
            p20 <= p21;  p21 <= p22;  p22 <= in_d;
            win_valid <= 1'b1;
        end
    end
endmodule
