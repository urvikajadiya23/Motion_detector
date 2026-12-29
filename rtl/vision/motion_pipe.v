module motion_pipe #(
    parameter IMG_W      = 320,
    parameter IMG_H      = 240,
    parameter MOT_THRESH = 24    // gray-level change needed to count as motion
)(
    input  wire        clk,            // clk100
    input  wire        rst,
    input  wire        frame_toggle,
    input  wire        pix_valid,      // 1 clock AFTER pixel_valid (old data arrives 1 clock late)
    input  wire [15:0] rgb_new,
    input  wire [15:0] rgb_old,

    output reg         mot_we,
    output reg  [16:0] mot_addr,
    output reg         mot_bit
);
    reg ft_d;
    always @(posedge clk) ft_d <= frame_toggle;
    wire frame_start = ft_d ^ frame_toggle;

    // ---- 1) frame difference on gray values ----
    function [7:0] gray8(input [15:0] c);
        reg [9:0] s;
        begin
            s = {2'b00, c[15:11], 3'b000}
              + {1'b0,  c[10:5],  2'b00, 1'b0}
              + {2'b00, c[4:0],   3'b000};
            gray8 = s[9:2];
        end
    endfunction

    wire [7:0] gn = gray8(rgb_new);
    wire [7:0] go = gray8(rgb_old);
    wire [7:0] diff   = (gn > go) ? (gn - go) : (go - gn);
    wire       motion = (diff > MOT_THRESH);

    // ---- 2) noise removal: keep a pixel only if it has >= 2 neighbors on ----
    wire       s1_valid;
    wire [0:0] a00, a01, a02, a10, a11, a12, a20, a21, a22;
    window3x3 #(.DW(1), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_s1 (
        .clk(clk), .rst(rst), .frame_start(frame_start),
        .pix_valid(pix_valid), .pix_in(motion), .win_valid(s1_valid),
        .p00(a00), .p01(a01), .p02(a02),
        .p10(a10), .p11(a11), .p12(a12),
        .p20(a20), .p21(a21), .p22(a22));
    wire [3:0] cnt  = a00 + a01 + a02 + a10 + a11 + a12 + a20 + a21 + a22;
    wire       keep = a11 & (cnt >= 4'd3);

    // ---- 3) grow the mask by 1 pixel ----
    wire       s2_valid;
    wire [0:0] b00, b01, b02, b10, b11, b12, b20, b21, b22;
    window3x3 #(.DW(1), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_s2 (
        .clk(clk), .rst(rst), .frame_start(frame_start),
        .pix_valid(s1_valid), .pix_in(keep), .win_valid(s2_valid),
        .p00(b00), .p01(b01), .p02(b02),
        .p10(b10), .p11(b11), .p12(b12),
        .p20(b20), .p21(b21), .p22(b22));
    wire grow1 = |{b00,b01,b02,b10,b11,b12,b20,b21,b22};

    // ---- 4) grow it by 1 more pixel ----
    wire       s3_valid;
    wire [0:0] c00, c01, c02, c10, c11, c12, c20, c21, c22;
    window3x3 #(.DW(1), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_s3 (
        .clk(clk), .rst(rst), .frame_start(frame_start),
        .pix_valid(s2_valid), .pix_in(grow1), .win_valid(s3_valid),
        .p00(c00), .p01(c01), .p02(c02),
        .p10(c10), .p11(c11), .p12(c12),
        .p20(c20), .p21(c21), .p22(c22));
    wire grow2 = |{c00,c01,c02,c10,c11,c12,c20,c21,c22};

    // ---- write the mask in raster order; blank the unreliable border ----
    reg [9:0]  ox, oy;
    reg [16:0] wr_cnt;
    always @(posedge clk) begin
        mot_we <= 1'b0;
        if (rst || frame_start) begin
            ox <= 0; oy <= 0; wr_cnt <= 0;
        end else if (s3_valid) begin
            mot_we   <= 1'b1;
            mot_addr <= wr_cnt;
            mot_bit  <= grow2 & (ox >= 6) & (oy >= 6);
            wr_cnt   <= wr_cnt + 1'b1;
            if (ox == IMG_W-1) begin
                ox <= 0;
                oy <= oy + 1'b1;
            end else
                ox <= ox + 1'b1;
        end
    end
endmodule
