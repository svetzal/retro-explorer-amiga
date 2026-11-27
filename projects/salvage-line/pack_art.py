"""Draw and pack the original tutorial tiles and interface."""

from pathlib import Path
from random import Random
from struct import pack

import numpy as np
from PIL import Image, ImageDraw

ART = Path(__file__).parent / "art"
TOOL_X, TOOL_Y = 16, 161
TOOL_WIDTH, TOOL_HEIGHT = 24, 16
FREE_YARD = (
    (0, 8, 0, 0, 0, 8, 0, 0),
    (0, 0, 0, 0, 0, 0, 0, 6),
    (1, 0, 0, 8, 0, 0, 0, 0),
    (0, 0, 0, 0, 0, 0, 0, 7),
    (0, 0, 0, 0, 0, 8, 8, 0),
)
PALETTE = (
    0x112,
    0x223,
    0x334,
    0x433,
    0x657,
    0x869,
    0x887,
    0x654,
    0xD86,
    0xEA5,
    0xEDA,
    0x277,
    0x5AA,
    0x8DD,
    0xBBD,
    0xFFF,
)
# Each row is a mask with the most significant bit on the left.
GLYPHS = {
    "A": (14, 17, 17, 31, 17, 17, 17),
    "B": (30, 17, 17, 30, 17, 17, 30),
    "C": (15, 16, 16, 16, 16, 16, 15),
    "D": (30, 17, 17, 17, 17, 17, 30),
    "E": (31, 16, 16, 30, 16, 16, 31),
    "F": (31, 16, 16, 30, 16, 16, 16),
    "G": (15, 16, 16, 23, 17, 17, 15),
    "H": (17, 17, 17, 31, 17, 17, 17),
    "I": (7, 2, 2, 2, 2, 2, 7),
    "J": (7, 1, 1, 1, 1, 17, 14),
    "K": (17, 18, 20, 24, 20, 18, 17),
    "L": (16, 16, 16, 16, 16, 16, 31),
    "M": (17, 27, 21, 21, 17, 17, 17),
    "N": (17, 25, 25, 21, 19, 19, 17),
    "O": (14, 17, 17, 17, 17, 17, 14),
    "P": (30, 17, 17, 30, 16, 16, 16),
    "Q": (14, 17, 17, 17, 21, 18, 13),
    "R": (30, 17, 17, 30, 20, 18, 17),
    "S": (15, 16, 16, 14, 1, 1, 30),
    "T": (31, 4, 4, 4, 4, 4, 4),
    "U": (17, 17, 17, 17, 17, 17, 14),
    "V": (17, 17, 17, 17, 17, 10, 4),
    "W": (17, 17, 17, 21, 21, 27, 17),
    "X": (17, 17, 10, 4, 10, 17, 17),
    "Y": (17, 17, 10, 4, 4, 4, 4),
    "Z": (31, 1, 2, 4, 8, 16, 31),
    "0": (14, 17, 19, 21, 25, 17, 14),
    "1": (4, 12, 4, 4, 4, 4, 14),
    "2": (14, 17, 1, 2, 4, 8, 31),
    "3": (30, 1, 1, 14, 1, 1, 30),
    "4": (2, 6, 10, 18, 31, 2, 2),
    "5": (31, 16, 16, 30, 1, 1, 30),
    "6": (6, 8, 16, 30, 17, 17, 14),
    "7": (31, 1, 2, 4, 8, 8, 8),
    "8": (14, 17, 17, 14, 17, 17, 14),
    "9": (14, 17, 17, 15, 1, 2, 12),
    "/": (1, 1, 2, 4, 8, 16, 16),
    " ": (0,) * 7,
}
GLYPH_WIDTHS = {" ": 3, "1": 5}
# Palette icons use the game colours at their native size. Dots are transparent.
PALETTE_ICONS = (
    (  # Gatherer
        "............",
        "...99.......",
        "..9..9......",
        ".9....9.....",
        ".9...9999...",
        "a9...9bb89..",
        "aa...98889..",
        "....999999..",
        "..444444444.",
        "..464464464.",
        "...4444444..",
        "............",
    ),
    (  # Belt
        "............",
        "............",
        "............",
        "............",
        "444444444444",
        "249224922492",
        "229229229229",
        "249224922492",
        "444444444444",
        "............",
        "............",
        "............",
    ),
    (  # Sorter
        "............",
        "..444444....",
        "..566665....",
        "..589895....",
        "44444444....",
        "64222224ccc.",
        "44222224ccc.",
        "..444444....",
        "....ee......",
        "....ee......",
        "............",
        "............",
    ),
    (  # Belt bend
        "44444.......",
        "42924.......",
        "42924.......",
        "49294.......",
        "422244444444",
        "422224922492",
        "422222922229",
        "422224922492",
        "444444444444",
        "............",
        "............",
        "............",
    ),
    (  # Plastic bin
        "............",
        "............",
        ".cccccccccc.",
        ".cbbbbbbbbc.",
        ".cbbdbbdbbc.",
        ".cbbdbbdbbc.",
        ".cccccccccc.",
        "..44444444..",
        "..46666664..",
        "..44444444..",
        "..44....44..",
        "............",
    ),
    (  # Steel bin
        "............",
        "............",
        ".eeeeeeeeee.",
        ".e22222222e.",
        ".e22e6e622e.",
        ".e226e6e22e.",
        ".eeeeeeeeee.",
        "..44444444..",
        "..46666664..",
        "..44444444..",
        "..44....44..",
        "............",
    ),
)
# The world adds a seventh tool, the workshop.
WORKSHOP_ICON = (
    "............",
    "..44444444..",
    ".4555555554.",
    ".4511111154.",
    ".451eeee154.",
    ".451e11e154.",
    ".451eeee154.",
    ".4511111154.",
    ".4555555554.",
    ".4444444444.",
    "..6......6..",
    "............",
)
MESSAGES = (
    "THIS PAD NEEDS A GATHERER",
    "THIS PAD NEEDS A BELT",
    "THIS PAD NEEDS A SORTER",
    "THIS PAD NEEDS A BEND",
    "THIS PAD NEEDS A PLASTIC BIN",
    "THIS PAD NEEDS A STEEL BIN",
    "GATHERER / COLLECTS SCRAP",
    "BELT / MOVES ITEMS EAST",
    "SORTER / SORTS PLASTIC AND STEEL",
    "BEND / SOUTH TO EAST",
    "PLASTIC BIN / STORES PLASTIC",
    "STEEL BIN / STORES STEEL",
    "GATHERER / BACK TO THE JUNK PILE",
    "BELT / CONNECT INPUT TO OUTPUT",
    "SORTER / STEEL EXITS TO ITS RIGHT",
    "BEND / TURN TO MATCH BOTH PORTS",
)


