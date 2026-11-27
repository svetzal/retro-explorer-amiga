"""The model of the keyboard-matrix result, from the sources and the request.

Key codes: Devices_Manual_guide node019D (figure 7-1) and Hardware_Manual_guide
node017A. Matrix layout: KBD_READMATRIX (Includes_and_Autodocs_2 node050F):
key n is bit n MOD 8 of byte n DIV 8, 1 = down, and io_Length must be 13 on
V33/V34. DoIO leaves IOF_QUICK set when the request completes at once
(Devices_Manual_guide node0006). Forbid stops other tasks until Permit or
Wait (node0353), and input.device is a task (node00CE). The tools send no
keys, so every live matrix is zero. It is not derived from main.s.
"""

W, A, S, D, R = 0x11, 0x20, 0x21, 0x22, 0x13
Q, E, PAD_1 = 0x10, 0x12, 0x1D
HELD = [W, A, S, D]  # held bits 0 to 3
PRESS = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, R]  # scan order
QUEUE = 8
RUN_FRAMES = 300

# The keys down at each synthetic poll, and whether the game drains the queue.
SYNTHETIC = [
    (set(), True),
    ({W}, True),
    ({W, A, 0x01}, True),
    ({A, 0x01, R}, True),
    ({S, D, 0x02, 0x03, Q, PAD_1}, True),
    (set(), True),
    ({E, PAD_1}, True),
    (set(PRESS), True),
    (set(), False),
    (set(PRESS), False),
    (set(), False),
    (set(PRESS), True),
]

FIRST, BAND, STRIDE, BANDS = 44, 10, 14, 13
DARK, TOGGLE_OFF = 0x222, 0x00F


def matrix(keys: set[int]) -> bytes:
    """The 13 bytes of KBD_READMATRIX for these keys (for main.s's table)."""
    data = bytearray(13)
    for key in keys:
        data[key // 8] |= 1 << (key % 8)
    return bytes(data)


def decode() -> tuple[bytes, bytes, int]:
    previous, queue, log, held_log, drops = set(), [], [], [], 0
    for keys, drain in SYNTHETIC:
        held_log.append(sum(1 << bit for bit, key in enumerate(HELD) if key in keys))
        for key in PRESS:
            if key in keys and key not in previous:
                if len(queue) < QUEUE:
                    queue.append(key)
                else:
                    drops += 1
        previous = keys
        if drain:
            log += queue
            queue = []
    return bytes(held_log), bytes(log), drops


def word(value: int) -> bytes:
    return value.to_bytes(2, "big")


def long(value: int) -> bytes:
    return value.to_bytes(4, "big")


def expected_memory(variant: str | None = None) -> dict[str, bytes]:
    result = {
        "polls": word(RUN_FRAMES),
        "disp_loop": long(0),  # no task switch while the frames run
        "open_error": bytes(1),
        "handler_calls": long(0),
    }
    if variant in ("input-handler", "input-handler-permit"):
        # Forbid and no Wait: the input.device task never runs the handler.
        return result | {"hand_error": bytes(1)}
    held_log, log, drops = decode()
    return result | {
        "held_log": held_log,
        "press_log": log + bytes(32 - len(log)),
        "nlog": word(len(log)),
        "drops": word(drops),
        "errors": word(0),
        "not_quick": word(0),  # every poll completed at once
        "last_error": bytes(1),
        "actual": long(13),
        "disp_open": long(0),
        "matrix_or": bytes(13),  # no key is down
    }


def rgb(colour: int) -> tuple[int, int, int]:
    """A 4-bit component n shows as n * 17."""
    return tuple(((colour >> shift) & 0xF) * 17 for shift in (8, 4, 0))


def expected_lines(variant: str | None = None) -> dict[int, tuple[int, int, int]]:
    """Bands variant only: no key is down, so the key bands are dark grey and
    the toggle band is blue. The last band pulses, so it is not compared."""
    if variant != "bands":
        return {}
    lines = {}
    for band in range(BANDS - 1):
        top = FIRST + band * STRIDE
        colour = TOGGLE_OFF if band == BANDS - 2 else DARK
        lines |= {line: rgb(colour) for line in range(top, top + BAND)}
        lines |= {line: (0, 0, 0) for line in range(top + BAND, top + STRIDE)}
    return lines


if __name__ == "__main__":
    for keys, drain in SYNTHETIC:
        print(",".join(f"${b:02x}" for b in matrix(keys)), int(drain))
