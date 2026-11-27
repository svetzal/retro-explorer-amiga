"""Expected placement and deliveries for the yard checkpoints."""

# The pointer starts at the tutorial cursor (YARD_X + 32, TOOL_Y - 6). The
# check sends no mouse input, so it stays there.
CURSOR = (64 + 32, 161 - 6)
POINTER_ROWS = 5
AUDIT_FRAMES = 60


def pointer_words(variant: str | None) -> bytes:
    """SPR0POS and SPR0CTL of a 5 x 5 crosshair centred on the cursor.

    With DIWSTRT $2c81, playfield pixel (x, y) is HSTART $80 + x and
    VSTART 44 + y (guidance/techniques/hardware-sprites.md). POS holds
    VSTART 7-0 and HSTART 8-1. CTL holds VSTOP 7-0 and HSTART bit 0 (HRM
    node00BA, node00BB). VSTOP is the line after the last row.
    """
    # The hover test puts the mouse over the third icon (TOOL_X + 2 x
    # TOOL_WIDTH + 8, TOOL_Y + 8).
    mouse = (16 + 2 * 24 + 8, 161 + 8) if variant == "hover-tool" else CURSOR
    left, top = mouse[0] - 2, mouse[1] - 2
    hstart = 0x80 + left
    vstart = 44 + top
    vstop = vstart + POINTER_ROWS
    pos = (vstart & 0xFF) << 8 | hstart >> 1
    ctl = (vstop & 0xFF) << 8 | hstart & 1
    return pos.to_bytes(2, "big") + ctl.to_bytes(2, "big")


def expected_free_yard(variant: str) -> dict[str, bytes]:
    buildings = bytearray(40)
    facing = bytearray(40)
    for cell, kind in {1: 8, 5: 8, 15: 6, 16: 1, 19: 8, 31: 7, 37: 8, 38: 8}.items():
        buildings[cell] = kind
    buildings[17] = 2
    if variant == "stalled-route":
        buildings[18] = 3
        facing[18] = 2
        stock = [0, 5, 1, 5, 0, 0]
        active = 3
    else:
        buildings[18] = buildings[23] = 5
        facing[23] = 5
        for cell in (13, 14, 21, 22):
            buildings[cell] = 3
        if variant in ("north-route", "backlog"):
            buildings[10:13] = bytes([5, 3, 4])
            buildings[20] = 5
            facing[10], facing[18] = 4, 3
            stock = [0, 1, 0, 1, 0, 0]
        else:
            buildings[12] = 5
            buildings[20] = 4
            buildings[26:29] = bytes([5, 3, 5])
            facing[12], facing[18], facing[20], facing[28] = 4, 5, 3, 3
            stock = [0, 1, 0, 0, 0, 0]
        active = 5
    stalled = variant == "stalled-route"
    queues = {}
    if variant == "backlog":
        # The gatherer sends faster than the sorter accepts. Scrap fills
        # all three slots of the cells in front of the sorter and of the
        # bend after the gatherer.
        for slot in ("back", "middle", "front"):
            queues[f"sorter_queue_{slot}"] = bytes([1, 1])
            queues[f"gatherer_queue_{slot}"] = bytes([1])
    return {
        **queues,
        "stage": bytes([255]),
        "free_yard": bytes(buildings),
        "facing": bytes(facing),
        "inventory": bytes(stock),
        "palette": bytes([active, 0]),
        "bins": bytes([0, 0] if stalled else [3, 3]),
        "gatherer_stall": bytes([255 if stalled else 0]),
    }


def expected_memory(variant: str | None = None) -> dict[str, bytes]:
    shown = {"pointer": pointer_words(variant)}
    if variant in ("flicker-audit", "draw-shown"):
        # Every frame draws into the hidden buffer only, and each switch
        # waits for a true frame wrap.
        audit = AUDIT_FRAMES.to_bytes(2, "big") + bytes(4)
        return {**shown, "display_audit": audit}
    if variant in ("north-route", "south-route", "stalled-route", "backlog"):
        return {**shown, **expected_free_yard(variant)}
    built = variant in ("complete-line", "missing-bend")
    pads = [0] * 8 + [1, 2, 3, 3, 4, 3, 3, 6] + [0, 0, 0, 0, 5, 3, 3, 7]
    if not built:
        pads = [0] * 8 + [1] + [0] * 15
    palette = [7, 0] if built else [0, 0]
    if variant == "wrong-tool":
        palette = [3, 2]
    return {
        **shown,
        "yard": bytes(pads),
        "bins": bytes([3, 3] if built else [0, 0]),
        "palette": bytes(palette),
        "inventory": bytes([0] * 6 if built else [1, 6, 1, 1, 1, 1]),
        "hover": bytes([4 if variant == "hover-tool" else 0]),
        "stage": bytes([0]),
    }


def expected_registers() -> dict[str, str]:
    return {"dma_copper": "1", "dma_bitplane": "1", "dma_master": "1"}
