"""Pack the indexed screen art for the Amiga display."""

from pathlib import Path
from struct import pack

import numpy as np
from PIL import Image

ART = Path(__file__).parent / "art"


def pack_art() -> None:
    pixels = np.asarray(Image.open(ART / "yard-ocs.png").convert("RGB"))
    if pixels.shape != (200, 320, 3) or np.any(pixels % 17):
        raise ValueError("Use a 320 by 200 PNG with RGB444 colours.")

    colours, indices = np.unique(pixels.reshape(-1, 3), axis=0, return_inverse=True)
    if len(colours) > 32:
        raise ValueError("Use at most 32 colours.")
    palette = [(int(r) << 8) | (int(g) << 4) | int(b) for r, g, b in colours // 17]
    palette += [0] * (32 - len(palette))
    planes = (indices >> np.arange(5)[:, None]) & 1
    (ART / "yard-ocs.bin").write_bytes(pack(">32H", *palette) + np.packbits(planes).tobytes())


if __name__ == "__main__":
    pack_art()
