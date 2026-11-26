"""Expected placement and deliveries for the tutorial checkpoints."""


def expected_memory(variant: str | None = None) -> dict[str, bytes]:
    built = variant in ("complete-line", "missing-bend")
    pads = [0] * 8 + [1, 2, 3, 3, 4, 3, 3, 6] + [0, 0, 0, 0, 5, 3, 3, 7]
    if not built:
        pads = [0] * 8 + [1] + [0] * 15
    palette = [7, 0] if built else [0, 0]
    if variant == "wrong-tool":
        palette = [3, 2]
    return {
        "yard": bytes(pads),
        "bins": bytes([3, 3] if built else [0, 0]),
        "palette": bytes(palette),
        "inventory": bytes([0] * 6 if built else [1, 6, 1, 1, 1, 1]),
        "hover": bytes([4 if variant == "hover-tool" else 0]),
    }


def expected_registers() -> dict[str, str]:
    return {"dma_copper": "1", "dma_bitplane": "1", "dma_master": "1"}
