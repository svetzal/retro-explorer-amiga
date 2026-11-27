"""Independent model of the hardware-sprites screen.

Written from the README's band layout and from the Hardware Reference
Manual, not from main.s. Each checked display line must be one colour from
edge to edge. In a test band, COLOR00, COLOR01 and the sprite's colour
register hold the band colour, so the line is one colour only when the
sprite fills its 16-pixel hole exactly, with the right colour, in front of
the playfield. Guard lines are grey, and the sprite colours there differ, so
a sprite that starts early or ends late shows.

Display line = 44 + playfield row, because DIWSTRT is $2c81 (Hardware
Reference Manual, node00B3). A 4-bit colour component n shows as n * 17
(guidance/starter/toolchain.md, screenshot geometry).
"""

GREY, BAND_A, BAND_C, BAND_B, BAND_D = 0x444, 0x0A5, 0x5A0, 0xA50, 0x55A
TOP = 44


def rgb(colour: int) -> tuple[int, int, int]:
    return ((colour >> 8 & 15) * 17, (colour >> 4 & 15) * 17, (colour & 15) * 17)


def band(rows: range, colour: int) -> dict[int, tuple[int, int, int]]:
    return {TOP + row: rgb(colour) for row in rows}


def expected_lines(variant: str | None = None) -> dict[int, tuple[int, int, int]]:
    lines = {}
    lines |= band(range(18, 20), GREY)  # guard
    lines |= band(range(20, 30), BAND_A)  # sprite 0, first use
    lines |= band(range(30, 32), GREY)
    lines |= band(range(38, 40), GREY)
    lines |= band(range(40, 50), BAND_C)  # sprite 0, second use
    lines |= band(range(50, 51), GREY)  # the empty line between uses
    lines |= band(range(51, 56), BAND_C)  # sprite 0, third use
    lines |= band(range(56, 60), GREY)
    lines |= band(range(60, 68), BAND_B)  # sprite 2 in front, sprite 4 behind
    lines |= band(range(68, 70), GREY)
    lines |= band(range(88, 90), GREY)
    lines |= band(range(90, 98), BAND_D)  # sprites 6 and 7 attached
    lines |= band(range(98, 100), GREY)
    if variant == "zero-hidden":
        # Control: claims that a playfield in front also hides a sprite over
        # colour 0 pixels.
        lines |= band(range(70, 78), GREY)
    return lines
