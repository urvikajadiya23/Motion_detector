`timescale 1ns/1ps
module tb_top;
    parameter DUMP_VGA = 0;     // 1 = also save VGA pictures as .ppm (much slower)
    parameter NLINES   = 100;   // camera lines sent per frame (keeps simulation short)

    reg clk100 = 0, btn_rst = 1;
    reg sw_colorbar = 0, sw_edge = 0, sw_track = 0, sw_overlay = 0, sw_motion = 0;
    reg [1:0] sw_color  = 0;
    reg [7:0] sw_thresh = 8'd19;          // edge threshold about 152

    // fake camera signals
    reg        pclk = 0, vsync = 0, href = 0;
    reg  [7:0] cam_d = 0;
    tri1       cam_siod;                  // pulled-up SCCB data line (no camera to answer)
    wire       cam_xclk, cam_sioc, cam_reset_n, cam_pwdn;
    wire [3:0] led, vga_r, vga_g, vga_b;
    wire       vga_hs, vga_vs;

    top dut (
        .clk100(clk100), .btn_rst(btn_rst), .sw_colorbar(sw_colorbar),
        .sw_edge(sw_edge), .sw_color(sw_color), .sw_track(sw_track),
        .sw_overlay(sw_overlay), .sw_motion(sw_motion), .sw_thresh(sw_thresh),
        .cam_xclk(cam_xclk), .cam_d(cam_d), .cam_href(href), .cam_pclk(pclk),
        .cam_vsync(vsync), .cam_sioc(cam_sioc), .cam_siod(cam_siod),
        .cam_reset_n(cam_reset_n), .cam_pwdn(cam_pwdn),
        .led(led), .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b),
        .vga_hs(vga_hs), .vga_vs(vga_vs)
    );

    always #5  clk100 = ~clk100;          // 100 MHz
    always #20 pclk   = ~pclk;            // 25 MHz camera pixel clock

    // ---------------- the fake scene ----------------
    // dark left (x<60), lighter right, plus a 40x40 white square at (rx0, 20..59)
    function [15:0] scene(input integer x, input integer y, input integer rx0);
        begin
            if (x >= rx0 && x < rx0 + 40 && y >= 20 && y < 60) scene = 16'hFFFF;
            else if (x >= 60)                                  scene = 16'h4A49;
            else                                               scene = 16'h0000;
        end
    endfunction

    // ---------------- fake OV7670: one frame ----------------
    integer fx, fy;
    task send_frame(input integer rx0);
        reg [15:0] p;
        begin
            @(negedge pclk); vsync = 1;                 // frame start
            repeat (3*784)  @(negedge pclk);
            vsync = 0;
            repeat (17*784) @(negedge pclk);
            for (fy = 0; fy < NLINES; fy = fy + 1) begin
                for (fx = 0; fx < 320; fx = fx + 1) begin
                    p = scene(fx, fy, rx0);
                    @(negedge pclk); href = 1; cam_d = p[15:8];   // high byte
                    @(negedge pclk);           cam_d = p[7:0];    // low byte
                end
                @(negedge pclk); href = 0; cam_d = 0;             // end of line
                repeat (143) @(negedge pclk);
            end
            repeat (5*784) @(negedge pclk);
        end
    endtask

    // ---------------- helpers to look inside the buffers ----------------
    // edge buffer holds pixel (x,y) at address y*320 + x + 321
    // motion buffer holds pixel (x,y) at address y*320 + x + 963
    function edge_at(input integer x, input integer y);
        edge_at = dut.u_edge_buf.mem[y*320 + x + 321];
    endfunction
    function mot_at(input integer x, input integer y);
        mot_at = dut.u_mot_buf.mem[y*320 + x + 963];
    endfunction

    integer errors = 0;
    task check(input [8*40:1] name, input got, input expected);
        begin
            if (got === expected) $display("PASS  %0s", name);
            else begin
                $display("FAIL  %0s  (got %b, expected %b)", name, got, expected);
                errors = errors + 1;
            end
        end
    endtask

    // ---------------- optional: save VGA pictures ----------------
    reg [11:0] snap [0:127999];           // 640 x 200 pixels
    integer    snap_n;
    reg        snapping = 0;
    always @(posedge dut.clk25)
        if (snapping && dut.vga_video_on_d) begin
            snap[snap_n] = {vga_r, vga_g, vga_b};
            snap_n = snap_n + 1;
            if (snap_n == 128000) snapping = 0;
        end

    task grab_frame;
        begin
            wait (dut.vga_vcount == 10'd0 && dut.vga_hcount == 10'd0);
            @(posedge dut.clk25);
            snap_n = 0; snapping = 1;
            wait (snapping == 0);
        end
    endtask

    task save_ppm(input integer mode);
        integer fd, k;
        reg [11:0] w;
        begin
            case (mode)
                0:       fd = $fopen("vga_normal.ppm", "w");
                1:       fd = $fopen("vga_edges.ppm",  "w");
                default: fd = $fopen("vga_motion.ppm", "w");
            endcase
            $fwrite(fd, "P3\n640 200\n255\n");
            for (k = 0; k < 128000; k = k + 1) begin
                w = snap[k];
                $fwrite(fd, "%0d %0d %0d\n", w[11:8]*17, w[7:4]*17, w[3:0]*17);
            end
            $fclose(fd);
        end
    endtask

    // ---------------- main test ----------------
    integer i;
    initial begin
        // start all memories at 0 (avoids unknown 'X' values in simulation)
        for (i = 0; i < 76800; i = i + 1) dut.u_fb.mem[i] = 16'h0000;
        for (i = 0; i < 77824; i = i + 1) begin
            dut.u_edge_buf.mem[i] = 1'b0;
            dut.u_obj_buf.mem[i]  = 1'b0;
            dut.u_mot_buf.mem[i]  = 1'b0;
        end

        #500 btn_rst = 0;
        #2000;

        send_frame(100);                  // frame 1: square at x = 100
        send_frame(130);                  // frame 2: square moved to x = 130
        #5000;

        $display("---- results (frame 2) ----");
        // edge buffer
        check("edge: rect left boundary",    edge_at(129,40) | edge_at(130,40), 1'b1);
        check("edge: rect right boundary",   edge_at(169,40) | edge_at(170,40), 1'b1);
        check("edge: rect interior empty",   edge_at(150,40), 1'b0);
        check("edge: static step at x=60",   edge_at(59,80)  | edge_at(60,80),  1'b1);
        check("edge: flat background empty", edge_at(200,80), 1'b0);
        // motion buffer
        check("motion: old square area",     mot_at(115,40), 1'b1);
        check("motion: new square area",     mot_at(155,40), 1'b1);
        check("motion: grown by 2 px",       mot_at(98,40),  1'b1);
        check("motion: not beyond growth",   mot_at(96,40),  1'b0);
        check("motion: overlap not flagged", mot_at(135,40), 1'b0);
        check("motion: static area empty",   mot_at(30,80) | mot_at(60,80), 1'b0);
        // what the VGA shows in SW6 mode = edge AND motion
        check("moving edge: right boundary",
              (edge_at(169,40) & mot_at(169,40)) | (edge_at(170,40) & mot_at(170,40)), 1'b1);
        check("moving edge: left boundary",
              (edge_at(129,40) & mot_at(129,40)) | (edge_at(130,40) & mot_at(130,40)), 1'b1);
        check("moving edge: static step gone",
              (edge_at(59,80) & mot_at(59,80)) | (edge_at(60,80) & mot_at(60,80)), 1'b0);
        check("moving edge: no ghost at x=100", edge_at(100,40) & mot_at(100,40), 1'b0);

        if (DUMP_VGA) begin
            $display("saving VGA pictures (slow)...");
            sw_edge = 0; sw_motion = 0; grab_frame; save_ppm(0);   // normal view
            sw_edge = 1;                grab_frame; save_ppm(1);   // edge view
            sw_edge = 0; sw_motion = 1; grab_frame; save_ppm(2);   // motion outline
        end

        $display("DONE: %0d error(s)", errors);
        $finish;
    end
endmodule
