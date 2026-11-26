"""Draw and pack the original tutorial tiles and interface."""

from pathlib import Path
from struct import pack

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ART = Path(__file__).parent / "art"
PALETTE = (
    0x112,
    0x223,
    0x334,
    0x445,
    0x657,
    0x869,
    0xA87,
    0xA64,
    0xD86,
    0xEA5,
    0xEDA,
    0x277,
    0x5AA,
    0x8DD,
    0xBBD,
    0xFFF,
)
FONT = ImageFont.load_default(size=10)
TITLE = ImageFont.load_default(size=17)
TOOL_NAMES = ("Gatherer", "Belt", "Sorter", "Bend", "Plastic bin", "Steel bin")
MESSAGES = (
    "NEXT: GATHERER",
    "NEXT: BELT",
    "NEXT: SORTER",
    "NEXT: BEND",
    "NEXT: PLASTIC BIN",
    "NEXT: STEEL BIN",
    "LINE CONNECTED / COLLECTING",
    "YARD ONLINE / BOTH BINS SUPPLIED",
    "THIS PAD NEEDS A GATHERER",
    "THIS PAD NEEDS A BELT",
    "THIS PAD NEEDS A SORTER",
    "THIS PAD NEEDS A BEND",
    "THIS PAD NEEDS A PLASTIC BIN",
    "THIS PAD NEEDS A STEEL BIN",
)


def canvas(size: tuple[int, int], colour: int = 0) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    image = Image.new("P", size, colour)
    draw = ImageDraw.Draw(image)
    draw.fontmode = "1"
    return image, draw


def draw_building(d: ImageDraw.ImageDraw, kind: int) -> None:
    rect = d.rectangle
    line = d.line
    if kind == 1:
        d.polygon([(3, 26), (7, 13), (13, 6), (23, 9), (29, 23), (25, 27)], fill=7)
        for x, y, w, h, colour in ((6, 16, 10, 8, 6), (15, 9, 8, 12, 4), (20, 18, 8, 7, 8)):
            rect((x, y, x + w, y + h), fill=colour, outline=0)
            line((x + 2, y + 2, x + w - 2, y + 2), fill=14)
    elif kind == 2:
        rect((4, 18, 26, 27), fill=3, outline=0)
        d.ellipse((6, 20, 12, 26), fill=5)
        d.ellipse((18, 20, 24, 26), fill=5)
        rect((12, 10, 25, 20), fill=9, outline=0)
        rect((16, 12, 22, 16), fill=11)
        line([(14, 16), (10, 7), (5, 11)], fill=9, width=3)
        line([(3, 12), (3, 16), (7, 16)], fill=14, width=2)
    elif kind in (3, 5):
        rect((0, 10, 31, 21), fill=4)
        rect((0, 12, 31, 19), fill=2)
        if kind == 5:
            rect((0, 10, 14, 21), fill=1)
            rect((10, 0, 21, 20), fill=4)
            rect((12, 0, 19, 18), fill=2)
            line((15, 3, 15, 14), fill=9, width=2)
        for x in (18, 25) if kind == 5 else (4, 12, 20, 28):
            line([(x - 2, 13), (x, 15), (x - 2, 17)], fill=9)
    elif kind == 4:
        rect((3, 7, 28, 26), fill=4, outline=0)
        rect((7, 4, 24, 16), fill=5, outline=0)
        rect((8, 19, 22, 24), fill=0)
        for x in (9, 14, 19):
            rect((x, 10, x + 2, 12), fill=9)
        rect((25, 13, 31, 18), fill=12)
        rect((13, 25, 18, 31), fill=14)
    elif kind in (6, 7):
        colour = 12 if kind == 6 else 14
        rect((4, 7, 28, 26), fill=4, outline=0)
        rect((6, 8, 26, 20), fill=colour)
        rect((8, 10, 24, 18), fill=11 if kind == 6 else 3)
        d.text((10, 18), "P" if kind == 6 else "S", font=FONT, fill=10)


def yard_tile(kind: int, item: int) -> Image.Image:
    image, d = canvas((32, 32), 1)
    rect = d.rectangle
    line = d.line
    rect((0, 0, 31, 31), outline=2)
    for x, y in ((3, 4), (28, 4), (3, 27), (28, 27)):
        d.point((x, y), 3)
    draw_building(d, kind % 8)
    if kind >= 8:
        pixels = np.asarray(image).copy()
        pixels = np.choose(pixels, [1, 1, 2, 2, 3, 3, 3, 2, 3, 4, 5, 2, 3, 4, 4, 5])
        image.putdata(pixels.ravel())
        rect((1, 1, 30, 30), outline=4)
    if item == 1:
        d.polygon([(12, 16), (15, 11), (20, 13), (21, 18), (16, 20)], fill=8, outline=0)
    elif item == 2:
        rect((12, 13, 21, 18), fill=13, outline=0)
        line((14, 15, 19, 15), fill=15)
    elif item == 3:
        d.polygon([(11, 18), (14, 12), (21, 12), (23, 18)], fill=14, outline=0)
        line((14, 14, 20, 14), fill=15)
    return image


def backdrop() -> Image.Image:
    image, d = canvas((320, 200))
    d.text((16, 5), "SALVAGE LINE", font=TITLE, fill=10)
    d.text((165, 11), "PLASTIC", font=FONT, fill=13)
    d.text((224, 11), "/3", font=FONT, fill=14)
    d.text((241, 11), "STEEL", font=FONT, fill=14)
    d.text((288, 11), "/3", font=FONT, fill=14)
    d.line((16, 30, 303, 30), fill=5)
    d.text((16, 33), "MATERIAL RECOVERY", font=FONT, fill=14)
    d.text((224, 33), "BUILD PALETTE", font=FONT, fill=14)
    d.line((215, 46, 215, 165), fill=4)
    for slot, name in enumerate(TOOL_NAMES):
        y = 46 + slot * 20
        d.rectangle((224, y, 303, y + 19), fill=1, outline=2)
        icon, icon_draw = canvas((32, 32), 1)
        draw_building(icon_draw, slot + 2)
        image.paste(icon.resize((16, 16), Image.Resampling.NEAREST), (228, y + 2))
        if slot == 1:
            d.line(((234, y + 8), (237, y + 10), (234, y + 12)), fill=9)
        d.text((249, y + 3), name, font=FONT, fill=14)
    d.line((16, 170, 303, 170), fill=4)
    d.text((16, 176), "CLICK A TOOL, THEN CLICK ITS PAD", font=FONT, fill=14)
    return image


def encode(image: Image.Image) -> bytes:
    pixels = np.asarray(image).ravel()
    return np.packbits((pixels >> np.arange(4)[:, None]) & 1, axis=1).tobytes()


def pack_art() -> None:
    tiles = [
        encode(yard_tile(kind, item).resize((24, 24), Image.Resampling.NEAREST))
        for kind in range(16)
        for item in range(4)
    ]
    messages = []
    for index, message in enumerate(MESSAGES):
        image, d = canvas((192, 16))
        colour = 8 if index >= 8 else (13 if index == 7 else 10)
        d.text((0, 1), message, font=FONT, fill=colour)
        messages.append(encode(image))
    digits = []
    for digit in range(4):
        image, d = canvas((8, 12))
        d.text((0, -1), str(digit), font=FONT, fill=15)
        digits.append(encode(image))
    data = pack(">16H", *PALETTE) + encode(backdrop()) + b"".join(tiles + messages + digits)
    (ART / "tutorial.bin").write_bytes(data)


if __name__ == "__main__":
    pack_art()
