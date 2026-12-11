# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0
#
# Magic 8-ball OLED testbench.
# A monitor decodes the SPI bus into bytes, rebuilds the 128x64 screen, and
# compares it with screens drawn by an independent Python reference model.

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge, Timer

GL = os.environ.get("GATES") == "yes"   # gate-level run: keep it short
CLK_NS = 100                            # 10 MHz

INIT_CMDS = [0xAE, 0xD5, 0x80, 0xA8, 0x3F, 0xD3, 0x00, 0x40, 0x8D, 0x14, 0x20, 0x00,
             0xA1, 0xC8, 0xDA, 0x12, 0x81, 0xCF, 0xD9, 0xF1, 0xDB, 0x40, 0xA4, 0xA6,
             0x21, 0x00, 0x7F, 0x22, 0x00, 0x07, 0xAF]

ANSWERS = [["YES"], ["NO"], ["MAYBE"], ["O HELL", "NAUH"], ["TRUST ME", "BRO"],
           ["SAY REAL", "GREY SEAL"], ["ASK AGAIN"]]
IDLE = ["ASK ME", "ANYTHING"]
THINKING = ["THINKING", "..."]

# 7-segment patterns (gfedcba) for digits 1..7
SEG_DIGITS = {0b0000110: 1, 0b1011011: 2, 0b1001111: 3, 0b1100110: 4,
              0b1101101: 5, 0b1111101: 6, 0b0000111: 7}
SEG_DASH = 0b1000000

FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    ".": ["00000", "00000", "00000", "00000", "00000", "00000", "00100"],
}


def render(lines, invert=False):
    """Reference model: draw the expected screen pixel by pixel, then pack it
    into SSD1306 page bytes (8 vertical pixels per byte, bit 0 = top)."""
    img = [[0] * 128 for _ in range(64)]
    for x in range(128):
        img[0][x] = img[63][x] = 1
    for y in range(64):
        img[y][0] = img[y][127] = 1
    top = 16 if len(lines) == 2 else 24
    for li, line in enumerate(lines):
        pad = (10 - len(line)) // 2
        for i, ch in enumerate(line):
            if ch == " ":
                continue
            x0, y0 = 4 + 12 * (pad + i), top + 16 * li
            for r, row in enumerate(FONT[ch]):
                for c, bit in enumerate(row):
                    if bit == "1":
                        for dy in (0, 1):
                            for dx in (0, 1):
                                img[y0 + 2 * r + dy][x0 + 2 * c + dx] = 1
    out = []
    for page in range(8):
        for x in range(128):
            b = sum(1 << k for k in range(8) if img[page * 8 + k][x])
            out.append(b ^ 0xFF if invert else b)
    return out


