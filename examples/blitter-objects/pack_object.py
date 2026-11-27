"""Write object.i, the blitter source words for PICTURE in expected.py.

Run it after you change the picture:

    uv run python examples/blitter-objects/pack_object.py
"""

from pathlib import Path

from expected import PICTURE

HERE = Path(__file__).parent


def word(row: str, keep) -> int:
    value = 0
    for ch in row:
        value = (value << 1) | (1 if keep(ch) else 0)
    return value


def plane(row: str, p: int) -> str:
    return f"${word(row, lambda ch: ch != '.' and (int(ch, 16) >> p) & 1):04x},0"


def mask(row: str) -> str:
    return f"${word(row, lambda ch: ch != '.'):04x},0"


def main() -> None:
    lines = [
        "; Written by pack_object.py from PICTURE in expected.py. Do not edit.",
        "; Each row of each plane is the object word and a zero word. The zero",
        "; word takes the bits that the shift moves out of the object word.",
        "    ifnd SEPARATE",
        "; Interleaved: for each row, plane 0 to plane 3. The mask repeats for",
        "; each plane row, so that one blit masks all four planes.",
        "object_image:",
        *("        dc.w    " + ",".join(plane(r, p) for p in range(4)) for r in PICTURE),
        "object_mask:",
        *("        dc.w    " + ",".join(mask(r) for _ in range(4)) for r in PICTURE),
        "    else",
        "; Separate planes: all rows of plane 0, then plane 1, and so on. One",
        "; mask serves each plane.",
        "object_image:",
        *("        dc.w    " + ",".join(plane(r, p) for r in PICTURE) for p in range(4)),
        "object_mask:",
        "        dc.w    " + ",".join(mask(r) for r in PICTURE),
        "    endif",
    ]
    (HERE / "object.i").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
