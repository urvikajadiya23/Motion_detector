module edge_buf (
    input  wire        wclk,
    input  wire        we,
    input  wire [16:0] waddr,
    input  wire        din,
    input  wire        rclk,
    input  wire [16:0] raddr,
    output reg         dout
);
    reg mem [0:77823];      // 320 x 240 x 1 bit
    always @(posedge wclk) if (we) mem[waddr] <= din;
    always @(posedge rclk) dout   <= mem[raddr];
endmodule
