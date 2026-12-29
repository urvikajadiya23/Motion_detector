module edge_pipe #(
    parameter IMG_W = 320,
    parameter IMG_H = 240
)(
    input  wire        clk,        // camera PCLK
    input  wire        rst,
    input  wire        frame_toggle,   // from capture, flips at every frame start
    input  wire        pix_valid,  // 1-clock pulse per finished pixel
    input  wire [15:0] rgb565,
    input  wire [10:0] thresh,

    output reg         edge_we,
    output reg  [16:0] edge_addr,
    output reg         edge_bit
);
    // frame start = falling edge of VSYNC (flip if your capture uses the other edge)
       reg ft_d;
    always @(posedge clk) ft_d <= frame_toggle;
    wire frame_start = ft_d ^ frame_toggle;

    // RGB565 -> 8-bit gray  (R + 2G + B) / 4
    wire [7:0] r8 = {rgb565[15:11], 3'b000};
    wire [7:0] g8 = {rgb565[10:5],  2'b00};
    wire [7:0] b8 = {rgb565[4:0],   3'b000};
    wire [9:0] sum = r8 + {g8, 1'b0} + b8;

    reg [7:0] gray;
    reg       gray_valid, fs_d;
    always @(posedge clk) begin
        gray       <= sum[9:2];
        gray_valid <= pix_valid;
        fs_d       <= frame_start;
    end

    // 3x3 window
    wire        win_valid;
    wire [7:0]  p00, p01, p02, p10, p11, p12, p20, p21, p22;
    window3x3 #(.DW(8), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_win (
        .clk(clk), .rst(rst), .frame_start(fs_d),
        .pix_valid(gray_valid), .pix_in(gray),
        .win_valid(win_valid),
        .p00(p00), .p01(p01), .p02(p02),
        .p10(p10), .p11(p11), .p12(p12),
        .p20(p20), .p21(p21), .p22(p22)
    );

    // Sobel
    wire        edge_valid, edge_bin;
    wire [10:0] mag;
    sobel u_sobel (
        .clk(clk), .win_valid(win_valid),
        .p00(p00), .p01(p01), .p02(p02),
        .p10(p10), .p11(p11), .p12(p12),
        .p20(p20), .p21(p21), .p22(p22),
        .thresh(thresh),
        .edge_valid(edge_valid), .mag(mag), .edge_bin(edge_bin)
    );

    // write results to the edge buffer in raster order, blank the 2 border rows/cols
    reg [9:0]  ox, oy;
    reg [16:0] wr_cnt;
    always @(posedge clk) begin
        edge_we <= 1'b0;
        if (rst || frame_start) begin
            ox <= 0; oy <= 0; wr_cnt <= 0;
        end else if (edge_valid) begin
            edge_we   <= 1'b1;
            edge_addr <= wr_cnt;
            edge_bit  <= edge_bin & (ox >= 2) & (oy >= 2);
            wr_cnt    <= wr_cnt + 1'b1;
            if (ox == IMG_W-1) begin
                ox <= 0;
                oy <= oy + 1'b1;
            end else
                ox <= ox + 1'b1;
        end
    end
endmodule
