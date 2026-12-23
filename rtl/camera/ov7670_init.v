// SCCB register writer for the OV7670 (write-only, ~100 kHz).
// Each bit = 4 ticks of 2.5 us: data only changes while SIOC is low.
// The 9th "ACK" bit of every byte is released and sampled -> sccb_nack goes
// high (sticky) if the camera ever fails to answer.
//
// Configures: QVGA (320x240), RGB565 output, full output range, using the
// full tested OmniVision-style register set (gamma, AGC/AEC, white balance,
// RGB colour matrix) so the picture is not flat/hazy.
module ov7670_init (
    input  wire clk100,
    input  wire rst,
    input  wire colorbar,      // 1 = camera draws its own color-bar test pattern
    output reg  sioc,
    inout  wire siod,
    output reg  config_done,
    output reg  sccb_busy,
    output reg  sccb_nack      // 1 = camera did NOT acknowledge at least one byte
);
    localparam [7:0] ID = 8'h42;   // OV7670 write address
    localparam       ROM_LEN = 161;

    // {register, value}: tested OmniVision-style setup for QVGA (320x240),
    // RGB565 output, full range. Includes gamma, AGC/AEC, white balance and
    // colour matrix for RGB output (the matrix differs from YUV output).
    function [15:0] rom_data;
        input [7:0] i;
        input       cb;   // color-bar test pattern requested
        case (i)
            8'd0: rom_data = 16'h12_80; // COM7: soft reset (long wait after)
            8'd1: rom_data = cb ? 16'h12_16 : 16'h12_14; // COM7: QVGA + RGB (+ color-bar bit when SW0 up)
            8'd2: rom_data = 16'h11_01; // CLKRC: PCLK = XCLK/2 (must come after COM7 in RGB mode)
            8'd3: rom_data = 16'h3A_04; // TSLB
            8'd4: rom_data = 16'h17_14; // HSTART
            8'd5: rom_data = 16'h18_02; // HSTOP
            8'd6: rom_data = 16'h32_A4; // HREF
            8'd7: rom_data = 16'h19_03; // VSTART
            8'd8: rom_data = 16'h1A_7B; // VSTOP
            8'd9: rom_data = 16'h03_0A; // VREF
            8'd10: rom_data = 16'h0C_00; // COM3
            8'd11: rom_data = 16'h3E_00; // COM14
            8'd12: rom_data = 16'h70_3A; // scaling XSC
            8'd13: rom_data = 16'h71_35; // scaling YSC
            8'd14: rom_data = 16'h72_11; // scaling DCW
            8'd15: rom_data = 16'h73_F0; // scaling PCLK div
            8'd16: rom_data = 16'hA2_02; // scaling PCLK delay
            8'd17: rom_data = 16'h15_00; // COM10
            8'd18: rom_data = 16'h7A_20; // gamma
            8'd19: rom_data = 16'h7B_10; // gamma
            8'd20: rom_data = 16'h7C_1E; // gamma
            8'd21: rom_data = 16'h7D_35; // gamma
            8'd22: rom_data = 16'h7E_5A; // gamma
            8'd23: rom_data = 16'h7F_69; // gamma
            8'd24: rom_data = 16'h80_76; // gamma
            8'd25: rom_data = 16'h81_80; // gamma
            8'd26: rom_data = 16'h82_88; // gamma
            8'd27: rom_data = 16'h83_8F; // gamma
            8'd28: rom_data = 16'h84_96; // gamma
            8'd29: rom_data = 16'h85_A3; // gamma
            8'd30: rom_data = 16'h86_AF; // gamma
            8'd31: rom_data = 16'h87_C4; // gamma
            8'd32: rom_data = 16'h88_D7; // gamma
            8'd33: rom_data = 16'h89_E8; // gamma
            8'd34: rom_data = 16'h13_E0; // COM8: AGC/AEC off while tuning
            8'd35: rom_data = 16'h00_00; // GAIN
            8'd36: rom_data = 16'h10_00; // AECH
            8'd37: rom_data = 16'h0D_40; // COM4
            8'd38: rom_data = 16'h14_38; // COM9: 16x gain ceiling (RGB565)
            8'd39: rom_data = 16'hA5_05; // BD50MAX
            8'd40: rom_data = 16'hAB_07; // BD60MAX
            8'd41: rom_data = 16'h24_95; // AEW
            8'd42: rom_data = 16'h25_33; // AEB
            8'd43: rom_data = 16'h26_E3; // VPT
            8'd44: rom_data = 16'h9F_78; // HAECC1
            8'd45: rom_data = 16'hA0_68; // HAECC2
            8'd46: rom_data = 16'hA1_03; // magic
            8'd47: rom_data = 16'hA6_D8; // HAECC3
            8'd48: rom_data = 16'hA7_D8; // HAECC4
            8'd49: rom_data = 16'hA8_F0; // HAECC5
            8'd50: rom_data = 16'hA9_90; // HAECC6
            8'd51: rom_data = 16'hAA_94; // HAECC7
            8'd52: rom_data = 16'h13_E5; // COM8: AGC + AEC on
            8'd53: rom_data = 16'h0E_61; // tuning
            8'd54: rom_data = 16'h0F_4B; // tuning
            8'd55: rom_data = 16'h16_02; // tuning
            8'd56: rom_data = 16'h1E_07; // tuning
            8'd57: rom_data = 16'h21_02; // tuning
            8'd58: rom_data = 16'h22_91; // tuning
            8'd59: rom_data = 16'h29_07; // tuning
            8'd60: rom_data = 16'h33_0B; // tuning
            8'd61: rom_data = 16'h35_0B; // tuning
            8'd62: rom_data = 16'h37_1D; // tuning
            8'd63: rom_data = 16'h38_71; // tuning
            8'd64: rom_data = 16'h39_2A; // tuning
            8'd65: rom_data = 16'h3C_78; // tuning
            8'd66: rom_data = 16'h4D_40; // tuning
            8'd67: rom_data = 16'h4E_20; // tuning
            8'd68: rom_data = 16'h69_00; // tuning
            8'd69: rom_data = 16'h6B_4A; // tuning
            8'd70: rom_data = 16'h74_10; // tuning
            8'd71: rom_data = 16'h8D_4F; // tuning
            8'd72: rom_data = 16'h8E_00; // tuning
            8'd73: rom_data = 16'h8F_00; // tuning
            8'd74: rom_data = 16'h90_00; // tuning
            8'd75: rom_data = 16'h91_00; // tuning
            8'd76: rom_data = 16'h96_00; // tuning
            8'd77: rom_data = 16'h9A_00; // tuning
            8'd78: rom_data = 16'hB0_84; // tuning
            8'd79: rom_data = 16'hB1_0C; // tuning
            8'd80: rom_data = 16'hB2_0E; // tuning
            8'd81: rom_data = 16'hB3_82; // tuning
            8'd82: rom_data = 16'hB8_0A; // tuning
            8'd83: rom_data = 16'h43_0A; // white balance
            8'd84: rom_data = 16'h44_F0; // white balance
            8'd85: rom_data = 16'h45_34; // white balance
            8'd86: rom_data = 16'h46_58; // white balance
            8'd87: rom_data = 16'h47_28; // white balance
            8'd88: rom_data = 16'h48_3A; // white balance
            8'd89: rom_data = 16'h59_88; // white balance
            8'd90: rom_data = 16'h5A_88; // white balance
            8'd91: rom_data = 16'h5B_44; // white balance
            8'd92: rom_data = 16'h5C_67; // white balance
            8'd93: rom_data = 16'h5D_49; // white balance
            8'd94: rom_data = 16'h5E_0E; // white balance
            8'd95: rom_data = 16'h6C_0A; // white balance
            8'd96: rom_data = 16'h6D_55; // white balance
            8'd97: rom_data = 16'h6E_11; // white balance
            8'd98: rom_data = 16'h6F_9F; // white balance
            8'd99: rom_data = 16'h6A_40; // white balance
            8'd100: rom_data = 16'h01_40; // white balance
            8'd101: rom_data = 16'h02_60; // white balance
            8'd102: rom_data = 16'h13_E7; // COM8: AGC + AEC + AWB on
            8'd103: rom_data = 16'h4F_B3; // colour matrix (RGB)
            8'd104: rom_data = 16'h50_B3; // colour matrix (RGB)
            8'd105: rom_data = 16'h51_00; // colour matrix (RGB)
            8'd106: rom_data = 16'h52_3D; // colour matrix (RGB)
            8'd107: rom_data = 16'h53_A7; // colour matrix (RGB)
            8'd108: rom_data = 16'h54_E4; // colour matrix (RGB)
            8'd109: rom_data = 16'h58_9E; // colour matrix (RGB)
            8'd110: rom_data = 16'h41_08; // image tuning
            8'd111: rom_data = 16'h3F_00; // image tuning
            8'd112: rom_data = 16'h75_05; // image tuning
            8'd113: rom_data = 16'h76_E1; // image tuning
            8'd114: rom_data = 16'h4C_00; // image tuning
            8'd115: rom_data = 16'h77_01; // image tuning
            8'd116: rom_data = 16'h3D_C0; // image tuning
            8'd117: rom_data = 16'h4B_09; // image tuning
            8'd118: rom_data = 16'hC9_60; // image tuning
            8'd119: rom_data = 16'h41_38; // image tuning
            8'd120: rom_data = 16'h56_40; // image tuning
            8'd121: rom_data = 16'h34_11; // image tuning
            8'd122: rom_data = 16'h3B_12; // image tuning
            8'd123: rom_data = 16'hA4_88; // image tuning
            8'd124: rom_data = 16'h96_00; // image tuning
            8'd125: rom_data = 16'h97_30; // image tuning
            8'd126: rom_data = 16'h98_20; // image tuning
            8'd127: rom_data = 16'h99_30; // image tuning
            8'd128: rom_data = 16'h9A_84; // image tuning
            8'd129: rom_data = 16'h9B_29; // image tuning
            8'd130: rom_data = 16'h9C_03; // image tuning
            8'd131: rom_data = 16'h9D_4C; // image tuning
            8'd132: rom_data = 16'h9E_3F; // image tuning
            8'd133: rom_data = 16'h78_04; // image tuning
            8'd134: rom_data = 16'h79_01; // mux select
            8'd135: rom_data = 16'hC8_F0; // mux value
            8'd136: rom_data = 16'h79_0F; // mux select
            8'd137: rom_data = 16'hC8_00; // mux value
            8'd138: rom_data = 16'h79_10; // mux select
            8'd139: rom_data = 16'hC8_7E; // mux value
            8'd140: rom_data = 16'h79_0A; // mux select
            8'd141: rom_data = 16'hC8_80; // mux value
            8'd142: rom_data = 16'h79_0B; // mux select
            8'd143: rom_data = 16'hC8_01; // mux value
            8'd144: rom_data = 16'h79_0C; // mux select
            8'd145: rom_data = 16'hC8_0F; // mux value
            8'd146: rom_data = 16'h79_0D; // mux select
            8'd147: rom_data = 16'hC8_20; // mux value
            8'd148: rom_data = 16'h79_09; // mux select
            8'd149: rom_data = 16'hC8_80; // mux value
            8'd150: rom_data = 16'h79_02; // mux select
            8'd151: rom_data = 16'hC8_C0; // mux value
            8'd152: rom_data = 16'h79_03; // mux select
            8'd153: rom_data = 16'hC8_40; // mux value
            8'd154: rom_data = 16'h79_05; // mux select
            8'd155: rom_data = 16'hC8_30; // mux value
            8'd156: rom_data = 16'h79_26; // mux select
            8'd157: rom_data = 16'h8C_00; // RGB444 off
            8'd158: rom_data = 16'h04_00; // COM1
            8'd159: rom_data = 16'h40_D0; // COM15: RGB565, full range 00-FF
            8'd160: rom_data = cb ? 16'h42_08 : 16'h42_00; // COM17: DSP color bar on/off
            default: rom_data = 16'hFF_FF;
        endcase
    endfunction

    // ---- 2.5 us tick ----
    reg [7:0] tick_cnt;
    wire tick = (tick_cnt == 8'd249);
    always @(posedge clk100) begin
        if (rst) tick_cnt <= 8'd0;
        else     tick_cnt <= tick ? 8'd0 : tick_cnt + 1'b1;
    end

    localparam S_PWRWAIT = 3'd0, S_START = 3'd1, S_BITS = 3'd2,
               S_STOP    = 3'd3, S_WAIT  = 3'd4, S_DONE = 3'd5;

    reg [2:0]  state;
    reg [1:0]  phase;
    reg [4:0]  bitn;
    reg [7:0]  rom_idx;
    reg [26:0] frame;
    reg [13:0] wait_cnt;
    reg        sda, drive;

    assign siod = drive ? sda : 1'bz;

    // Switch is synchronized, then sampled only during the power-up wait,
    // so all register writes in one config run use the same value.
    reg cb_s1, cb_s2, cb_lat;
    always @(posedge clk100) begin
        cb_s1 <= colorbar;
        cb_s2 <= cb_s1;
        if (state == S_PWRWAIT) cb_lat <= cb_s2;
    end

    wire [15:0] rom_word = rom_data(rom_idx, cb_lat);
    wire        is_ack   = (bitn == 5'd8) || (bitn == 5'd17) || (bitn == 5'd26);

    always @(posedge clk100) begin
        if (rst) begin
            state <= S_PWRWAIT; phase <= 2'd0; bitn <= 5'd0; rom_idx <= 8'd0;
            frame <= 27'd0; wait_cnt <= 14'd0;
            sioc <= 1'b1; sda <= 1'b1; drive <= 1'b1;
            config_done <= 1'b0; sccb_busy <= 1'b1; sccb_nack <= 1'b0;
        end else if (tick) begin
            case (state)
                // ~20 ms for the camera to wake up after reset
                S_PWRWAIT: begin
                    sioc <= 1'b1; sda <= 1'b1; drive <= 1'b1;
                    if (wait_cnt == 14'd8000) begin
                        wait_cnt <= 14'd0;
                        frame    <= {ID, 1'b1, rom_word[15:8], 1'b1, rom_word[7:0], 1'b1};
                        phase    <= 2'd0;
                        state    <= S_START;
                    end else wait_cnt <= wait_cnt + 1'b1;
                end

                S_START: begin
                    case (phase)
                        2'd0: begin sioc <= 1'b1; sda <= 1'b1; drive <= 1'b1; phase <= 2'd1; end
                        2'd1: begin sda <= 1'b0;  phase <= 2'd2; end   // start condition
                        2'd2: begin sioc <= 1'b0; phase <= 2'd3; end
                        2'd3: begin bitn <= 5'd0; phase <= 2'd0; state <= S_BITS; end
                    endcase
                end

                S_BITS: begin
                    case (phase)
                        2'd0: begin // SIOC is low here -> safe to change data
                            sioc <= 1'b0;
                            if (is_ack) drive <= 1'b0;             // release for camera ACK
                            else begin drive <= 1'b1; sda <= frame[26]; end
                            phase <= 2'd1;
                        end
                        2'd1: begin sioc <= 1'b1; phase <= 2'd2; end
                        2'd2: begin
                            if (is_ack && siod) sccb_nack <= 1'b1; // ACK should be low
                            phase <= 2'd3;
                        end
                        2'd3: begin
                            sioc  <= 1'b0;
                            frame <= {frame[25:0], 1'b0};
                            phase <= 2'd0;
                            // release SDA as SCL falls, before the camera drives its ACK
                            if (bitn == 5'd7 || bitn == 5'd16 || bitn == 5'd25) drive <= 1'b0;
                            if (bitn == 5'd26) state <= S_STOP;
                            else bitn <= bitn + 1'b1;
                        end
                    endcase
                end

                S_STOP: begin
                    case (phase)
                        2'd0: begin sioc <= 1'b0; drive <= 1'b1; sda <= 1'b0; phase <= 2'd1; end
                        2'd1: begin sioc <= 1'b1; phase <= 2'd2; end
                        2'd2: begin sda <= 1'b1;  phase <= 2'd3; end   // stop condition
                        2'd3: begin
                            phase <= 2'd0;
                            if (rom_idx == ROM_LEN - 1) state <= S_DONE;
                            else begin rom_idx <= rom_idx + 1'b1; wait_cnt <= 14'd0; state <= S_WAIT; end
                        end
                    endcase
                end

                // short gap between writes; ~10 ms after the reset write (rom_idx==1)
                S_WAIT: begin
                    if (wait_cnt == ((rom_idx == 8'd1) ? 14'd4000 : 14'd4)) begin
                        wait_cnt <= 14'd0;
                        frame    <= {ID, 1'b1, rom_word[15:8], 1'b1, rom_word[7:0], 1'b1};
                        phase    <= 2'd0;
                        state    <= S_START;
                    end else wait_cnt <= wait_cnt + 1'b1;
                end

                S_DONE: begin
                    config_done <= 1'b1; sccb_busy <= 1'b0;
                    sioc <= 1'b1; drive <= 1'b1; sda <= 1'b1;
                end

                default: state <= S_PWRWAIT;
            endcase
        end
    end
endmodule