def canvas(size: tuple[int, int], colour: int = 0) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    image = Image.new("P", size, colour)
    draw = ImageDraw.Draw(image)
    return image, draw


def draw_text(image: Image.Image, xy: tuple[int, int], text: str, colour: int) -> None:
    x, y = xy
    draw = ImageDraw.Draw(image)
    for letter in text:
        rows = GLYPHS[letter]
        width = GLYPH_WIDTHS.get(letter, max(rows).bit_length())
        if x + width > image.width or y + len(rows) > image.height:
            raise ValueError(f"Text does not fit at {xy}: {text}")
        for dy, row in enumerate(rows):
            for dx in range(width):
                if row & (1 << (width - 1 - dx)):
                    draw.point((x + dx, y + dy), colour)
        x += width + 1


def finish_tile(image: Image.Image, kind: int, label_colour: int = 10) -> Image.Image:
    tile = image.resize((24, 24), Image.Resampling.NEAREST)
    if kind in (6, 7):
        draw_text(tile, (9, 13), "P" if kind == 6 else "S", label_colour)
    return tile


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
        west = 10 if kind == 5 else 0
        rect((west, 10, 31, 21), fill=4)
        rect((west, 12, 31, 19), fill=2)
        if kind == 5:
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


def workshop_tile(part: int) -> Image.Image:
    """A workshop on ground, with its part in the hatch: frame, casing or motor."""
    image = ground_tile(42)
    d = ImageDraw.Draw(image)
    d.rectangle((22, 2, 25, 8), fill=4, outline=0)
    d.rectangle((3, 8, 28, 27), fill=5, outline=0)
    d.rectangle((2, 5, 29, 9), fill=4, outline=0)
    d.rectangle((7, 12, 24, 24), fill=1)
    if part == 0:
        d.rectangle((10, 14, 21, 22), outline=14, width=2)
        d.line((11, 21, 20, 15), fill=14, width=2)
    elif part == 1:
        d.rectangle((10, 14, 21, 22), fill=12, outline=13)
        d.rectangle((13, 16, 18, 20), fill=11)
    else:
        d.ellipse((9, 13, 20, 23), fill=8, outline=9)
        for x in (12, 15, 18):
            d.line((x, 15, x, 21), fill=3)
        d.line((20, 18, 25, 18), fill=14, width=2)
    return finish_tile(image, 0)


