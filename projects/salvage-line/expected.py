"""Check the title and yard pixels against the source PNG."""

from pathlib import Path

from PIL import Image

ART = Path(__file__).parent / "art" / "yard-ocs.png"


def expected_memory() -> dict[str, bytes]:
    image = Image.open(ART).convert("RGB")
    palette = {colour: index for index, colour in enumerate(sorted(set(image.getdata())))}

    def sample(x: int, y: int, plane: int) -> bytes:
        return bytes(
            sum(
                (palette[image.getpixel((x + column + bit, y))] >> plane & 1) << (7 - bit)
                for bit in range(8)
            )
            for column in range(0, 64, 8)
        )

    return {"title": sample(64, 1, 1), "sorter": sample(168, 104, 2)}


def expected_registers() -> dict[str, str]:
    return {"dma_copper": "1", "dma_bitplane": "1", "dma_master": "1"}
