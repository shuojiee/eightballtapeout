<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A magic 8-ball that drives a 0.96" 128x64 SSD1306 OLED over SPI.

After reset the chip pulses the OLED's reset pin and sends the SSD1306 start-up command list
(charge pump on, horizontal addressing). From then on it streams the whole screen (1024 bytes)
over and over. There is no frame buffer: each byte is computed on the fly from the current
page/column, a message ROM and a 5x7 font drawn at 2x size.

Pressing SHAKE shows "THINKING..." (flashing) for about 0.9 s, then a random answer:
YES, NO, MAYBE, O HELL NAUH, TRUST ME BRO, SAY REAL GREY SEAL, or ASK AGAIN. The random
number comes from a free-running 16-bit LFSR, so the exact moment of the press decides the answer.

The demo board's 7-segment display mirrors the state for debugging without the OLED:
`-` before the first answer, digit 1-7 for the answer, decimal point while shaking.

## How to test

1. Connect the OLED to the bidirectional PMOD (see External hardware).
2. Select the project and clock it at 10 MHz (SPI clock = 5 MHz).
3. Reset. The OLED should show "ASK ME ANYTHING".
4. Set ui[0] high (button or DIP switch). After the shake, an answer appears and the
   7-segment shows its number (1 = YES ... 7 = ASK AGAIN).
5. Set ui[0] low, then high again for another answer.

If the OLED is powered after the chip comes out of reset, press reset again so the
start-up commands are re-sent.

## External hardware

0.96" 128x64 OLED module with an **SSD1306** controller and a 7-pin SPI interface
(an SH1106 module will not display correctly):

| OLED pin | Tiny Tapeout pin |
|---|---|
| GND | GND |
| VCC | 3.3 V |
| D0 / SCK | uio[3] |
| D1 / MOSI | uio[1] |
| RES | uio[4] |
| DC | uio[2] |
| CS | uio[0] (always low; can also be tied to GND) |

Plus a push button on ui[0] (or use the demo board's DIP switch 1).