def ascii_screen(data):
    """Turn 1024 bytes into ASCII art, for readable failure messages."""
    rows = []
    for y in range(0, 64, 2):
        rows.append("".join("#" if (data[(y // 8) * 128 + x] >> (y % 8)) & 1 else "."
                            for x in range(0, 128, 2)))
    return "\n".join(rows)


class SpiMonitor:
    """Records SPI mode 0 traffic (sampled on rising SCK while CS is low).

    Started before reset, the bit stream is byte-aligned, so log() gives
    (dc, byte) pairs. Started mid-stream, use find() which tries all 8 bit
    alignments."""

    def __init__(self, dut):
        self.dut = dut
        self.bits = []          # (dc, bit)
        self._task = None

    def start(self):
        self.bits = []
        self._task = cocotb.start_soon(self._run())

    def stop(self):
        self._task.cancel()

    async def _run(self):
        while True:
            await RisingEdge(self.dut.oled_sck)
            if int(self.dut.oled_cs.value) == 0:
                self.bits.append((int(self.dut.oled_dc.value), int(self.dut.oled_mosi.value)))

    @staticmethod
    def _pack(bits):
        return bytes(sum(b << (7 - k) for k, (_, b) in enumerate(bits[i:i + 8]))
                     for i in range(0, len(bits) - 7, 8))

    def log(self):
        """(dc, byte) pairs, assuming capture started on a byte boundary."""
        return [(self.bits[i + 7][0], byte)
                for i, byte in zip(range(0, len(self.bits) - 7, 8), self._pack(self.bits))]

    def find(self, want):
        """True if the 1024-byte frame `want` appears anywhere in the capture."""
        want = bytes(want)
        return any(want in self._pack(self.bits[shift:]) for shift in range(8))

    async def wait_bits(self, n, timeout_ms=50):
        for _ in range(timeout_ms * 10):
            if len(self.bits) >= n:
                return
            await Timer(100, unit="us")
        raise AssertionError(f"timed out waiting for {n} SPI bits")


async def reset(dut, turbo=False, mon=None):
    dut.ena.value = 1
    dut.ui_in.value = 0b10 if turbo else 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0                      # assert reset BEFORE the clock starts
    clock = Clock(dut.clk, CLK_NS, unit="ns")
    cocotb.start_soon(clock.start())
    await ClockCycles(dut.clk, 5)            # let reset take effect
    if mon is not None:
        mon.start()                          # only now start listening to SPI
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1


def seg(dut):
    return dut.uo_out.value.to_unsigned() & 0x7F


def shaking(dut):
    return (dut.uo_out.value.to_unsigned() >> 7) & 1


async def screen_shows(mon, lines, invert=False):
    """Capture ~2 frames and check the expected screen appears as a full,
    contiguous 1024-byte frame somewhere inside them."""
    want = render(lines, invert)
    mon.start()
    await mon.wait_bits(8 * (2 * 1024 + 8))
    mon.stop()
    if not mon.find(want):
        raise AssertionError(f"screen for {lines} not found.\nexpected:\n{ascii_screen(want)}")


@cocotb.test()
async def test_init_sequence(dut):
    """After reset, the OLED gets a reset pulse and then the exact SSD1306 command list."""
    mon = SpiMonitor(dut)
    mon.start()
    await reset(dut)
    await ClockCycles(dut.clk, 2)
    assert int(dut.oled_res.value) == 0, "OLED should be held in reset first"
    assert int(dut.oled_cs.value) == 0, "CS should be low (selected)"
    await mon.wait_bits(8 * len(INIT_CMDS))
    assert int(dut.oled_res.value) == 1, "OLED reset should be released"
    mon.stop()
    cmds = mon.log()[:len(INIT_CMDS)]
    assert all(dc == 0 for dc, _ in cmds), "init bytes must be sent as commands (DC=0)"
    assert [b for _, b in cmds] == INIT_CMDS, [hex(b) for _, b in cmds]


@cocotb.test()
async def test_idle_screen(dut):
    """The first full frame after init is exactly the idle screen."""
    mon = SpiMonitor(dut)
    mon.start()
    await reset(dut)
    await mon.wait_bits(8 * (len(INIT_CMDS) + 1024))
    mon.stop()
    first = [b for dc, b in mon.log() if dc == 1][:1024]
    want = render(IDLE)
    assert first == want, f"expected:\n{ascii_screen(want)}\ngot:\n{ascii_screen(first)}"
    assert seg(dut) == SEG_DASH, "7-seg should show '-' before the first answer"


@cocotb.test()
async def test_random_answers(dut):
    """Constrained-random button presses: every answer must be valid, drawn
    correctly, and (in RTL) all 7 answers must eventually appear."""
    rng = random.Random(8)
    presses = 3 if GL else 25
    mon = SpiMonitor(dut)
    await reset(dut, turbo=True)
    await Timer(5, unit="ms")
    seen = {}

    for n in range(presses):
        await Timer(rng.randint(4, 20), unit="ms")          # random gap -> random answer
        dut.ui_in.value = 0b11                               # press (turbo stays on)

        for _ in range(120):                                 # wait for the shake to start
            if shaking(dut):
                break
            await Timer(250, unit="us")
        else:
            raise AssertionError(f"press {n}: no shake started")
        dut.ui_in.value = 0b10                               # release

        if n == 0:
            await screen_shows(mon, THINKING)

        for _ in range(400):                                 # wait for the answer
            if not shaking(dut):
                break
            await Timer(250, unit="us")
        else:
            raise AssertionError(f"press {n}: shake never finished")

        digit = SEG_DIGITS.get(seg(dut))
        assert digit is not None, f"press {n}: bad 7-seg pattern {seg(dut):07b}"
        if digit not in seen:                                # check each answer's drawing once
            await screen_shows(mon, ANSWERS[digit - 1])
        seen[digit] = seen.get(digit, 0) + 1

    dut._log.info(f"answer histogram over {presses} presses: {dict(sorted(seen.items()))}")
    if not GL:
        assert set(seen) == set(range(1, 8)), f"not every answer was reached: {sorted(seen)}"
