"""Independent model of the workbench-icon result.

Written from the README's request (the picture, the icon fields and the
data layout that the README fixes) and from these sources, not from
main.s or a capture:

- workbench/workbench.i (Includes and Autodocs 2.0, node0138): the
  DiskObject fields and sizes, WB_DISKMAGIC $E310, WB_DISKVERSION 1, the
  icon types and NO_ICON_POSITION.
- intuition/intuition.i (node00D8): the Gadget (44 bytes) and Image
  (20 bytes) structures and the flag values.
- RKM Libraries node0242: the Image of an icon has depth 2, PlanePick 3
  and PlaneOnOff 0.
- Dirk Stoecker, "Amiga Icon Formats" (2002): the order of the parts in
  the file, the text and tool type encoding, and plane rows rounded up to
  16 bits.

The pointer fields of a file that PutDiskObject writes hold the addresses
of the program's own structures (measured), so the model needs `data`.
"""

ART = [
    "........................................",
    "...11111111111111111111111111111111.....",
    "...122222222222222222222222222222211....",
    "...122233333333333333333333333322211....",
    "...123332233333333333333333322333211....",
    "...123333322333333333333332233333211....",
    "...123333333322333333332233333333211....",
    "...123333333333322332233333333333211....",
    "...123333333333332222333333333333211....",
    "...123333333333223333223333333333211....",
    "...123333333223333333333223333333211....",
    "...123333223333333333333333223333211....",
    "...123322333333333333333333332233211....",
    "...122333333333333333333333333332211....",
    "...122222222222222222222222222222211....",
    "...111111111111111111111111111111111....",
    "....11111111111111111111111111111111....",
    "........................................",
]
WIDTH, HEIGHT, DEPTH = 40, 18, 2
SELECTED = {"2": "3", "3": "2"}  # the selected image swaps colours 2 and 3

# The data layout that the README fixes: offsets from `data`.
IMAGE, PLANES, SELIMAGE, SELPLANES = 80, 100, 316, 336
TOOLTYPES, DEFTOOL = 552, 584
TOOL_TYPES = [b"SOUND=ON", b"SPEED=FAST"]
DEFAULT_TOOL = b"workbench-icon"
STACK = 8192

WB_DISKMAGIC, WB_DISKVERSION = 0xE310, 1
WBTOOL, WBPROJECT = 3, 4
NO_ICON_POSITION = 0x80000000
GADGIMAGE, GADGHIMAGE = 0x0004, 0x0002
RELVERIFY_IMMEDIATE, BOOLGADGET = 0x0003, 0x0001

# The drawn picture: two-plane bitmap, 40 bytes per row, rows 8 to 25.
ROW_BYTES, DRAW_Y = 40, 8
DRAW_X, SELECT_X = 16, 64


def w(value: int) -> bytes:
    return (value & 0xFFFF).to_bytes(2)


def l(value: int) -> bytes:
    return (value & 0xFFFFFFFF).to_bytes(4)


def picture(selected: bool) -> list[list[int]]:
    rows = []
    for row in ART:
        if selected:
            row = "".join(SELECTED.get(c, c) for c in row)
        rows.append([0 if c == "." else int(c) for c in row])
    return rows


def plane_data(selected: bool) -> bytes:
    """Plane 0 then plane 1; each row is rounded up to whole 16-bit words."""
    words = (WIDTH + 15) // 16
    out = b""
    for plane in range(DEPTH):
        for row in picture(selected):
            bits = 0
            for x in range(words * 16):
                colour = row[x] if x < WIDTH else 0
                bits = (bits << 1) | ((colour >> plane) & 1)
            out += bits.to_bytes(words * 2)
    return out


def text(value: bytes) -> bytes:
    """A text in the file: its length with the NUL, the text, the NUL."""
    return l(len(value) + 1) + value + b"\0"


def image_header(data_pointer: int) -> bytes:
    return w(0) + w(0) + w(WIDTH) + w(HEIGHT) + w(DEPTH) + l(data_pointer) + bytes([3, 0]) + l(0)