def ground_tile(seed: int, feature: str = "") -> Image.Image:
    image, d = canvas((32, 32), 3)
    rng = Random(seed)
    for _ in range(8):
        x, y = rng.randrange(32), rng.randrange(32)
        d.line((x, y, x + rng.randrange(2, 8), y), fill=rng.choice((1, 7)))
    for _ in range(23):
        x, y = rng.randrange(32), rng.randrange(32)
        d.point((x, y), fill=rng.choice((1, 7, 7)))
    if feature == "rock":
        d.ellipse((5, 17, 28, 25), fill=1)
        d.polygon([(6, 22), (9, 14), (17, 9), (24, 12), (27, 21)], fill=4)
        d.polygon([(9, 14), (17, 9), (24, 12), (16, 17), (11, 18)], fill=6)
        d.line((16, 17, 16, 22), fill=2)
        d.point(((3, 25), (28, 11), (29, 24)), fill=6)
    if feature == "scrub":
        for x, y in ((8, 19), (17, 23), (23, 13)):
            d.ellipse((x - 4, y - 1, x + 5, y + 2), fill=1)
            d.line(((x - 4, y - 5), (x, y), (x + 1, y - 8)), fill=11)
            d.line(((x + 1, y), (x + 5, y - 4)), fill=12)
            d.point((x - 2, y - 7), fill=7)
    return image


def yard_tile(kind: int, *, blueprint: bool = False) -> Image.Image:
    image = ground_tile(42)
    d = ImageDraw.Draw(image)
    if blueprint:
        remap = [1, 1, 2, 2, 4, 4, 4, 2, 4, 5, 5, 4, 5, 5, 5, 5]
        ghost, ghost_draw = canvas((32, 32), 16)
        draw_building(ghost_draw, kind)
        pixels = np.asarray(ghost)
        mask = pixels != 16
        surface = np.asarray(image).copy()
        surface[mask] = np.take(remap, pixels[mask])
        image.putdata(surface.ravel())
        for x, y in ((1, 1), (25, 1), (1, 25), (25, 25)):
            d.line(((x, y + 5), (x, y), (x + 5, y)), fill=7)
        return image

    draw_building(d, kind)
    return image


def draw_item(d: ImageDraw.ImageDraw, item: int) -> None:
    if item == 1:
        d.polygon([(12, 16), (15, 11), (20, 13), (21, 18), (16, 20)], fill=8, outline=0)
    elif item == 2:
        d.rectangle((12, 13, 21, 18), fill=13, outline=0)
        d.line((14, 15, 19, 15), fill=15)
    elif item == 3:
        d.polygon([(11, 18), (14, 12), (21, 12), (23, 18)], fill=14, outline=0)
        d.line((14, 14, 20, 14), fill=15)


def backdrop(*, free_yard: bool = False) -> Image.Image:
    image, d = canvas((320, 200))
    draw_field(image)
    if free_yard:
        draw_free_yard(image)
    d.rectangle((24, 20, 103, 35), fill=0, outline=7)
    d.rectangle((216, 20, 295, 35), fill=0, outline=7)
    draw_text(image, (29, 24), "PLASTIC", 13)
    draw_text(image, (88, 24), "/3", 14)
    draw_text(image, (222, 24), "STEEL", 14)
    draw_text(image, (280, 24), "/3", 14)
    draw_palette(d, PALETTE_ICONS[:4] if free_yard else PALETTE_ICONS)
    return image


def draw_palette(draw: ImageDraw.ImageDraw, icons: tuple[tuple[str, ...], ...]) -> None:
    for slot, rows in enumerate(icons):
        x = TOOL_X + slot * TOOL_WIDTH
        draw.rectangle((x, TOOL_Y, x + TOOL_WIDTH - 1, TOOL_Y + TOOL_HEIGHT - 1), fill=1, outline=2)
        for dy, row in enumerate(rows, start=2):
            for dx, pixel in enumerate(row, start=6):
                if pixel != ".":
                    draw.point((x + dx, TOOL_Y + dy), int(pixel, 16))


