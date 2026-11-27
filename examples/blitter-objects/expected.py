"""Independent model of the blitter-objects result.

Written from the README's requirements, not from main.s. A pixel's colour is
the bits of the four planes at that position, with plane 0 as the low bit
(Amiga Hardware Reference Manual, 3rd ed., chapter 3, basic playfield). The
two memory layouts are the ones the README describes.

Double buffering (the default): frame 0 draws the start positions into
buffer 0. Frame k (1 to FRAMES) moves every object once and draws into
buffer k mod 2. So buffer 0 ends with FRAMES moves, buffer 1 with FRAMES - 1
moves, and buffer 0 is on the screen. With a single buffer, every frame
draws into buffer 0, and buffer 1 keeps the bare background.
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
COPPER0, COPPER1, BITMAP0, BITMAP1 = 32, 192, 512, 32512  # offsets in the result block


def speed(n: int) -> int:
    return 1 + n % 3


def positions(moves: int) -> list[tuple[int, int]]:
    """Each move takes object n right by speed(n) pixels, wrapping at WRAP."""
    return [((x + moves * speed(n)) % WRAP, y) for n, (x, y) in enumerate(START)]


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


def bitmap(moves: int | None, separate: bool) -> bytes:
    """The background with every object after `moves` moves (None: no objects)."""
    pixels = background()
    for x, y in positions(moves) if moves is not None else []:
        for j, line in enumerate(PICTURE):
            for i, ch in enumerate(line):
                if ch != ".":
                    pixels[y + j][x + i] = int(ch, 16)
    return pack(pixels, separate)


def words(*values: int) -> bytes:
    return b"".join(v.to_bytes(2, "big") for v in values)


def copper(planes_at: int, separate: bool) -> bytes:
    """The display list. Register addresses: HRM appendix B (node0060)."""
    step, modulo = (8000, 0) if separate else (40, 120)
    out = words(0x08E, 0x2C81, 0x090, 0xF4C1, 0x092, 0x0038, 0x094, 0x00D0)
    out += words(0x100, 0x4200, 0x102, 0, 0x104, 0, 0x108, modulo, 0x10A, modulo)
    for p in range(4):
        address = planes_at + p * step
        out += words(0x0E0 + p * 4, address >> 16, 0x0E2 + p * 4, address & 0xFFFF)
    for c in range(16):
        out += words(0x180 + c * 2, c * 0x111)
    return out + words(0xFFFF, 0xFFFE)


def expected_memory(data: int, variant: str | None = None) -> dict[str, bytes]:
    separate = variant == "separate-planes"
    single = variant == "single-buffer"
    return {
        "audit_bad": words(0),
        "false_wraps": words(0),
        "copper0": copper(data + BITMAP0, separate),
        "copper1": copper(data + BITMAP1, separate),
        "bitmap0": bitmap(FRAMES, separate),
        "bitmap1": bitmap(None if single else FRAMES - 1, separate),
    }


def expected_registers(data: int) -> dict[str, str]:
    """Buffer 0 is on the screen, so the Copper runs list 0."""
    return {"COP1LC": f"{data + COPPER0:08X}"}
