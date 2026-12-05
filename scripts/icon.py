"""Make a Workbench icon (a .info file) from a picture of up to four colours.

The tool writes the OS 1.x/2.x layout of a tool or project icon: the
DiskObject, the first Image and its planes, the selected Image and its planes,
the default tool text and the tool types. On disk a pointer field holds 1
when its part follows. guidance/techniques/workbench-icons.md explains each
field and cites its source; the workbench-icon example checks the bytes with
icon.library.

Each pixel must be a pen number from 0 to 3. A palette picture (PNG mode P)
gives the pen as its palette index. For any other picture, --pens names the
colour of pens 0 to 3, and every pixel must have one of those colours.

    uv run python scripts/icon.py crate.png build/crate.info \\
        --tool-type SOUND=ON --stack 8192
"""

import argparse
import sys
from pathlib import Path
from typing import Literal

from files import atomic_bytes
from PIL import Image, UnidentifiedImageError
from pydantic import BaseModel, ConfigDict, Field, ValidationError, model_validator

# Values from workbench/workbench.i and intuition/intuition.i, as cited in
# guidance/techniques/workbench-icons.md.
DISK_MAGIC, DISK_VERSION = 0xE310, 1
TYPES = {"tool": 3, "project": 4}
HIGHLIGHT = {"complement": 0x0004, "backfill": 0x0005, "image": 0x0006}  # GADGIMAGE + mode
ACTIVATION, GADGET_TYPE = 0x0003, 0x0001  # RELVERIFY|GADGIMMEDIATE, BOOLGADGET
NO_POSITION = 0x80000000
DEPTH, PLANE_PICK = 2, 3
PENS = 4
MAX_TEXT = 127  # a tool type is at most 128 bytes with its NUL


class IconError(ValueError):
    """The picture or the settings cannot make an icon."""


class Icon(BaseModel):
    """The settings of one icon, as in an [icons.<name>] table of amiga.toml."""

    model_config = ConfigDict(frozen=True, extra="forbid")
    picture: str
    selected: str | None = None
    type: Literal["tool", "project"] = "tool"
    default_tool: str | None = None
    tool_types: list[str] = []
    stack: int = Field(default=0, ge=0)
    position: tuple[int, int] | None = None
    highlight: Literal["complement", "backfill", "image"] = "complement"
    pens: list[str] | None = None

    @model_validator(mode="after")
    def _consistent(self) -> "Icon":
        if (self.highlight == "image") != (self.selected is not None):
            raise ValueError("highlight 'image' needs a selected picture, and only it uses one")
        if self.default_tool is not None and self.type != "project":
            raise ValueError("only a project icon has a default tool")
        if self.pens is not None and (
            len(self.pens) != PENS or not all(_is_pen(pen) for pen in self.pens)
        ):
            raise ValueError(f"pens must be {PENS} colours such as '#aabbcc'")
        for text in [*self.tool_types, self.default_tool or ""]:
            if len(text.encode("latin-1", errors="replace")) > MAX_TEXT:
                raise ValueError(f"{text[:20]!r}... is longer than {MAX_TEXT} bytes")
        return self


def _is_pen(text: str) -> bool:
    return (
        len(text) == 7 and text[0] == "#" and all(c in "0123456789abcdefABCDEF" for c in text[1:])
    )


Picture = list[list[int]]


def read_picture(path: Path, pens: list[str] | None) -> Picture:
    """The pen number of each pixel, row by row."""
    try:
        image = Image.open(path)
        image.load()
    except (OSError, UnidentifiedImageError) as error:
        raise IconError(f"{path}: {error}") from error
    if pens is None:
        if image.mode != "P":
            raise IconError(f"{path} is not a palette picture; give the colours of pens 0 to 3")
        return _rows(path, image, lambda index: index)
    colours = {tuple(int(pen[i : i + 2], 16) for i in (1, 3, 5)): n for n, pen in enumerate(pens)}
    return _rows(path, image.convert("RGB"), colours.get)


def _rows(path: Path, image: Image.Image, pen_of) -> Picture:
    width, height = image.size
    pixels = image.load()
    rows = []
    for y in range(height):
        row = []
        for x in range(width):
            pen = pen_of(pixels[x, y])
            if pen is None or not 0 <= pen < PENS:
                raise IconError(f"{path}: pixel ({x}, {y}) {pixels[x, y]} is not pen 0 to 3")
            row.append(pen)
        rows.append(row)
    return rows


def word(value: int) -> bytes:
    return (value & 0xFFFF).to_bytes(2)


def long(value: int) -> bytes:
    return (value & 0xFFFFFFFF).to_bytes(4)


