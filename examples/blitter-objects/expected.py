"""Independent model of the blitter-objects result.

Written from the README's requirements, not from main.s. A pixel's colour is
the bits of the four planes at that position, with plane 0 as the low bit
(Amiga Hardware Reference Manual, 3rd ed., chapter 3, basic playfield). The
two memory layouts are the ones the README describes.
"""

PICTURE = [
    "....9999AAAA....",
    "..99BBCCCCBB99..",
    ".9BBDDEEEEDDBB9.",
    ".9BBDDFFFFDDBB9.",
    "..99BBCCCCBB99..",
    "....9999AAAA....",
]
FRAMES = 120
WRAP = 288  # x runs from 0 to 287, so the 2-word blit stays on the line
START = [(3 + n * 19, 10 + n * 11) for n in range(16)]
START += [(10 + n * 19, 14 + n * 11) for n in range(4)]  # these overlap others


def speed(n: int) -> int:
    return 1 + n % 3


def final_positions() -> list[tuple[int, int]]:
    """Each frame moves object n right by speed(n) pixels, wrapping at WRAP."""
    return [((x + FRAMES * speed(n)) % WRAP, y) for n, (x, y) in enumerate(START)]


def background() -> list[list[int]]:
    """Byte (row r, plane p, column c) = (3r + 5c + 67p) xor (r // 4)."""
    rows = []
    for r in range(200):
        row = []
        for c in range(40):
            values = [((3 * r + 5 * c + 67 * p) ^ (r // 4)) & 0xFF for p in range(4)]
            for bit in range(7, -1, -1):
                row.append(sum(((values[p] >> bit) & 1) << p for p in range(4)))
        rows.append(row)
    return rows


def pack(pixels: list[list[int]], separate: bool) -> bytes:
    """Interleaved: row r, plane p at r*160 + p*40. Separate: p*8000 + r*40."""
    out = bytearray(32000)
    for r, row in enumerate(pixels):
        for c in range(40):
            for p in range(4):
                byte = 0
                for bit in range(8):
                    byte = (byte << 1) | ((row[c * 8 + bit] >> p) & 1)
                out[p * 8000 + r * 40 + c if separate else r * 160 + p * 40 + c] = byte
    return bytes(out)


def expected_memory(variant: str | None = None) -> dict[str, bytes]:
    pixels = background()
    for x, y in final_positions():
        for j, line in enumerate(PICTURE):
            for i, ch in enumerate(line):
                if ch != ".":
                    pixels[y + j][x + i] = int(ch, 16)
    return {"bitmap": pack(pixels, variant == "separate-planes")}
