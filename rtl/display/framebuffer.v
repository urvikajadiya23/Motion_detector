module framebuffer #(
    parameter DEPTH = 320*240,
    parameter WIDTH = 16
)(
    input  wire                  wclk,
    input  wire                  we,
    input  wire [16:0]           waddr,
    input  wire [WIDTH-1:0]      wdata,
    output reg  [WIDTH-1:0]      wold,    // NEW: value this address held BEFORE the write (previous frame)

    input  wire                  rclk,
    input  wire [16:0]           raddr,
    output reg  [WIDTH-1:0]      rdata
);
    (* ram_style = "block" *) reg [WIDTH-1:0] mem [0:DEPTH-1];

    always @(posedge wclk) begin
        if (we) mem[waddr] <= wdata;
        wold <= mem[waddr];              // read-first: gives the old data
    end

    always @(posedge rclk) begin
        rdata <= mem[raddr];
    end
endmodule
