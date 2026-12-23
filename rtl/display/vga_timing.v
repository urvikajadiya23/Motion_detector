// Standard 640x480 @ 60Hz VGA timing, driven from a ~25 MHz pixel clock
// (nominal spec is 25.175 MHz; 25 MHz runs fine on essentially all monitors).
module vga_timing (
    input  wire       clk25,
    input  wire       rst,
    output reg  [9:0] hcount,   // 0..799
    output reg  [9:0] vcount,   // 0..524
    output wire        hsync,
    output wire        vsync,
    output wire        video_on // high inside the visible 640x480 area
);
    localparam H_DISPLAY = 640, H_FRONT = 16, H_SYNC = 96, H_BACK = 48;
    localparam H_TOTAL   = H_DISPLAY + H_FRONT + H_SYNC + H_BACK; // 800

    localparam V_DISPLAY = 480, V_FRONT = 10, V_SYNC = 2, V_BACK = 33;
    localparam V_TOTAL   = V_DISPLAY + V_FRONT + V_SYNC + V_BACK; // 525

    always @(posedge clk25) begin
        if (rst) begin
            hcount <= 10'd0;
            vcount <= 10'd0;
        end else if (hcount == H_TOTAL - 1) begin
            hcount <= 10'd0;
            vcount <= (vcount == V_TOTAL - 1) ? 10'd0 : vcount + 1'b1;
        end else begin
            hcount <= hcount + 1'b1;
        end
    end

    // sync pulses are active-low for this standard 640x480@60 timing
    assign hsync = ~(hcount >= (H_DISPLAY + H_FRONT) &&
                      hcount <  (H_DISPLAY + H_FRONT + H_SYNC));
    assign vsync = ~(vcount >= (V_DISPLAY + V_FRONT) &&
                      vcount <  (V_DISPLAY + V_FRONT + V_SYNC));

    assign video_on = (hcount < H_DISPLAY) && (vcount < V_DISPLAY);
endmodule
