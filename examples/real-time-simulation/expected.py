"""The toy line after RUN_FRAMES real frames, one step every STEP_FRAMES.

The model comes from the request, not from main.s. A belt has 16 cells. In
each step the item in the last cell leaves and adds its value to the total,
every item moves one cell on, and the new item 7 x step + 3 (low byte)
enters cell 0. The server counts the frames while the main loop counts the
frame wraps, from the same start to the same end, so both are RUN_FRAMES.
No picture may show a torn state.
"""

RUN_FRAMES = 600
STEP_FRAMES = 5
BELT = 16


def model(steps: int) -> tuple[list[int], int]:
    belt, total = [0] * BELT, 0
    for n in range(1, steps + 1):
        total += belt[-1]
        belt = [(7 * n + 3) & 0xFF, *belt[:-1]]
    return belt, total


def expected_memory() -> dict[str, bytes]:
    steps = RUN_FRAMES // STEP_FRAMES
    belt, total = model(steps)
    return {
        "frames": RUN_FRAMES.to_bytes(4, "big"),
        "wraps": RUN_FRAMES.to_bytes(2, "big"),
        "torn": bytes(2),
        "phase": bytes([0]),
        "steps": steps.to_bytes(4, "big"),
        "belt": bytes(belt),
        "total": total.to_bytes(4, "big"),
    }