def draw_field(image: Image.Image) -> None:
    rocks = {(5, 0), (0, 1), (4, 1), (10, 2), (1, 3), (11, 4), (4, 5), (8, 5)}
    scrub = {(7, 0), (2, 1), (7, 1), (11, 1), (0, 2), (9, 2), (0, 4), (3, 4), (1, 5), (10, 5)}
    for row in range(6):
        for column in range(12):
            cell = (column, row)
            feature = "rock" if cell in rocks else "scrub" if cell in scrub else ""
            tile = ground_tile(row * 12 + column, feature)
            if cell == (2, 3):
                tile = yard_tile(1)
            elif (row + column) % 2:
                tile = tile.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            image.paste(
                tile.resize((24, 24), Image.Resampling.NEAREST),
                (16 + column * 24, 14 + row * 24),
            )


def encode(image: Image.Image) -> bytes:
    pixels = np.asarray(image).ravel()
    return np.packbits((pixels >> np.arange(4)[:, None]) & 1, axis=1).tobytes()


def encode_screen(image: Image.Image) -> bytes:
    """Interleave the screen: each row holds plane 0 to plane 3, 40 bytes each."""
    pixels = np.asarray(image)
    return np.packbits((pixels[:, None, :] >> np.arange(4)[None, :, None]) & 1, axis=2).tobytes()


def draw_free_yard(image: Image.Image) -> None:
    for row, cells in enumerate(FREE_YARD):
        for column, kind in enumerate(cells):
            tile = ground_tile(42, "rock") if kind == 8 else yard_tile(kind)
            image.paste(finish_tile(tile, kind), (64 + column * 24, 38 + row * 24))


def directional_tile(kind: int, facing: int) -> Image.Image:
    machine, draw = canvas((32, 32), 16)
    draw_building(draw, kind)
    if kind in (2, 4):
        draw.line(((27, 12), (31, 15), (27, 18)), fill=13 if kind == 4 else 9, width=2)
    if kind == 4:
        draw.line(((12, 27), (15, 31), (18, 27)), fill=14, width=2)
    if facing >= 4:
        machine = machine.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    machine = machine.rotate(-90 * (facing % 4))
    ground = ground_tile(42)
    ground.paste(machine, mask=Image.fromarray((np.asarray(machine) != 16).astype("uint8") * 255))
    return finish_tile(ground, kind)


def pack_free_yard() -> None:
    artwork = [encode_screen(backdrop(free_yard=True))]
    for kind in range(2, 6):
        for facing in range(8 if kind == 5 else 4):
            artwork.append(encode(directional_tile(kind, facing)))
    artwork.append(encode(finish_tile(ground_tile(42), 0)))
    blank, _ = canvas((24, 24))
    artwork.append(encode(blank))
    for label in ("NEXT YARD", "TURN", "LIFT", "LIFT ON"):
        button, draw = canvas((64, 16), 1)
        draw.rectangle((1, 0, 62, 15), outline=12 if label in ("NEXT YARD", "LIFT ON") else 4)
        draw_text(button, (5, 4), label, 15)
        artwork.append(encode(button))
    artwork.append(bytes(kind for row in FREE_YARD for kind in row))
    (ART / "yard.bin").write_bytes(b"".join(artwork))


def pack_art() -> None:
    tiles = [finish_tile(yard_tile(kind), kind) for kind in range(2, 8)]
    tiles.extend(finish_tile(yard_tile(kind, blueprint=True), kind, 5) for kind in range(2, 8))
    screen = backdrop()
    # The first entry restores the terrain when the overlay closes.
    messages = [encode(screen.crop((32, 141, 288, 155)))]
    for index, message in enumerate(MESSAGES):
        image, d = canvas((256, 14))
        colour = 8 if index < 6 else 13
        d.rectangle((0, 0, 255, 13), outline=7)
        if index < 6:
            draw_text(image, (5, 4), message, colour)
        else:
            label, _ = canvas((198, 12))
            draw_text(label, (4, 3), message, colour)
            image.paste(label, (1, 1))
            d.line((199, 2, 199, 11), fill=7)
            draw_text(image, (205, 4), "STOCK", 14)
        messages.append(encode(image))
    digits = []
    for digit in range(7):
        image, _ = canvas((8, 12))
        draw_text(image, (1, 3), str(digit), 15)
        digits.append(encode(image))
    packed_tiles = [encode(tile) for tile in tiles]
    data = (
        pack(">16H", *PALETTE) + encode_screen(screen) + b"".join(packed_tiles + messages + digits)
    )
    (ART / "tutorial.bin").write_bytes(data)


