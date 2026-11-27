"""Independent model of the ring-scroll result.

Written from the README's test design and the Hardware Reference Manual,
not from main.s.

The test world is colour 0 inside the window [FX, FX + 320) x [FY, FY + 144)
and coloured stripes elsewhere. (FX, FY) is the end of the path: the start
plus each segment. If the view shows world pixel (FX, FY) at its top left,
each view line (display lines 44..187) is COLOR00, $246. Any wrong offset,
missing tile or fault at the wrap shows another colour. The HUD (lines
188..243) is colour 7, also $246. Display line = 44 + row (DIWSTRT $2c81).

Delay: the fetch starts one word early (node0089) and each pixel of delay
moves the picture right (node0088). So the fetch starts at the word before
FX and d = (16 - FX mod 16) mod 16, in both fields: BPLCON1 = d * $11
(node008B). Wrap: the ring has 168 rows, so ring row 0 is at view line
kw = 168 - FY mod 168. The Copper waits for line 44 + kw at h 0 (node004B).
If kw is not in the view, the wait is at the last view line, 187.

In the sprites variants, sprites 0..5 cover holes in HUD bands 0..5 with
the band colour, sprite 6 covers a hole in band 6 and sprite 7 lies over
band 7 with colours that differ. Band k is HUD rows 1 + 7k .. 5 + 7k.
- sprites: bands 0..5 and band 7 are $246, so sprites 0..5 show value 1
  and sprite 7 shows nothing. Band 6 is not claimed.
- sprite6-correct (control): band 6 is also $246, as if sprite 6 showed
  value 1 (colour 29 is then $246).
- sprites-ddf38: the same test with DDFSTRT $38. Only HUD rows 0..48
  (bands 0..6) are claimed, because the view is set up for $30.
- sprites-ddf38-band7 (control): band 7 is $246 at DDFSTRT $38.
"""

START = (600, 900)
FAR_START = (2460, 2680)
SEGS = [(3, 0, 90), (0, 2, 120), (-2, 0, 40), (2, -3, 50), (-1, 1, 37), (5, 4, 3)]
BG = (2 * 17, 4 * 17, 6 * 17)  # $246; a 4-bit component n shows as n * 17
TOP, VIEW_H, HUD_H, HR = 44, 144, 56, 168
HUD_TOP = TOP + VIEW_H


def band(k: int) -> range:
    return range(HUD_TOP + 1 + 7 * k, HUD_TOP + 6 + 7 * k)


def final(variant: str | None = None) -> tuple[int, int]:
    x, y = FAR_START if variant == "far" else START
    for dx, dy, n in SEGS:
        x += dx * n
        y += dy * n
    return x, y


def expected_lines(variant: str | None = None) -> dict[int, tuple[int, int, int]]:
    lines = {line: BG for line in range(TOP, HUD_TOP + HUD_H)}
    if variant == "sprites":
        for line in band(6):
            del lines[line]
    if variant == "sprites-ddf38":
        lines = {line: BG for line in range(HUD_TOP, HUD_TOP + 49)}
    if variant == "sprites-ddf38-band7":
        lines = {line: BG for line in band(7)}
    return lines


def expected_memory(variant: str | None = None) -> dict[str, bytes]:
    fx, fy = final(variant)
    d = (16 - fx % 16) % 16
    kw = HR - fy % HR
    line = TOP + kw if kw < VIEW_H else TOP + VIEW_H - 1
    wait = (line & 0xFF) << 8 | 1
    words = (fx, fy, d * 0x11, wait)
    return {"final": b"".join(v.to_bytes(2, "big") for v in words)}
