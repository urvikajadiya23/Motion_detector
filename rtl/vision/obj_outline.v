module obj_outline #(
    parameter IMG_W      = 320,
    parameter IMG_H      = 240,
    parameter MARGIN     = 40,   // how much stronger the chosen color must be
    parameter MIN_BRIGHT = 80    // ignore dark pixels
)(
    input  wire        clk,            // clk100
    input  wire        rst,
    input  wire        frame_toggle,
    input  wire        pix_valid,
    input  wire [15:0] rgb565,
    input  wire [1:0]  color_sel,      // 0 = red, 1 = green, 2 = blue

    output reg         obj_we,
    output reg  [16:0] obj_addr,
    output reg         obj_bit
);
    reg ft_d;
    always @(posedge clk) ft_d <= frame_toggle;
    wire frame_start = ft_d ^ frame_toggle;

    // ---- 1) color mask ----
    wire [8:0] r8 = {1'b0, rgb565[15:11], 3'b000};
    wire [8:0] g8 = {1'b0, rgb565[10:5],  2'b00};
    wire [8:0] b8 = {1'b0, rgb565[4:0],   3'b000};

    reg match;
    always @* begin
        case (color_sel)
            2'd0:    match = (r8 > g8 + MARGIN) && (r8 > b8 + MARGIN) && (r8 > MIN_BRIGHT);
            2'd1:    match = (g8 > r8 + MARGIN) && (g8 > b8 + MARGIN) && (g8 > MIN_BRIGHT);
            default: match = (b8 > r8 + MARGIN) && (b8 > g8 + MARGIN) && (b8 > MIN_BRIGHT);
        endcase
    end

    // ---- 2) noise cleanup: keep pixel if >= 5 of its 3x3 neighbors are on ----
    wire       w1_valid;
    wire [0:0] a00, a01, a02, a10, a11, a12, a20, a21, a22;
    window3x3 #(.DW(1), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_w1 (
        .clk(clk), .rst(rst), .frame_start(frame_start),
        .pix_valid(pix_valid), .pix_in(match),
        .win_valid(w1_valid),
        .p00(a00), .p01(a01), .p02(a02),
        .p10(a10), .p11(a11), .p12(a12),
        .p20(a20), .p21(a21), .p22(a22)
    );
    wire [3:0] cnt   = a00 + a01 + a02 + a10 + a11 + a12 + a20 + a21 + a22;
    wire       clean = (cnt >= 4'd5);

    // ---- 3) outline: pixel is on, but not ALL its neighbors are on ----
    wire       w2_valid;
    wire [0:0] b00, b01, b02, b10, b11, b12, b20, b21, b22;
    window3x3 #(.DW(1), .IMG_W(IMG_W), .IMG_H(IMG_H)) u_w2 (
        .clk(clk), .rst(rst), .frame_start(frame_start),
        .pix_valid(w1_valid), .pix_in(clean),
        .win_valid(w2_valid),
        .p00(b00), .p01(b01), .p02(b02),
        .p10(b10), .p11(b11), .p12(b12),
        .p20(b20), .p21(b21), .p22(b22)
    );
    wire outline = b11 & ~(b00 & b01 & b02 & b10 & b12 & b20 & b21 & b22);

    // ---- write to the outline buffer in raster order, blank unreliable border ----
    reg [9:0]  ox, oy;
    reg [16:0] wr_cnt;
    always @(posedge clk) begin
        obj_we <= 1'b0;
        if (rst || frame_start) begin
            ox <= 0; oy <= 0; wr_cnt <= 0;
        end else if (w2_valid) begin
            obj_we   <= 1'b1;
            obj_addr <= wr_cnt;
            obj_bit  <= outline & (ox >= 4) & (oy >= 4);
            wr_cnt   <= wr_cnt + 1'b1;
            if (ox == IMG_W-1) begin
                ox <= 0;
                oy <= oy + 1'b1;
            end else
                ox <= ox + 1'b1;
        end
    end
endmodule
