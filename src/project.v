/*
 * Magic 8-ball on an SSD1306 128x64 SPI OLED
 *
 * Press the button: the screen flashes "THINKING..." and then shows a random
 * answer in 2x-size text. Every byte is computed on the fly while it is sent,
 * so no frame buffer is needed.
 *
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_shuojiee_magic8 (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  // =================================================================
  // Character codes: A..Z = 1..26 (ASCII - 64), space = 0, '.' = 28
  // =================================================================
  localparam [4:0] __ = 5'd0,  _A = 5'd1,  _B = 5'd2,  _E = 5'd5,  _G = 5'd7,
                   _H = 5'd8,  _I = 5'd9,  _K = 5'd11, _L = 5'd12, _M = 5'd13,
                   _N = 5'd14, _O = 5'd15, _R = 5'd18, _S = 5'd19, _T = 5'd20,
                   _U = 5'd21, _Y = 5'd25, _DOT = 5'd28;

  // 5x7 font as column bytes: {char, column} -> 7 pixels, bit 0 = top
  // (the SSD1306 stores 8 vertical pixels per byte, so columns map directly)
  function [6:0] font_col(input [4:0] c, input [2:0] x);
    case ({c, x})
      {_A,3'd0}: font_col = 7'h7E; {_A,3'd1}: font_col = 7'h09; {_A,3'd2}: font_col = 7'h09; {_A,3'd3}: font_col = 7'h09; {_A,3'd4}: font_col = 7'h7E;
      {_B,3'd0}: font_col = 7'h7F; {_B,3'd1}: font_col = 7'h49; {_B,3'd2}: font_col = 7'h49; {_B,3'd3}: font_col = 7'h49; {_B,3'd4}: font_col = 7'h36;
      {_E,3'd0}: font_col = 7'h7F; {_E,3'd1}: font_col = 7'h49; {_E,3'd2}: font_col = 7'h49; {_E,3'd3}: font_col = 7'h49; {_E,3'd4}: font_col = 7'h41;
      {_G,3'd0}: font_col = 7'h3E; {_G,3'd1}: font_col = 7'h41; {_G,3'd2}: font_col = 7'h49; {_G,3'd3}: font_col = 7'h49; {_G,3'd4}: font_col = 7'h7A;
      {_H,3'd0}: font_col = 7'h7F; {_H,3'd1}: font_col = 7'h08; {_H,3'd2}: font_col = 7'h08; {_H,3'd3}: font_col = 7'h08; {_H,3'd4}: font_col = 7'h7F;
      {_I,3'd1}: font_col = 7'h41; {_I,3'd2}: font_col = 7'h7F; {_I,3'd3}: font_col = 7'h41;
      {_K,3'd0}: font_col = 7'h7F; {_K,3'd1}: font_col = 7'h08; {_K,3'd2}: font_col = 7'h14; {_K,3'd3}: font_col = 7'h22; {_K,3'd4}: font_col = 7'h41;
      {_L,3'd0}: font_col = 7'h7F; {_L,3'd1}: font_col = 7'h40; {_L,3'd2}: font_col = 7'h40; {_L,3'd3}: font_col = 7'h40; {_L,3'd4}: font_col = 7'h40;
      {_M,3'd0}: font_col = 7'h7F; {_M,3'd1}: font_col = 7'h02; {_M,3'd2}: font_col = 7'h0C; {_M,3'd3}: font_col = 7'h02; {_M,3'd4}: font_col = 7'h7F;
      {_N,3'd0}: font_col = 7'h7F; {_N,3'd1}: font_col = 7'h02; {_N,3'd2}: font_col = 7'h04; {_N,3'd3}: font_col = 7'h08; {_N,3'd4}: font_col = 7'h7F;
      {_O,3'd0}: font_col = 7'h3E; {_O,3'd1}: font_col = 7'h41; {_O,3'd2}: font_col = 7'h41; {_O,3'd3}: font_col = 7'h41; {_O,3'd4}: font_col = 7'h3E;
      {_R,3'd0}: font_col = 7'h7F; {_R,3'd1}: font_col = 7'h09; {_R,3'd2}: font_col = 7'h19; {_R,3'd3}: font_col = 7'h29; {_R,3'd4}: font_col = 7'h46;
      {_S,3'd0}: font_col = 7'h46; {_S,3'd1}: font_col = 7'h49; {_S,3'd2}: font_col = 7'h49; {_S,3'd3}: font_col = 7'h49; {_S,3'd4}: font_col = 7'h31;
      {_T,3'd0}: font_col = 7'h01; {_T,3'd1}: font_col = 7'h01; {_T,3'd2}: font_col = 7'h7F; {_T,3'd3}: font_col = 7'h01; {_T,3'd4}: font_col = 7'h01;
      {_U,3'd0}: font_col = 7'h3F; {_U,3'd1}: font_col = 7'h40; {_U,3'd2}: font_col = 7'h40; {_U,3'd3}: font_col = 7'h40; {_U,3'd4}: font_col = 7'h3F;
      {_Y,3'd0}: font_col = 7'h03; {_Y,3'd1}: font_col = 7'h04; {_Y,3'd2}: font_col = 7'h78; {_Y,3'd3}: font_col = 7'h04; {_Y,3'd4}: font_col = 7'h03;
      {_DOT,3'd2}: font_col = 7'h40;
      default: font_col = 7'h00;
    endcase
  endfunction

  // =================================================================
  // Messages: up to 2 lines x 10 characters, centred
  //   0..6 = answers, 7 = idle, 8 = shaking
  // =================================================================
  function [4:0] msg_char(input [3:0] m, input line, input [3:0] i);
    reg [4:0] c;
    begin
      c = __;
      case ({m, line})
      {4'd0,1'b0}: case (i)  // "YES"
               4'd3: c = _Y; 4'd4: c = _E; 4'd5: c = _S;
               default: c = __;
             endcase
      {4'd1,1'b0}: case (i)  // "NO"
               4'd4: c = _N; 4'd5: c = _O;
               default: c = __;
             endcase
      {4'd2,1'b0}: case (i)  // "MAYBE"
               4'd2: c = _M; 4'd3: c = _A; 4'd4: c = _Y; 4'd5: c = _B; 4'd6: c = _E;
               default: c = __;
             endcase
      {4'd3,1'b0}: case (i)  // "O HELL"
               4'd2: c = _O; 4'd4: c = _H; 4'd5: c = _E; 4'd6: c = _L; 4'd7: c = _L;
               default: c = __;
             endcase
      {4'd3,1'b1}: case (i)  // "NAUH"
               4'd3: c = _N; 4'd4: c = _A; 4'd5: c = _U; 4'd6: c = _H;
               default: c = __;
             endcase
      {4'd4,1'b0}: case (i)  // "TRUST ME"
               4'd1: c = _T; 4'd2: c = _R; 4'd3: c = _U; 4'd4: c = _S; 4'd5: c = _T; 4'd7: c = _M; 4'd8: c = _E;
               default: c = __;
             endcase
      {4'd4,1'b1}: case (i)  // "BRO"
               4'd3: c = _B; 4'd4: c = _R; 4'd5: c = _O;
               default: c = __;
             endcase
      {4'd5,1'b0}: case (i)  // "SAY REAL"
               4'd1: c = _S; 4'd2: c = _A; 4'd3: c = _Y; 4'd5: c = _R; 4'd6: c = _E; 4'd7: c = _A; 4'd8: c = _L;
               default: c = __;
             endcase
      {4'd5,1'b1}: case (i)  // "GREY SEAL"
               4'd0: c = _G; 4'd1: c = _R; 4'd2: c = _E; 4'd3: c = _Y; 4'd5: c = _S; 4'd6: c = _E; 4'd7: c = _A; 4'd8: c = _L;
               default: c = __;
             endcase
      {4'd6,1'b0}: case (i)  // "ASK AGAIN"
               4'd0: c = _A; 4'd1: c = _S; 4'd2: c = _K; 4'd4: c = _A; 4'd5: c = _G; 4'd6: c = _A; 4'd7: c = _I; 4'd8: c = _N;
               default: c = __;
             endcase
      {4'd7,1'b0}: case (i)  // "ASK ME"
               4'd2: c = _A; 4'd3: c = _S; 4'd4: c = _K; 4'd6: c = _M; 4'd7: c = _E;
               default: c = __;
             endcase
      {4'd7,1'b1}: case (i)  // "ANYTHING"
               4'd1: c = _A; 4'd2: c = _N; 4'd3: c = _Y; 4'd4: c = _T; 4'd5: c = _H; 4'd6: c = _I; 4'd7: c = _N; 4'd8: c = _G;
               default: c = __;
             endcase
      {4'd8,1'b0}: case (i)  // "THINKING"
               4'd1: c = _T; 4'd2: c = _H; 4'd3: c = _I; 4'd4: c = _N; 4'd5: c = _K; 4'd6: c = _I; 4'd7: c = _N; 4'd8: c = _G;
               default: c = __;
             endcase
      {4'd8,1'b1}: case (i)  // "..."
               4'd3: c = _DOT; 4'd4: c = _DOT; 4'd5: c = _DOT;
               default: c = __;
             endcase
        default: c = __;
      endcase
      msg_char = c;
    end
  endfunction

  function two_lines(input [3:0] m);
    two_lines = (m == 4'd3) || (m == 4'd4) || (m == 4'd5) || (m == 4'd7) || (m == 4'd8);
  endfunction

  // =================================================================
  // SSD1306 power-on command list (128x64, internal charge pump,
  // horizontal addressing so the whole screen streams as 1024 bytes)
  // =================================================================
  localparam INIT_LEN = 31;
  function [7:0] init_byte(input [4:0] i);
    case (i)
      5'd0:  init_byte = 8'hAE;  // display off
      5'd1:  init_byte = 8'hD5;  // clock divide
      5'd2:  init_byte = 8'h80;
      5'd3:  init_byte = 8'hA8;  // multiplex ratio = 64
      5'd4:  init_byte = 8'h3F;
      5'd5:  init_byte = 8'hD3;  // display offset = 0
      5'd6:  init_byte = 8'h00;
      5'd7:  init_byte = 8'h40;  // start line = 0
      5'd8:  init_byte = 8'h8D;  // charge pump on
      5'd9:  init_byte = 8'h14;
      5'd10: init_byte = 8'h20;  // horizontal addressing mode
      5'd11: init_byte = 8'h00;
      5'd12: init_byte = 8'hA1;  // segment remap
      5'd13: init_byte = 8'hC8;  // COM scan direction
      5'd14: init_byte = 8'hDA;  // COM pins config
      5'd15: init_byte = 8'h12;
      5'd16: init_byte = 8'h81;  // contrast
      5'd17: init_byte = 8'hCF;
      5'd18: init_byte = 8'hD9;  // pre-charge
      5'd19: init_byte = 8'hF1;
      5'd20: init_byte = 8'hDB;  // VCOMH level
      5'd21: init_byte = 8'h40;
      5'd22: init_byte = 8'hA4;  // show RAM contents
      5'd23: init_byte = 8'hA6;  // normal (not inverted)
      5'd24: init_byte = 8'h21;  // column range 0..127
      5'd25: init_byte = 8'h00;
      5'd26: init_byte = 8'h7F;
      5'd27: init_byte = 8'h22;  // page range 0..7
      5'd28: init_byte = 8'h00;
      5'd29: init_byte = 8'h07;
      default: init_byte = 8'hAF;  // 30: display on
    endcase
  endfunction

  // =================================================================
  // Registers
  // =================================================================
  localparam S_RESET = 2'd0, S_WAIT = 2'd1, S_INIT = 2'd2, S_RUN = 2'd3;
  reg [1:0]  state;
  reg [7:0]  delay;       // OLED reset pulse / settle time (256 clocks each)
  reg [4:0]  init_idx;

  reg [7:0]  shreg;       // SPI shift register
  reg [2:0]  bit_cnt;
  reg        busy, phase, sck, dc;

  reg [2:0]  page;        // byte position on the screen
  reg [6:0]  col;
  reg [3:0]  cell_x;      // column inside a 12-px character cell (0..11)
  reg [3:0]  char_idx;    // which character on the line

  reg [15:0] lfsr;        // free-running random source
  reg [2:0]  frame_div;   // button is sampled every 8 frames (~14 ms)
  reg [1:0]  btn_sync;
  reg        btn_prev;
  reg        shaking, have_ans;
  reg [8:0]  shake_cnt;
  reg [2:0]  answer;

  // =================================================================
  // Pixel generator: what byte goes at (page, col)?
  // =================================================================
  wire [3:0] msg   = shaking ? 4'd8 : (have_ans ? {1'b0, answer} : 4'd7);
  wire       two   = two_lines(msg);
  wire [2:0] rel   = page - (two ? 3'd2 : 3'd3);   // page inside the text block
  wire       in_y  = two ? (rel < 3'd4) : (rel < 3'd2);
  wire       in_x  = (col >= 7'd4) && (col < 7'd124) && (cell_x < 4'd10);

  wire [4:0] ch = msg_char(msg, rel[1], char_idx);
  wire [6:0] fc = font_col(ch, cell_x[3:1]);        // 2x wide: each column twice

  // 2x tall: top page holds glyph rows 0-3, bottom page rows 4-6
  wire [7:0] glyph = rel[0] ? {2'b00, fc[6], fc[6], fc[5], fc[5], fc[4], fc[4]}
                            : {fc[3], fc[3], fc[2], fc[2], fc[1], fc[1], fc[0], fc[0]};
  wire [7:0] text   = (in_x && in_y) ? glyph : 8'h00;
  wire [7:0] border = ((col == 7'd0) || (col == 7'd127)) ? 8'hFF :
                      (page == 3'd0) ? 8'h01 : (page == 3'd7) ? 8'h80 : 8'h00;
  wire [7:0] pixels = (text | border) ^ {8{shaking & shake_cnt[6]}};  // flash while shaking

  wire frame_end  = (page == 3'd7) && (col == 7'd127);
  wire turbo      = ui_in[1];                      // test mode: short shake, fast button sampling
  wire shake_done = turbo ? (shake_cnt[2:0] == 3'b111) : (&shake_cnt);

  // =================================================================
  // Main sequencer
  // =================================================================
  always @(posedge clk) begin
    if (!rst_n) begin
      state <= S_RESET; delay <= 0; init_idx <= 0;
      shreg <= 0; bit_cnt <= 0; busy <= 0; phase <= 0; sck <= 0; dc <= 0;
      page <= 0; col <= 0; cell_x <= 0; char_idx <= 0;
      lfsr <= 16'hACE1; frame_div <= 0; btn_sync <= 0; btn_prev <= 0;
      shaking <= 0; have_ans <= 0; shake_cnt <= 0; answer <= 0;
    end else begin
      lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

      if (busy) begin
        // SPI mode 0: data changes while SCK is low, OLED samples on the rising edge
        if (!phase) begin
          sck <= 1'b0;
          if (bit_cnt != 3'd0) shreg <= {shreg[6:0], 1'b0};
          phase <= 1'b1;
        end else begin
          sck <= 1'b1;
          bit_cnt <= bit_cnt + 3'd1;
          if (bit_cnt == 3'd7) busy <= 1'b0;
          phase <= 1'b0;
        end
      end else begin
        case (state)
          S_RESET: begin                    // hold OLED in reset
            delay <= delay + 8'd1;
            if (&delay) state <= S_WAIT;
          end
          S_WAIT: begin                     // let it wake up
            delay <= delay + 8'd1;
            if (&delay) state <= S_INIT;
          end
          S_INIT: begin                     // send the command list
            dc <= 1'b0; shreg <= init_byte(init_idx); busy <= 1'b1; bit_cnt <= 0;
            init_idx <= init_idx + 5'd1;
            if (init_idx == INIT_LEN - 1) state <= S_RUN;
          end
          S_RUN: begin                      // stream pixels forever
            dc <= 1'b1; shreg <= pixels; busy <= 1'b1; bit_cnt <= 0;

            col <= col + 7'd1;
            if (&col) page <= page + 3'd1;
            if (col == 7'd3)          begin cell_x <= 0; char_idx <= 0; end
            else if (cell_x == 4'd11) begin cell_x <= 0; char_idx <= char_idx + 4'd1; end
            else                            cell_x <= cell_x + 4'd1;

            if (frame_end) begin
              frame_div <= frame_div + 3'd1;
              if (frame_div == 3'd0 || turbo) begin  // debounce: sample every 8 frames (every frame in turbo)
                btn_sync <= {btn_sync[0], ui_in[0]};
                btn_prev <= btn_sync[1];
                if (btn_sync[1] && !btn_prev && !shaking) begin
                  shaking <= 1'b1; shake_cnt <= 0;
                end
              end
              if (shaking) begin
                if (!shake_done) shake_cnt <= shake_cnt + 9'd1;
                else if (lfsr[2:0] != 3'd7) begin   // 7 answers: re-roll on 7
                  shaking <= 1'b0; have_ans <= 1'b1; answer <= lfsr[2:0];
                end
              end
            end
          end
        endcase
      end
    end
  end

  // =================================================================
  // 7-segment debug display (demo board): '-' idle, digit 1..7 = answer,
  // decimal point while shaking. Lets you test the chip without the OLED.
  // =================================================================
  reg [6:0] seg;
  always @(*) begin
    if (!have_ans) seg = 7'b1000000;          // '-'
    else case (answer)
      3'd0:    seg = 7'b0000110;              // 1
      3'd1:    seg = 7'b1011011;              // 2
      3'd2:    seg = 7'b1001111;              // 3
      3'd3:    seg = 7'b1100110;              // 4
      3'd4:    seg = 7'b1101101;              // 5
      3'd5:    seg = 7'b1111101;              // 6
      default: seg = 7'b0000111;              // 7
    endcase
  end

  assign uo_out  = {shaking, seg};

  // OLED pins (bidirectional PMOD): 0 CS, 1 MOSI, 2 DC, 3 SCK, 4 RES
  assign uio_out = {3'b000, (state != S_RESET), sck, dc, shreg[7], 1'b0};
  assign uio_oe  = 8'b0001_1111;

  wire _unused = &{ena, uio_in, ui_in[7:2], 1'b0};

endmodule
