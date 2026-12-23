// Captures OV7670 RGB565 pixels (2 bytes/pixel: {R[4:0],G[5:3]} then
// {G[2:0],B[4:0]}) and reduces each to 4 bits -> RGB444, a direct match
// for the Basys3's 4-bit-per-channel VGA DAC (no scaling math needed).
// pclk is NOT a clock net: everything runs on clk100 and pclk/href/vsync
// are synchronized + edge-detected, same approach as the B/W version.
module ov7670_capture_rgb #(
    parameter FRAME_W = 320,
    parameter FRAME_H = 240
)(
    input  wire        clk100,
    input  wire        rst,
    input  wire [7:0]  cam_d,
    input  wire        pclk,
    input  wire        href,
    input  wire        vsync,
    output reg  [8:0]  x,
    output reg  [8:0]  y,
    output reg  [15:0] rgb565,     // {R[4:0], G[5:0], B[4:0]}, full camera precision
    output reg          pixel_valid,
    output reg          frame_toggle
);
    // ---- synchronizers ----
    reg [2:0] pclk_sync, href_sync, vsync_sync;
    reg [7:0] d_r1, d_r2, d_r3;
    always @(posedge clk100) begin
        pclk_sync  <= {pclk_sync[1:0],  pclk};
        href_sync  <= {href_sync[1:0],  href};
        vsync_sync <= {vsync_sync[1:0], vsync};
        d_r1 <= cam_d; d_r2 <= d_r1; d_r3 <= d_r2;   // d_r3 lines up with *_sync[2]
    end

    wire pclk_rising  = (pclk_sync[2:1]  == 2'b01);
    wire vsync_rising = (vsync_sync[2:1] == 2'b01);
    wire href_falling = (href_sync[2:1]  == 2'b10);
    wire href_now     = href_sync[2];

    reg       byte_phase;   // 0 = high byte {R,G[5:3]}, 1 = low byte {G[2:0],B}
    reg [7:0] byte_hi;
    reg [9:0] x_cnt, y_cnt;

    always @(posedge clk100) begin
        if (rst) begin
            x <= 9'd0; y <= 9'd0; rgb565 <= 16'd0; pixel_valid <= 1'b0;
            frame_toggle <= 1'b0; byte_phase <= 1'b0; byte_hi <= 8'd0;
            x_cnt <= 10'd0; y_cnt <= 10'd0;
        end else begin
            pixel_valid <= 1'b0;

            if (vsync_rising) begin
                x_cnt <= 10'd0; y_cnt <= 10'd0; byte_phase <= 1'b0;
                frame_toggle <= ~frame_toggle;
            end else if (href_falling) begin
                x_cnt <= 10'd0; byte_phase <= 1'b0;
                if (y_cnt < FRAME_H) y_cnt <= y_cnt + 1'b1;
            end else if (pclk_rising && href_now) begin
                if (!byte_phase) begin
                    byte_hi    <= d_r3;
                    byte_phase <= 1'b1;
                end else begin
                    byte_phase <= 1'b0;
                    if (x_cnt < FRAME_W && y_cnt < FRAME_H) begin
                        x <= x_cnt[8:0];
                        y <= y_cnt[8:0];
                        // byte_hi = {R[4:0], G[5:3]}, d_r3 (low byte) = {G[2:0], B[4:0]}
                        // kept at full 16-bit RGB565 precision; only truncated
                        // to 4 bits/channel at the VGA output stage in top.v
                        rgb565 <= { byte_hi, d_r3 };
                        pixel_valid <= 1'b1;
                    end
                    if (x_cnt < 10'd1023) x_cnt <= x_cnt + 1'b1;
                end
            end
        end
    end
endmodule