def planes(picture: Picture) -> bytes:
    """Plane 0, then plane 1. Each row is rounded up to whole 16-bit words."""
    width = len(picture[0])
    row_bits = (width + 15) // 16 * 16
    out = b""
    for plane in range(DEPTH):
        for row in picture:
            bits = 0
            for pen in row + [0] * (row_bits - width):
                bits = (bits << 1) | ((pen >> plane) & 1)
            out += bits.to_bytes(row_bits // 8)
    return out


def image(picture: Picture) -> bytes:
    """An Image structure with its data pointer set, then its plane data."""
    width, height = len(picture[0]), len(picture)
    header = word(0) + word(0) + word(width) + word(height) + word(DEPTH)
    return header + long(1) + bytes([PLANE_PICK, 0]) + long(0) + planes(picture)


def text(value: str) -> bytes:
    """The length with the NUL, the Latin-1 text, the NUL."""
    data = value.encode("latin-1") + b"\0"
    return long(len(data)) + data


def disk_object(icon: Icon, width: int, height: int) -> bytes:
    x, y = icon.position or (NO_POSITION, NO_POSITION)
    gadget = (
        long(0) + word(0) + word(0) + word(width) + word(height + 1)
        + word(HIGHLIGHT[icon.highlight]) + word(ACTIVATION) + word(GADGET_TYPE)
        + long(1) + long(1 if icon.selected else 0)
        + long(0) + long(0) + long(0) + word(0) + long(0)
    )  # fmt: skip
    return (
        word(DISK_MAGIC) + word(DISK_VERSION) + gadget + bytes([TYPES[icon.type], 0])
        + long(1 if icon.default_tool is not None else 0) + long(1 if icon.tool_types else 0)
        + long(x) + long(y) + long(0) + long(0) + long(icon.stack)
    )  # fmt: skip


def check_picture(picture: Picture, name: str) -> None:
    if not picture or not picture[0]:
        raise IconError(f"{name} is empty")


def info_file(icon: Icon, normal: Picture, selected: Picture | None = None) -> bytes:
    """The bytes of the .info file."""
    check_picture(normal, "the picture")
    out = disk_object(icon, len(normal[0]), len(normal)) + image(normal)
    if icon.selected is not None:
        if selected is None:
            raise IconError("the icon names a selected picture, but none was given")
        check_picture(selected, "the selected picture")
        out += image(selected)
    if icon.default_tool is not None:
        out += text(icon.default_tool)
    if icon.tool_types:
        out += long((len(icon.tool_types) + 1) * 4)
        out += b"".join(text(entry) for entry in icon.tool_types)
    return out


def make(icon: Icon, folder: Path) -> bytes:
    """Read the pictures, relative to `folder`, and return the .info bytes."""
    normal = read_picture(folder / icon.picture, icon.pens)
    selected = read_picture(folder / icon.selected, icon.pens) if icon.selected else None
    return info_file(icon, normal, selected)


def parse_arguments(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("picture", help="the picture (PNG or another format Pillow reads)")
    parser.add_argument("output", type=Path, help="the .info file to write")
    parser.add_argument("--selected", help="a second picture, shown when the icon is selected")
    parser.add_argument("--type", choices=sorted(TYPES), default="tool")
    parser.add_argument("--default-tool", help="for a project: the program that opens it")
    parser.add_argument("--tool-type", action="append", default=[], help="NAME=value; repeat")
    parser.add_argument("--stack", type=int, default=0, help="stack in bytes; 0: the default")
    parser.add_argument("--position", help="X,Y in the drawer; default: Workbench picks")
    parser.add_argument("--highlight", choices=sorted(HIGHLIGHT), help="default: complement")
    parser.add_argument("--pens", help="colours of pens 0 to 3, e.g. '#aaaaaa,#000000,...'")
    return parser.parse_args(argv)


def icon_from(arguments: argparse.Namespace) -> Icon:
    position = arguments.position and tuple(int(n) for n in arguments.position.split(","))
    return Icon(
        picture=arguments.picture,
        selected=arguments.selected,
        type=arguments.type,
        default_tool=arguments.default_tool,
        tool_types=arguments.tool_type,
        stack=arguments.stack,
        position=position or None,
        highlight=arguments.highlight or ("image" if arguments.selected else "complement"),
        pens=arguments.pens.split(",") if arguments.pens else None,
    )


def main(argv: list[str] | None = None) -> int:
    arguments = parse_arguments(argv)
    try:
        data = make(icon_from(arguments), Path.cwd())
    except (IconError, ValidationError, ValueError) as error:
        print(f"icon failed: {error}", file=sys.stderr)
        return 1
    atomic_bytes(arguments.output, data)
    print(f"{arguments.output}: {len(data)} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
