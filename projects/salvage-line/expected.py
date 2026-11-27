"""Expected placement and deliveries for the yard checkpoints."""

from pathlib import Path

# The pointer starts at the tutorial cursor (YARD_X + 32, TOOL_Y - 6). The
# check sends no mouse input, so it stays there.
CURSOR = (64 + 32, 161 - 6)
POINTER_ROWS = 5
AUDIT_FRAMES = 60
RT_FRAMES = 300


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


# --- The production line model -------------------------------------------
# An independent model of the rules in README.md ("Rates, capacity and
# queues", "Build your own line"). It resolves each cell after the cell
# that it feeds, so a full belt moves as one train.
EMPTY, JUNK, GATHERER, BELT, SORTER, BEND, PLASTIC_BIN, STEEL_BIN, ROCK = range(9)
SCRAP, PLASTIC, STEEL = 1, 2, 3
GOAL = 3
MOVED = 0x80
STALL = 0xFF  # the game sets a stall flag with st
EAST, SOUTH, WEST, NORTH = range(4)
GRID_WIDTH = 8
# The README table. A wait of n steps lets the next item through n steps on.
CAPACITY = {GATHERER: 1, BELT: 3, SORTER: 1, BEND: 3, PLASTIC_BIN: 2, STEEL_BIN: 2}
ENTRY = {BELT: 1, SORTER: 10, BEND: 1, PLASTIC_BIN: 1, STEEL_BIN: 1}
EXIT = {GATHERER: 6, BELT: 1, SORTER: 1, BEND: 1}
BIN_MATERIAL = {PLASTIC_BIN: PLASTIC, STEEL_BIN: STEEL}
MACHINES = (BELT, SORTER, BEND)
# The world's workshop (workshop.s) has the number of the yards' rock: no
# yard has a workshop, and the line treats both as cells with no capacity.
# Its facing is its part. A part costs plastic and steel when it starts and
# is done WORK_STEPS steps later.
WORKSHOP = ROCK
FRAME, CASING, MOTOR = range(3)
PART_COSTS = {FRAME: (0, 3), CASING: (3, 0), MOTOR: (1, 2)}
WORK_STEPS = 60
MAX_PARTS = 99
MAX_RESOURCE = 9999