def info_file(variant: str, data: int) -> bytes:
    """The .info file, in the order of the Stoecker description."""
    handmade = variant in ("handmade", "from-picture")
    select = variant == "select"
    project = variant == "project"
    pointer = (lambda offset: 1) if handmade else (lambda offset: data + offset)
    magic = (0, 0) if variant == "no-magic" else (WB_DISKMAGIC, WB_DISKVERSION)
    flags = GADGIMAGE | (GADGHIMAGE if select else 0)
    gadget = (
        l(0)
        + w(0)
        + w(0)
        + w(WIDTH)
        + w(HEIGHT + 1)
        + w(flags)
        + w(RELVERIFY_IMMEDIATE)
        + w(BOOLGADGET)
        + l(pointer(IMAGE))
        + l(pointer(SELIMAGE) if select else 0)
        + l(0)
        + l(0)
        + l(0)
        + w(0)
        + l(0)
    )
    header = (
        w(magic[0])
        + w(magic[1])
        + gadget
        + bytes([WBPROJECT if project else WBTOOL, 0])
        + l(pointer(DEFTOOL) if project else 0)
        + l(pointer(TOOLTYPES))
        + l(NO_ICON_POSITION)
        + l(NO_ICON_POSITION)
        + l(0)
        + l(0)
        + l(STACK)
    )
    assert len(header) == 78
    body = image_header(pointer(PLANES)) + plane_data(False)
    if select:
        body += image_header(pointer(SELPLANES)) + plane_data(True)
    if project:
        body += text(DEFAULT_TOOL)
    body += l((len(TOOL_TYPES) + 1) * 4) + b"".join(text(t) for t in TOOL_TYPES)
    return header + body


def padded(value: bytes, size: int) -> bytes:
    return value[:size] + bytes(size - len(value[:size]))


def result(variant: str) -> bytes:
    """The result block: what GetDiskObject and FindToolType returned."""
    select = variant == "select"
    project = variant == "project"
    flags = GADGIMAGE | (GADGHIMAGE if select else 0)
    image = w(WIDTH) + w(HEIGHT) + w(DEPTH) + bytes([3, 0])
    written = 0 if variant == "from-picture" else 1  # build wrote it, not the program
    out = l(1) + l(written) + l(len(info_file(variant, 0))) + l(1)
    out += w(WB_DISKMAGIC) + w(WB_DISKVERSION)
    out += w(WIDTH) + w(HEIGHT + 1) + w(flags)
    out += bytes([WBPROJECT if project else WBTOOL, 0]) + l(STACK)
    out += image + (image if select else bytes(8))
    out += padded(b"ON", 16)
    out += padded(DEFAULT_TOOL if project else b"", 16)
    out += plane_data(False) + (plane_data(True) if select else bytes(216))
    return padded(out, 512) + l(1) + l(1)  # dos.library, intuition.library


def drawn(variant: str, plane: int) -> bytes:
    """The two screen planes on rows 8 to 25 after DrawImage."""
    rows = [[0] * (ROW_BYTES * 8) for _ in range(HEIGHT)]
    images = [(DRAW_X, picture(False))]
    if variant == "select":
        images.append((SELECT_X, picture(True)))
    for left, pic in images:
        for y, row in enumerate(pic):
            for x, colour in enumerate(row):
                rows[y][left + x] = colour
    out = b""
    for row in rows:
        for byte in range(ROW_BYTES):
            bits = 0
            for x in range(byte * 8, byte * 8 + 8):
                bits = (bits << 1) | ((row[x] >> plane) & 1)
            out += bytes([bits])
    return out


# Variants that give the same result as another variant. `wrong-picture`
# is a control: build made its icon from the selected picture, and the
# model still expects crate.png.
SAME_AS = {
    "wb13": "tool",
    "wb13-from-picture": "from-picture",
    "wrong-picture": "from-picture",
    "wb13-no-magic": "no-magic",
}
# With these variants, build puts icon.library 34.2 of Workbench 1.3 in LIBS:.
WORKBENCH_13 = {"wb13", "wb13-from-picture", "wb13-no-magic"}


def expected_memory(target: str, variant: str | None, data: int) -> dict[str, bytes]:
    name = variant or "tool"
    variant = SAME_AS.get(name, name)
    # The program's own DiskObject is the tool icon unless a variant changes it.
    own = variant if variant in ("project", "select", "no-magic") else "tool"
    diskobject = info_file(own, data)[:78] + bytes(2)
    if target == "a500" and name not in WORKBENCH_13:
        # Kickstart 1.3 has no icon.library in ROM and the disk has no
        # LIBS: drawer. The program carries on with no icon.
        return {
            "diskobject": diskobject,
            "file": bytes(640),
            "result": bytes(512) + l(1) + l(1),
            "drawn_plane0": bytes(720),
            "drawn_plane1": bytes(720),
        }
    return {
        "diskobject": diskobject,
        "file": padded(info_file(variant, data), 640),
        "result": result(variant),
        "drawn_plane0": drawn(variant, 0),
        "drawn_plane1": drawn(variant, 1),
    }
