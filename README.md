# Basys 3 + OV7670 Real-Time Vision Pipeline

A real-time image-processing system written in **Verilog** for the **Digilent Basys 3 (Artix-7)**.
Pixels from an **OV7670** camera are processed on the fly in hardware and shown on a **VGA monitor**.

## Features

- **Live camera view**: RGB565 capture (320x240), shown 2x2 on 640x480 VGA
- **Sobel edge detection**: streaming 3x3 window with line buffers, adjustable threshold
- **Color-object outline**: picks red/green/blue, cleans noise, draws a 1-pixel contour of the object
- **Moving-object outline**: frame differencing + noise removal + stencil over the Sobel edges, so only the edges of moving things are drawn
- **No extra frame buffer for motion**: the previous frame is read from the main frame buffer just before it is overwritten (read-first BRAM port)

## How it works

```
                      +--> edge_pipe -----> edge_buf --+
OV7670 --> capture ---+--> obj_outline ---> obj_buf  ---+--> output mux --> VGA
              |       +--> motion_pipe ---> mot_buf  ---+
              v
         framebuffer (also gives the previous frame to motion_pipe)
```

| Block | What it does |
|---|---|
| `ov7670_init` | Configures the camera over SCCB (QVGA, RGB565) |
| `ov7670_capture_rgb` | Joins 2 camera bytes into one RGB565 pixel, produces `pixel_valid` and x/y |
| `framebuffer` | Dual-clock BRAM (camera side 100 MHz, VGA side 25 MHz) with a read-first port for the previous frame |
| `window3x3` | Slides a 3x3 window over the pixel stream using two line buffers (reused with 1-bit and 8-bit pixels) |
| `sobel` | 3-stage pipelined Sobel (|Gx|+|Gy|) with threshold |
| `edge_pipe` | RGB565 to gray, window, Sobel, writes a 1-bit edge map |
| `obj_outline` | Color mask, 3x3 majority clean-up, contour extraction |
| `motion_pipe` | Frame difference, noise removal, 2x growth, writes a 1-bit motion mask |
| `edge_buf` | 1-bit dual-clock buffer used for all three maps |
| `vga_timing` | 640x480 @ 60 Hz timing |

## Switch map

| Switch | Function |
|---|---|
| SW0 | Camera color-bar test pattern (press reset after flipping) |
| SW1 | Edge view |
| SW2, SW3 | Color to track: `00` red, `01` green, `10` blue |
| SW4 | Color-object outline on |
| SW5 | Draw outline over the live picture (down = outline only on black) |
| SW6 | Moving-object outline mode |
| SW8 to SW15 | Edge threshold (try `00010011`) |

LEDs: LED0 = camera configured, LED1 = frame toggle, LED2 = pixels streaming, LED3 = SCCB NACK.

## Hardware

- Digilent Basys 3 (XC7A35T)
- OV7670 camera module (Pmod JB and JC)
- VGA monitor

| OV7670 | Basys 3 pin | OV7670 | Basys 3 pin |
|---|---|---|---|
| D0..D7 | K17, M18, N17, P18, L17, M19, P17, R18 | XCLK | B16 |
| HREF | A14 | SCL (SIOC) | A15 |
| PCLK | A16 | SDA (SIOD) | A17 |
| VSYNC | B15 | RESET / PWDN | C15 / C16 |

## Build

1. Create a new Vivado project for part `xc7a35tcpg236-1` (Basys 3).
2. Add everything in `rtl/` as design sources and set `top` as the top module.
3. Add `constraints/image_processing.xdc` as the constraints file.
4. Add everything in `sim/` as simulation sources.
5. Run Synthesis, Implementation, Generate Bitstream, then program the board.

## Simulation

`sim/tb_top.v` is a full-system testbench with a **fake OV7670** (real PCLK/HREF/VSYNC timing). It sends two frames with a square that moves, then checks the edge map, the motion mask and the combined moving-edge result.

1. Set `tb_top` as the simulation top, then Run Behavioral Simulation and Run All.
2. The Tcl console lists `PASS`/`FAIL` lines and ends with `DONE: 0 error(s)`.
3. Set `DUMP_VGA = 1` to also save the VGA output as `.ppm` pictures.

Module-level testbenches: `tb_window3x3`, `tb_sobel`, `tb_obj_outline`, `tb_motion_pipe`.

## Status

| Item | State |
|---|---|
| Edge, color-outline and motion logic | Verified in simulation |
| Camera to VGA path | Color-bar pattern displayed on the board in an earlier project |
| New processing blocks on real hardware with live camera | **Not tested yet** (camera unavailable) |

## Known issues / notes

- Live camera picture was still blurry in the earlier project. This looks like a camera setting or focus issue and is not solved yet. Edge and motion quality depend on a sharp image.
- In the top-level simulation, the VGA output nets show `X` (undefined). The buffer checks pass, but this is still being investigated.
- Block RAM use is close to the Basys 3 limit (estimated 47 of 50 tiles). Check *Report Utilization* if you add more buffers, or remove the `mark_debug` probes.
- Motion detection uses frame differencing. Slow motion gives a partial outline, and uniform objects show only their boundary.
- The processed maps are shifted a few pixels internally. This is compensated by offsetting the read addresses (+321, +642, +963).

## Roadmap

Planned FPGA projects: Ethernet MAC/UDP stack, AXI-based SoC with custom peripheral, hardware accelerator (matrix multiply) with benchmark, high-speed serial link with BER test.

## Author

Urvika Jadiya

## License

MIT, see `LICENSE`.