class Line:
    def __init__(
        self,
        buildings: bytes,
        facing: bytes,
        world: bool = False,
        resources: tuple[int, int] = (0, 0),
    ) -> None:
        # The world has no goal: the line never stops. Its bins add to the
        # resources, up to 9999 of each, and its workshops spend them.
        self.world = world
        self.resources = list(resources)
        self.parts = [0, 0, 0]
        self.work = [0] * len(buildings)  # the part in work plus one, or 0
        self.kind = list(buildings)
        self.facing = list(facing)
        self.cells = len(buildings)
        self.back = [0] * self.cells
        self.middle = [0] * self.cells
        self.front = [0] * self.cells
        self.entry_wait = [0] * self.cells
        self.exit_wait = [0] * self.cells
        self.stalled = [0] * self.cells
        self.totals = {PLASTIC_BIN: 0, STEEL_BIN: 0}
        # The side that each building's last item came in from.
        self.entry_dir = [0] * self.cells
        self.sorter_output = PLASTIC

    def neighbour(self, cell: int, direction: int) -> int | None:
        column, row = cell % GRID_WIDTH, cell // GRID_WIDTH
        column += (1, 0, -1, 0)[direction]
        row += (0, 1, 0, -1)[direction]
        if not 0 <= column < GRID_WIDTH or not 0 <= row < self.cells // GRID_WIDTH:
            return None
        return row * GRID_WIDTH + column

    def input_side(self, cell: int) -> int:
        """The side that a belt, sorter or bend takes items from."""
        facing = self.facing[cell]
        if self.kind[cell] != BEND:
            return (facing + 2) % 4  # opposite the primary output
        # A bend turns from the previous direction, or the next when mirrored.
        return (facing + (1 if facing & 4 else -1)) % 4

    def count(self, cell: int) -> int:
        return sum(bool(s[cell]) for s in (self.back, self.middle, self.front))

    def goal_met(self) -> bool:
        return all(total == GOAL for total in self.totals.values())

    def step(self, past_goal: bool = False) -> None:
        for slots in (self.back, self.middle, self.front):
            for cell in range(self.cells):
                slots[cell] &= ~MOVED
        if self.goal_met() and not past_goal and not self.world:
            return  # a stopped line has no item in motion
        for waits in (self.entry_wait, self.exit_wait):
            for cell in range(self.cells):
                waits[cell] = max(0, waits[cell] - 1)
        self.stalled = [0] * self.cells
        self.done = [k not in CAPACITY for k in self.kind]
        for cell in reversed(range(self.cells)):
            self.resolve(cell, set())
        if self.world:
            self.run_workshops()

    def run_workshops(self) -> None:
        # The game runs the workshops from the last building of its list to
        # the first. The checks add workshops in cell order, so the cells go
        # from last to first.
        for cell in reversed(range(self.cells)):
            if self.kind[cell] != WORKSHOP:
                continue
            if self.work[cell]:
                part = self.work[cell] - 1
                if self.exit_wait[cell] or self.parts[part] >= MAX_PARTS:
                    continue
                self.parts[part] += 1
                self.work[cell] = 0
            part = self.facing[cell]
            plastic, steel = PART_COSTS[part]
            if plastic > self.resources[0] or steel > self.resources[1]:
                continue  # wait for the resources
            self.resources[0] -= plastic
            self.resources[1] -= steel
            self.work[cell] = part + 1
            self.exit_wait[cell] = WORK_STEPS

    def resolve(self, cell: int, waiting: set[int]) -> None:
        if self.done[cell]:
            return
        kind = self.kind[cell]
        if kind in BIN_MATERIAL:
            if self.middle[cell]:
                # A bin counts the item at its centre.
                self.middle[cell] = 0
                limit = MAX_RESOURCE if self.world else GOAL
                self.totals[kind] = min(limit, self.totals[kind] + 1)
                if self.world:
                    pool = 0 if kind == PLASTIC_BIN else 1
                    self.resources[pool] = min(MAX_RESOURCE, self.resources[pool] + 1)
            self.close_up(cell)
            self.done[cell] = True
            return
        if self.front[cell]:
            self.send(cell, waiting)
        self.close_up(cell)
        if kind == GATHERER and self.count(cell) == 0:
            pile = self.neighbour(cell, (self.facing[cell] + 2) % 4)
            if pile is not None and self.kind[pile] == JUNK:
                self.back[cell] = SCRAP | MOVED
                self.entry_dir[cell] = (self.facing[cell] + 2) % 4
            else:
                self.stalled[cell] = STALL
        self.done[cell] = True

    def send(self, cell: int, waiting: set[int]) -> None:
        item = self.front[cell]
        direction = self.facing[cell] % 4
        if self.kind[cell] == SORTER and item == STEEL:
            direction = (direction + 1) % 4  # steel leaves to the right
        target = self.neighbour(cell, direction)
        if not self.connects(target, direction, item):
            self.stalled[cell] = STALL
            return
        if not self.done[target]:
            if target in waiting:
                return  # a closed loop holds its items
            self.resolve(target, waiting | {cell})
        if self.back[target] or self.count(target) >= CAPACITY[self.kind[target]]:
            return  # a queue, not a fault
        if self.exit_wait[cell] or self.entry_wait[target]:
            return
        self.exit_wait[cell] = EXIT[self.kind[cell]]
        self.entry_wait[target] = ENTRY[self.kind[target]]
        self.back[target] = item | MOVED
        self.entry_dir[target] = (direction + 2) % 4
        self.front[cell] = 0

    def connects(self, target: int | None, direction: int, item: int) -> bool:
        if target is None:
            return False
        kind = self.kind[target]
        if kind in BIN_MATERIAL:
            return BIN_MATERIAL[kind] == item
        if kind not in MACHINES or (kind == SORTER and item != SCRAP):
            return False
        return self.input_side(target) == (direction + 2) % 4

    def close_up(self, cell: int) -> None:
        moves_up = self.kind[cell] not in BIN_MATERIAL and not self.front[cell]
        if moves_up and self.middle[cell]:
            item = self.middle[cell]
            if self.kind[cell] == SORTER:
                # Scrap leaves the centre sorted, plastic then steel.
                item = self.sorter_output
                self.sorter_output ^= PLASTIC ^ STEEL
            self.front[cell] = item | MOVED
            self.middle[cell] = 0
        if not self.middle[cell] and self.back[cell]:
            self.middle[cell] = self.back[cell] | MOVED
            self.back[cell] = 0


def run_line(
    buildings: bytes,
    facing: bytes,
    steps: int,
    past_goal: bool = False,
    world: bool = False,
    resources: tuple[int, int] = (0, 0),
) -> Line:
    line = Line(buildings, facing, world, resources)
    for _ in range(steps):
        line.step(past_goal)
    return line