def pack_cargo() -> None:
    """Each item: image then mask, 6 rows of planes 0-3, as (byte << 8, 0) words."""
    items = []
    for kind in range(1, 4):
        image, draw = canvas((32, 32), 16)
        draw_item(draw, kind)
        sprite = image.crop((11, 10, 24, 21)).resize((8, 6), Image.Resampling.NEAREST)
        pixels = np.asarray(sprite)
        opaque = pixels != 16
        planes = [((pixels >> plane) & 1) & opaque for plane in range(4)]
        for rows in (planes, [opaque] * 4):
            for row in range(6):
                for plane in rows:
                    items.append(np.packbits(plane[row]).tobytes() + bytes(3))
    (ART / "cargo.bin").write_bytes(b"".join(items))


def world_tiles() -> list[Image.Image]:
    """The world tiles: four ground variants, a trash pile and a rock (0-5).

    Then the buildings: kinds 2-5 in each facing, in the order of the yard
    tiles (6-25), the plastic and steel bins (26, 27), then the workshop
    for each part (28-30).
    """
    grounds = [finish_tile(ground_tile(seed), 0) for seed in (42, 7, 19)]
    grounds.append(finish_tile(ground_tile(3, "scrub"), 0))
    tiles = [*grounds, finish_tile(yard_tile(1), 1), finish_tile(ground_tile(42, "rock"), 8)]
    for kind in range(2, 6):
        tiles.extend(directional_tile(kind, facing) for facing in range(8 if kind == 5 else 4))
    tiles.extend(finish_tile(yard_tile(kind), kind) for kind in (6, 7))
    tiles.extend(workshop_tile(part) for part in range(3))
    return tiles


# The cost of each world tool: plastic, then steel. view.s (world_costs)
# and expected.py (COSTS) hold the same values.
WORLD_COSTS = ((2, 4), (0, 1), (2, 3), (0, 1), (1, 2), (1, 2), (4, 6))


def world_hud() -> bytes:
    """Screen rows 144-199 of the world: the resources and the palette."""
    image, draw = canvas((320, 200))
    draw_text(image, (16, 147), "PLASTIC", 13)
    draw_text(image, (112, 147), "STEEL", 14)
    # The parts: frames, casings and motors. worldplay.s draws the digits
    # at x = 200, 232 and 264.
    for x, label in ((194, "F"), (226, "C"), (258, "M")):
        draw_text(image, (x, 147), label, 10)
    draw_palette(draw, (*PALETTE_ICONS, WORKSHOP_ICON))
    # Two rows of costs below the palette: plastic, then steel.
    plastic_y, steel_y = TOOL_Y + TOOL_HEIGHT + 3, TOOL_Y + TOOL_HEIGHT + 12
    draw_text(image, (TOOL_X - 9, plastic_y), "P", 13)
    draw_text(image, (TOOL_X - 9, steel_y), "S", 14)
    for slot, (plastic, steel) in enumerate(WORLD_COSTS):
        x = TOOL_X + slot * TOOL_WIDTH + 10
        draw_text(image, (x, plastic_y), str(plastic), 13)
        draw_text(image, (x, steel_y), str(steel), 14)
    return encode_screen(image.crop((0, 144, 320, 200)))


def world_digits() -> bytes:
    """Digits 0-9 for the resources, as the tutorial digits: 8 x 12."""
    digits = []
    for digit in range(10):
        image, _ = canvas((8, 12))
        draw_text(image, (1, 3), str(digit), 15)
        digits.append(encode(image))
    return b"".join(digits)


def pack_world() -> None:
    """Each tile twice, 24 rows of planes 0-3, two words per plane row.

    The first copy starts at bit 15 of the first word (an even tile column).
    The second starts 8 pixels later (an odd tile column). Two masks follow,
    then the world HUD, the digits 0-9 and the workshop previews.
    """
    data = []
    for tile in world_tiles():
        for left in (0, 8):
            wide, _ = canvas((32, 24))
            wide.paste(tile, (left, 0))
            data.append(encode_screen(wide))
    for mask in (b"\xff\xff\xff\x00", b"\x00\xff\xff\xff"):
        data.append(mask * (24 * 4))
    data.append(world_hud())
    data.append(world_digits())
    data.extend(encode(workshop_tile(part)) for part in range(3))
    (ART / "world.bin").write_bytes(b"".join(data))


if __name__ == "__main__":
    pack_art()
    pack_free_yard()
    pack_cargo()
    pack_world()