# --- The game's building list ---------------------------------------------
# The game does not keep a grid. It keeps a list of up to 64 buildings,
# numbered in the order that they were added, with one 64-byte field for
# each value, and two maps of the 8 x 5 cells: the terrain and the number
# of the building on each cell plus one (tutorial.s, the state block). The
# adapter below converts the model's grid into that layout.
LIST_SIZE = 64
MAP_CELLS = 40
TUTORIAL_TERRAIN = {8: JUNK}
# The second yard (art/yard.bin): junk, rocks and the two fixed bins.
YARD_TERRAIN = {1: 8, 5: 8, 15: 6, 16: 1, 19: 8, 31: 7, 37: 8, 38: 8}
# The order in which the tests add buildings gives their numbers. The
# tutorial test (tutorial.s test_line) clicks the pads in pad_order.
TUTORIAL_ORDER = [9, 10, 11, 12, 13, 14, 15, 20, 21, 22, 23]
# enter_yard (yard.s) adds the fixed bins in cell order. Then the route
# tests click the cells of test_layout (yard.s). The south route first
# places a belt on cell 18 and lifts it again. It was the last building,
# so the next building gets its number.
YARD_BINS = [15, 31]
YARD_ROUTES = {
    "stalled-route": [17, 18],
    "north-route": [17, 18, 10, 11, 12, 13, 14, 20, 21, 22, 23],
    "south-route": [17, 18, 26, 27, 28, 20, 12, 13, 14, 21, 22, 23],
}
YARD_ROUTES["backlog"] = YARD_ROUTES["north-route"]


def build_list(operations: list[tuple[str, int]]) -> list[int]:
    """The building list after ("add", cell) and ("lift", cell) operations.

    A new building goes at the end. Lift moves the last building into the
    gap, so the list stays compact (README, "The building list").
    """
    order: list[int] = []
    for operation, cell in operations:
        if operation == "add":
            order.append(cell)
        else:
            gap = order.index(cell)
            order[gap] = order[-1]
            order.pop()
    return order


# The lift-middle test adds belts on cells 27 and 28, lifts 27, builds the
# north route, then lifts 28 (yard.s, LIFT_MIDDLE).
YARD_ROUTES["lift-middle"] = build_list(
    [("add", 27), ("add", 28), ("lift", 27)]
    + [("add", cell) for cell in YARD_ROUTES["north-route"]]
    + [("lift", 28)]
)


def list_memory(line: Line, order: list[int], terrain: dict[int, int]) -> dict:
    """The model's state in the game's layout: building n is on order[n]."""
    holders = [cell for cell in range(line.cells) if line.kind[cell] in CAPACITY]
    if sorted(order) != holders:
        raise AssertionError(f"the order {order} does not cover {holders}")

    def field(values: list[int]) -> bytes:
        return bytes([values[cell] for cell in order] + [0] * (LIST_SIZE - len(order)))

    occupancy = bytearray(MAP_CELLS)
    for number, cell in enumerate(order):
        occupancy[cell] = number + 1
    ground = bytearray(MAP_CELLS)
    for cell, kind in terrain.items():
        ground[cell] = kind
    return {
        "terrain": bytes(ground),
        "occupancy": bytes(occupancy),
        "buildings": len(order).to_bytes(2, "big"),
        "building_type": field(line.kind),
        "building_facing": field(line.facing),
        "building_column": field([cell % GRID_WIDTH for cell in range(line.cells)]),
        "building_row": field([cell // GRID_WIDTH for cell in range(line.cells)]),
        "slots": field(line.back) + field(line.middle) + field(line.front),
        "stalled": field(line.stalled),
        "bins": bytes([line.totals[PLASTIC_BIN], line.totals[STEEL_BIN]]),
        "sorter_output": bytes([line.sorter_output]),
    }


def free_yard_layout(variant: str) -> tuple[bytes, bytes]:
    """The buildings and their facing after the test builds its route."""
    buildings, facing, _, _ = build_free_yard(variant)
    return buildings, facing


def build_free_yard(variant: str) -> tuple[bytes, bytes, list[int], int]:
    buildings = bytearray(40)
    facing = bytearray(40)
    for cell, kind in YARD_TERRAIN.items():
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
        if variant in ("north-route", "backlog", "lift-middle"):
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
    return bytes(buildings), bytes(facing), stock, active


def free_yard_memory(variant: str, steps: int, past_goal: bool) -> dict:
    buildings, facing = free_yard_layout(variant)
    line = run_line(buildings, facing, steps, past_goal)
    return list_memory(line, YARD_BINS + YARD_ROUTES[variant], YARD_TERRAIN)


def expected_free_yard(variant: str) -> dict[str, bytes]:
    _, _, stock, active = build_free_yard(variant)
    stalled = variant == "stalled-route"
    # The test builds the route, runs 300 steps, then clears the moved marks.
    line = free_yard_memory(variant, 300, variant == "backlog")
    line["slots"] = bytes(b & ~MOVED & 0xFF for b in line["slots"])
    if line["bins"] != bytes([0, 0] if stalled else [GOAL, GOAL]):
        raise AssertionError(f"the model misses the goal: {line['bins']!r}")
    queues = {}
    if variant == "backlog":
        # The gatherer sends faster than the sorter accepts. Scrap fills
        # all three slots of the cells in front of the sorter and of the
        # bend after the gatherer.
        for slot in ("back", "middle", "front"):
            queues[f"sorter_queue_{slot}"] = bytes([1, 1])
            queues[f"gatherer_queue_{slot}"] = bytes([1])
    return {
        **line,
        **queues,
        "stage": bytes([255]),
        "inventory": bytes(stock),
        # Lift mode is the tool after the last lift.
        "palette": bytes([255 if variant == "lift-middle" else active, 0]),
        "gatherer_stall": bytes([255 if stalled else 0]),
    }


# --- The world -----------------------------------------------------------
# An independent model of the rules at the top of world.s.
WORLD_SIZE = 128
WORLD_SEED = 0x5A1F0E37
REGION = 16
REGIONS = WORLD_SIZE // REGION
PILE_CHANCE = 4
PILE_MARGIN = 2
ROCK_CHANCE = 32
START_REGION = (REGIONS // 2) * REGIONS + REGIONS // 2
WORLD_PILE, WORLD_ROCK = 1, 8


class Random:
    """A 32-bit xorshift generator with the shifts 13, 17 and 5."""

    def __init__(self, seed: int) -> None:
        self.state = seed

    def below(self, n: int) -> int:
        x = self.state
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        self.state = x
        return (x >> 16) * n >> 16


def generate_world(seed: int = WORLD_SEED) -> bytes:
    rng = Random(seed)
    world = bytearray(WORLD_SIZE * WORLD_SIZE)
    for region in range(REGIONS * REGIONS):
        has_pile = rng.below(PILE_CHANCE) == 0
        column = rng.below(REGION - 2 * PILE_MARGIN)
        row = rng.below(REGION - 2 * PILE_MARGIN)
        if has_pile or region == START_REGION:
            y = region // REGIONS * REGION + row + PILE_MARGIN
            x = region % REGIONS * REGION + column + PILE_MARGIN
            world[y * WORLD_SIZE + x] = WORLD_PILE
    for y in range(WORLD_SIZE):
        for x in range(WORLD_SIZE):
            if rng.below(ROCK_CHANCE) or world[y * WORLD_SIZE + x]:
                continue
            near = [
                world[(y + dy) * WORLD_SIZE + x + dx]
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))
                if 0 <= x + dx < WORLD_SIZE and 0 <= y + dy < WORLD_SIZE
            ]
            if WORLD_PILE not in near:
                world[y * WORLD_SIZE + x] = WORLD_ROCK
    return bytes(world)


def expected_real_time() -> dict[str, bytes]:
    """The backlog yard after 300 test steps, then 300 real frames.

    The interrupt runs one step every 5 frames however slow the pictures
    are, so it runs 300 / 5 = 60 steps. No step runs while a picture holds
    the state.
    """
    line = free_yard_memory("backlog", 300 + RT_FRAMES // 5, past_goal=True)
    steps = (RT_FRAMES // 5).to_bytes(2, "big")
    simulation = steps + bytes(2) + RT_FRAMES.to_bytes(2, "big")
    return {**line, "simulation": simulation}


# The world view, from guidance/techniques/smooth-scrolling.md: a ring
# bitmap for each display buffer, linear in x and circular in y. World pixel
# (x, y) of plane p is at x / 8 + p * 48 + (y mod 168) * 192, after two
# bytes of padding. Each buffer draws the tiles that its view needs and its
# held range lacks.
TILE = 24
VIEW = (320, 144)
RING_PLANE = 48
RING_ROW = 4 * RING_PLANE
RING_ROWS = 7 * TILE
RING_PAD = 2
RING_BYTES = RING_PAD + (RING_ROWS + 4) * RING_ROW
FIRST_SHOWN = 0x2C
VIEW_START = (64 * TILE - VIEW[0] // 2, 64 * TILE - VIEW[1] // 2)
PAN_PATH = [(40, 3, 0), (60, 0, 2), (30, -2, -3), (6, 5, 4), (25, -1, 1)]
WORLD_ART = Path(__file__).parent / "art" / "world.bin"
TILE_COPY = 24 * 4 * 4  # 24 rows, 4 planes, 2 words
WORLD_TILES = 31  # terrain 0-5, buildings 6-30; the masks follow
GROUND_TILES = (0, 1, 2, 0, 1, 2, 0, 3)  # scrub (3) in one cell of eight


def world_tile(world: bytes, column: int, row: int) -> int:
    """Pile 4, rock 5, else a ground tile from a 16-bit hash of the cell."""
    code = world[row * WORLD_SIZE + column]
    if code == 1:
        return 4
    if code == 8:
        return 5
    a = 0x9E * column + 0x3B * row
    b = (column ^ (row << 3)) * (row ^ (column << 2) ^ 0x55)
    h = (a ^ b) & 0xFFFF
    h ^= h >> 5
    return GROUND_TILES[h & 7]


def draw_tile(
    ring: bytearray, art: bytes, world: bytes, column: int, row: int, buildings: dict[int, int]
) -> None:
    tile = buildings.get(row * WORLD_SIZE + column, world_tile(world, column, row))
    odd = column & 1
    source = tile * 2 * TILE_COPY + odd * TILE_COPY
    mask = WORLD_TILES * 2 * TILE_COPY + odd * TILE_COPY
    left = column * TILE // 8 - odd  # the word that holds the tile's left pixel
    base = RING_PAD + left + (row % 7) * TILE * RING_ROW
    for y in range(TILE):
        for plane in range(4):
            for i in range(4):
                at = base + y * RING_ROW + plane * RING_PLANE + i
                a = art[mask + (y * 4 + plane) * 4 + i]
                b = art[source + (y * 4 + plane) * 4 + i]
                ring[at] = (b & a) | (ring[at] & ~a & 0xFF)


def needed(x: int, y: int) -> tuple[int, int, int, int]:
    return x // TILE, (x + VIEW[0] - 1) // TILE, y // TILE, (y + VIEW[1] - 1) // TILE


def view_copper(x: int, y: int, ring: int) -> bytes:
    """BPLCON1, the wrap WAIT word and the plane 1 pointers at the top and
    at the wrap, for a view of the ring at address `ring` (H1, D1 in the
    guide). With no wrap in the view, the last line gets the pointers that
    the fetch reaches anyway."""
    first = -(-x // 16) * 16 - 16
    delay = first + 16 - x
    top = y % RING_ROWS
    wrap = RING_ROWS - top
    reload = ring + first // 8
    if wrap > VIEW[1] - 1:
        wrap = VIEW[1] - 1
        reload = ring + first // 8 + (top + wrap) * RING_ROW
    return b"".join(
        (
            (delay * 0x11).to_bytes(2, "big"),
            (((FIRST_SHOWN + wrap) << 8) | 1).to_bytes(2, "big"),
            (ring + first // 8 + top * RING_ROW).to_bytes(4, "big"),
            reload.to_bytes(4, "big"),
        )
    )


REPORT_BYTES = 16


def pan_views() -> list[tuple[int, int]]:
    """The view of each picture on the scripted path."""
    x, y = VIEW_START
    views = [(x, y)]
    for steps, dx, dy in PAN_PATH:
        for _ in range(steps):
            x, y = x + dx, y + dy
            views.append((x, y))
    return views


# The keys test: synthetic held keys for each picture, with no counted
# frames, so each picture pans SCROLL_SPEED pixels. The view stays inside
# the world.
SCROLL_SPEED = 3
VIEW_MAX = (WORLD_SIZE * TILE - VIEW[0], WORLD_SIZE * TILE - VIEW[1])
KEY_SCRIPT = [(4, "SD"), (30, "WA"), (20, "A"), (10, "S"), (2, "")]
KEY_STEP = {"W": (0, -1), "A": (-1, 0), "S": (0, 1), "D": (1, 0)}


def key_views() -> list[tuple[int, int]]:
    x, y = VIEW_MAX[0] - 4, VIEW_MAX[1] - 4
    views = [(x, y)]
    for pictures, keys in KEY_SCRIPT:
        for _ in range(pictures):
            for key in keys:
                dx, dy = KEY_STEP[key]
                x += dx * SCROLL_SPEED
                y += dy * SCROLL_SPEED
            x = min(max(x, 0), VIEW_MAX[0])
            y = min(max(y, 0), VIEW_MAX[1])
            views.append((x, y))
    return views


def expected_world_view(
    data: int,
    views: list[tuple[int, int]],
    change: tuple[int, dict[int, int], set[int]] | None = None,
) -> dict[str, bytes]:
    """`change` is (picture, building tiles by cell, changed cells): before
    that picture, the buildings change and each buffer must draw the
    changed cells that its new range holds."""
    world = generate_world()
    art = WORLD_ART.read_bytes()
    rings = [bytearray(RING_BYTES), bytearray(RING_BYTES)]
    held: list[tuple[int, int, int, int] | None] = [None, None]
    buildings: dict[int, int] = {}
    pending: list[set[int]] = [set(), set()]
    for picture, (x, y) in enumerate(views):
        if change and picture == change[0]:
            buildings = change[1]
            pending = [set(change[2]), set(change[2])]
        buffer = picture % 2
        left, right, top, bottom = needed(x, y)
        old = held[buffer]
        for row in range(top, bottom + 1):
            for column in range(left, right + 1):
                inside = old and old[0] <= column <= old[1] and old[2] <= row <= old[3]
                if not inside:
                    draw_tile(rings[buffer], art, world, column, row, buildings)
        held[buffer] = (left, right, top, bottom)
        for cell in sorted(pending[buffer]):
            column, row = cell % WORLD_SIZE, cell // WORLD_SIZE
            if left <= column <= right and top <= row <= bottom:
                draw_tile(rings[buffer], art, world, column, row, buildings)
        pending[buffer] = set()
    x, y = views[-1]
    shown = (len(views) - 1) % 2
    ring = data + REPORT_BYTES + RING_PAD + shown * RING_BYTES
    report = x.to_bytes(2, "big") + y.to_bytes(2, "big") + view_copper(x, y, ring)
    return {"view_report": report, "ring0": bytes(rings[0]), "ring1": bytes(rings[1])}


# The world build: the tutorial line beside the pile at world cell (89, 72),
# as an 8 x 2 window of the world with the pile at its left. Building n of
# the list is on window cell BUILD_ORDER[n]. A spare belt is placed on window
# cell 10, turned twice, then lifted.
BUILD_PILE = (89, 72)
BUILD_VIEW = (BUILD_PILE[0] * TILE - 36, BUILD_PILE[1] * TILE - 28)
BUILD_KINDS = [JUNK, GATHERER, BELT, BELT, SORTER, BELT, BELT, PLASTIC_BIN]
BUILD_KINDS += [EMPTY] * 4 + [BEND, BELT, BELT, STEEL_BIN]
BUILD_ORDER = [1, 2, 3, 4, 5, 6, 7, 12, 13, 14, 15]
BUILD_SPARE = 10
# The cost of each tool in the world (view.s world_costs), plastic and
# steel, and the resources when the world opens.
COSTS = {GATHERER: (2, 4), BELT: (0, 1), SORTER: (2, 3), BEND: (0, 1)}
COSTS |= {PLASTIC_BIN: (1, 2), STEEL_BIN: (1, 2), WORKSHOP: (4, 6)}
START_RESOURCES = (10, 24)
# The workshops check (worldplay.s, WORLD_WORKSHOPS) starts with more, then
# adds a frame workshop on window cell 9 and a motor workshop on cell 11.
WORKSHOP_START = (20, 40)
WORKSHOP_CELLS = {9: FRAME, 11: MOTOR}
BUILDING_TILES = {GATHERER: 6, BELT: 10, SORTER: 14, BEND: 18, PLASTIC_BIN: 26, STEEL_BIN: 27}


def world_cell(window_cell: int) -> int:
    column = BUILD_PILE[0] + window_cell % GRID_WIDTH
    row = BUILD_PILE[1] + window_cell // GRID_WIDTH
    return row * WORLD_SIZE + column


def expected_world_build(workshops: bool = False) -> dict[str, bytes]:
    world = generate_world()
    for window_cell, kind in enumerate(BUILD_KINDS + [EMPTY]):
        expected = 1 if kind == JUNK else 0
        if window_cell < len(BUILD_KINDS) and world[world_cell(window_cell)] != expected:
            raise AssertionError(f"window cell {window_cell} is not free ground")
    kinds, facing, order = list(BUILD_KINDS), [0] * len(BUILD_KINDS), list(BUILD_ORDER)
    plastic, steel = WORKSHOP_START if workshops else START_RESOURCES
    if workshops:
        for cell, part in WORKSHOP_CELLS.items():
            kinds[cell], facing[cell] = WORKSHOP, part
            order.append(cell)
    # The spare belt is paid for, then returned in full when it is lifted.
    # Every click comes before the first step.
    for cell in order:
        plastic -= COSTS[kinds[cell]][0]
        steel -= COSTS[kinds[cell]][1]
        if plastic < 0 or steel < 0:
            raise AssertionError("the starting resources do not pay for the build")
    line = run_line(bytes(kinds), bytes(facing), 300, world=True, resources=(plastic, steel))

    def field(values: list[int]) -> bytes:
        return bytes([values[cell] for cell in order] + [0] * (LIST_SIZE - len(order)))

    plastic, steel = line.resources
    return {
        "buildings": len(order).to_bytes(2, "big"),
        "building_type": field(line.kind),
        "building_facing": field(line.facing),
        "building_column": field([world_cell(c) % WORLD_SIZE for c in range(16)]),
        "building_row": field([world_cell(c) // WORLD_SIZE for c in range(16)]),
        # The test clears the moved marks after the last step.
        "slots": bytes(b & 0x7F for b in field(line.back) + field(line.middle) + field(line.front)),
        "stalled": field(line.stalled),
        # In the world the bins add to the resources, not to the bin totals.
        "bins": bytes(2),
        "resources": plastic.to_bytes(2, "big") + steel.to_bytes(2, "big"),
        "sorter_output": bytes([line.sorter_output]),
        "parts": bytes(line.parts),
        "inventory": bytes(6),
        # The last click was Lift (lift mode stays on), or the motor
        # workshop. The spare belt and the motor workshop both have two turns.
        "palette": bytes([WORKSHOP if workshops else 0xFF, 0]),
        "turn": bytes([2]),
    }


def expected_world_build_view(data: int, cargo: bool = False) -> dict[str, bytes]:
    tiles = {world_cell(c): BUILDING_TILES[BUILD_KINDS[c]] for c in BUILD_ORDER}
    changed = set(tiles) | {world_cell(BUILD_SPARE)}
    pictures = 6 if cargo else 4
    memory = expected_world_view(data, [BUILD_VIEW] * pictures, (2, tiles, changed))
    if cargo:
        line = run_line(bytes(BUILD_KINDS), bytes(len(BUILD_KINDS)), 300, world=True)
        for name in ("ring0", "ring1"):
            ring = bytearray(memory[name])
            for x, y, item in line_items(line):
                draw_item(ring, x, y, item)
            memory[name] = bytes(ring)
    return memory


# Items on the line (cargo.s), from the request for the drawing: a slot's
# item sits 4, 12 or 20 pixels along its building's path, which runs from
# the entry edge to the centre, then to the exit edge. The sorter sends
# steel to its right. The check clears the moved marks, so no item lags.
VECTORS = [(1, 0), (0, 1), (-1, 0), (0, -1)]
CARGO_ART = Path(__file__).parent / "art" / "cargo.bin"
ITEM_BYTES = 6 * 4 * 4  # 6 rows, 4 planes, 2 words


def line_items(line: Line) -> list[tuple[int, int, int]]:
    """Top-left world pixel and kind of each item, in the game's draw order:
    front slots, then middle, then back, each from the last building."""
    items = []
    for slot, slots in ((2, line.front), (1, line.middle), (0, line.back)):
        for cell in reversed(BUILD_ORDER):
            item = slots[cell] & 0x7F
            if not item:
                continue
            along = slot * 8 + 4
            if along < TILE // 2:
                distance, direction = TILE // 2 - along, line.entry_dir[cell]
            else:
                direction = line.facing[cell] % 4
                if line.kind[cell] == SORTER and item == STEEL:
                    direction = (direction + 1) % 4
                distance = along - TILE // 2
            world = world_cell(cell)
            x = (world % WORLD_SIZE) * TILE + TILE // 2 + VECTORS[direction][0] * distance
            y = (world // WORLD_SIZE) * TILE + TILE // 2 + VECTORS[direction][1] * distance
            items.append((x - 4, y - 3, item))
    return items


def draw_item(ring: bytearray, x: int, y: int, item: int) -> None:
    """Cookie-cut one 8 x 6 item, shifted right by x mod 16 over two words."""
    if y % RING_ROWS > RING_ROWS - 6:
        raise AssertionError("the check expects no item across the ring wrap")
    art = CARGO_ART.read_bytes()
    image = (item - 1) * 2 * ITEM_BYTES
    shift = x % 16
    base = RING_PAD + (x // 16) * 2 + (y % RING_ROWS) * RING_ROW
    for row in range(6):
        for plane in range(4):
            at = (row * 4 + plane) * 4
            b = int.from_bytes(art[image + at : image + at + 4], "big") >> shift
            a = (
                int.from_bytes(art[image + ITEM_BYTES + at : image + ITEM_BYTES + at + 4], "big")
                >> shift
            )
            spot = base + row * RING_ROW + plane * RING_PLANE
            c = int.from_bytes(ring[spot : spot + 4], "big")
            ring[spot : spot + 4] = ((a & b) | (~a & c & 0xFFFFFFFF)).to_bytes(4, "big")


# Slot n holds tool n + 1 (tool IDs start at 2). key-turns: the belt (slot
# 2, tool 3) turned 5 times, then the bend (slot 4, tool 5), which starts at
# facing 0 and turns 5 times: 5 mod 8.
KEY_PICKS = {"palette": bytes([5 + 1, 0])}
KEY_TURNS = {"palette": bytes([4 + 1, 0]), "turn": bytes([5 % 8]), "stage": bytes([0xFF])}
# Next Yard opens the world: the starting resources, no stock, no
# buildings, and not the yard.
WORLD_START = {
    "inventory": bytes(6),
    "resources": START_RESOURCES[0].to_bytes(2, "big") + START_RESOURCES[1].to_bytes(2, "big"),
    "parts": bytes(3),
}
NEXT_WORLD = WORLD_START | {"buildings": bytes(2), "stage": bytes([0])}
# With no resources, the world build places nothing.
WORLD_BROKE = {"buildings": bytes(2), "resources": bytes(4), "building_type": bytes(LIST_SIZE)}

WORLD_AND_KEY_VARIANTS = {
    ("world", "wrong-seed"): lambda data: {"world": generate_world()},
    ("world-pan", "shared-edges", "wrong-delay", "no-wrap"): lambda data: expected_world_view(
        data, pan_views()
    ),
    ("world-keys", "no-clamp"): lambda data: expected_world_view(data, key_views()),
    ("key-picks",): lambda data: KEY_PICKS,
    ("key-turns", "no-edge"): lambda data: KEY_TURNS,
    ("next-world",): lambda data: NEXT_WORLD,
    ("world-start",): lambda data: WORLD_START,
    ("world-build", "bin-totals", "free-build"): lambda data: expected_world_build(),
    ("world-broke", "no-afford"): lambda data: WORLD_BROKE,
    ("workshops", "free-parts"): lambda data: expected_world_build(workshops=True),
    ("world-build-view", "no-pending"): expected_world_build_view,
    ("world-cargo", "cargo-low"): lambda data: expected_world_build_view(data, cargo=True),
}


def view_and_key_memory(variant: str | None, data: int) -> dict[str, bytes] | None:
    """The world and key variants, or None for the others."""
    for names, memory in WORLD_AND_KEY_VARIANTS.items():
        if variant in names:
            return memory(data)
    return None


def expected_memory(variant: str | None = None, data: int = 0) -> dict[str, bytes]:
    special = view_and_key_memory(variant, data)
    if special is not None:
        return special
    shown = {"pointer": pointer_words(variant)}
    if variant in ("flicker-audit", "draw-shown"):
        # Every frame draws into the hidden buffer only.
        audit = AUDIT_FRAMES.to_bytes(2, "big") + bytes(2)
        return {**shown, "display_audit": audit}
    if variant in ("real-time", "main-step", "no-hold"):
        return {**shown, **expected_real_time()}
    if variant in (
        "north-route",
        "south-route",
        "stalled-route",
        "backlog",
        "lift-middle",
    ):
        return {**shown, **expected_free_yard(variant)}
    built = variant in ("complete-line", "missing-bend")
    pads = [0] * 8 + [1, 2, 3, 3, 4, 3, 3, 6] + [0, 0, 0, 0, 5, 3, 3, 7]
    if not built:
        pads = [0] * 8 + [1] + [0] * 15
    # The complete-line test places every pad, then runs 200 steps.
    # The missing-bend control expects the complete line too, so it fails.
    order = TUTORIAL_ORDER if built else []
    line = list_memory(
        run_line(bytes(pads), bytes(24), 200 if built else 0),
        order,
        TUTORIAL_TERRAIN,
    )
    if built and line["bins"] != bytes([GOAL, GOAL]):
        raise AssertionError(f"the model misses the goal: {line['bins']!r}")
    palette = [7, 0] if built else [0, 0]
    if variant == "wrong-tool":
        palette = [3, 2]
    return {
        **shown,
        **line,
        "palette": bytes(palette),
        "inventory": bytes([0] * 6 if built else [1, 6, 1, 1, 1, 1]),
        "hover": bytes([4 if variant == "hover-tool" else 0]),
        "stage": bytes([0]),
    }


def expected_registers() -> dict[str, str]:
    return {"dma_copper": "1", "dma_bitplane": "1", "dma_master": "1"}
