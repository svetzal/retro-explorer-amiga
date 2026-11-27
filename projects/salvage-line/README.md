# Salvage Line

Recover materials from discarded consumer goods. Build robots to run a
salvage yard. Use that yard to supply the machines that fabricate synthetic
humans. Beyond the fence, an alien species threatens what remains of
humanity.

The owner asked for the first graphics and interface for a cyberpunk
automation game. The art study shows one production line.

The owner wants more materials and a progression from small robots to
androids. The [production design](production.md) describes that progression.

The owner wants a field with dirt, small plants and rocks. The building
palette uses icons and shows the parts left in the inventory.

## Open the graphics

- [Yard concept](art/yard-concept.png) shows the stockpile and production line.
- [Sprite concept](art/sprite-concept.png) shows eight separate asset designs.
- [Amiga screen art](art/yard-ocs.png) shows the layout at game resolution.
- [Image prompts](art/prompts.txt) record how the two concepts were made.

The stockpile feeds the extractor. A belt carries scrap to the sorter.
Two belts carry copper coils and lithium cartridges to the fabrication pod.
These two belts illustrate part of the supply chain.
Use the stock counters to see what the base has. Use the sorter panel to
see what it consumes, what it produces, and whether it runs.

Use machine silhouettes and resource shapes to make each item easy to
identify. Use arrows for belt direction. Pair status colours with text.
The quantities and machine states are sample values for the screen study.

After you edit the tutorial art code, run this command to pack the tiles.

```sh
uv run python projects/salvage-line/pack_art.py
```

## Play the tutorial

```sh
uv run python scripts/amiga.py run projects/salvage-line
```

The tutorial supplies one gatherer, six straight belts, one sorter, one
bend and one bin for each material. Move the pointer over an icon to see
what the part does and how many are left in stock.

Click an icon in the build palette, or press its number key (1 to 6).
Click its matching pad to place one part. The part stays selected so you can place more of the same type.
A teal outline marks the next pad. Start at the junk pile and connect
the sorter.

The sorter's east port sends plastic to the upper bin. Its south port sends
steel through the bend to the lower bin. The counters over the yard show
progress toward three items in each bin. Close Amiberry to quit.

## Build your own line

When both tutorial bins show 3/3, click **Next Yard**. The world opens: a
large map with rare junk piles and rocks. Hold W, A, S or D to move the
view. Find a pile, then build a line beside it. The controls are in
"Build in the world" below.

Place the gatherer with its back to the junk pile. The sorter takes scrap
from behind. Its front port sends plastic, and its right port sends steel.
Connect these ports to a plastic bin and a steel bin. You place the bins
too. The world has no goal: the line runs until you change it.

The second yard is no longer in the game. Its checks (`north-route`,
`south-route`, `stalled-route`, `lift-middle`, `backlog` and the display
checks that use its routes) still use it as a test bed. In that yard, 1 to
4 pick a part and R turns it, and amber edges mark a machine with a wrong
or missing connection. The world does not show amber edges yet.

## The world

The game builds a world of 128 × 128 tiles from a fixed seed in
[world.s](world.s). The same seed always gives the same world. The world
replaces the second yard. The world view is complete only in part, so it
is behind a build switch. Read "The world view" below.

- **Trash piles** are rare and spread out. The world has 8 × 8 regions of
  16 × 16 tiles. Each region has one chance in four of one pile, at least
  2 tiles in from its edges. So two piles are always at least 4 tiles
  apart. The region at the centre always has a pile.
- **Rocks** cover about one ground tile in 32. A rock is never on a pile
  or next to it, so a gatherer can always reach a pile.

The seed `$5A1F0E37` gives 10 piles and 484 rocks.

```sh
uv run python scripts/amiga.py check projects/salvage-line --variant world
uv run python scripts/amiga.py check projects/salvage-line --variant wrong-seed
```

The world check compares all 16384 tiles with a model of the same rules in
[expected.py](expected.py). The `wrong-seed` control builds the world from
another seed. It must fail.

### The world view

The world shows in a view of 320 × 144 pixels (6 tile rows) above the HUD.
The view scrolls smoothly in all directions, one pixel at a time. The HUD
is rows 144 to 199 of the screen bitmap, and it does not move.
[view.s](view.s) does this as the smooth-scrolling guide describes:

- Each display buffer has a ring bitmap of 384 × 168 pixels (7 tile rows).
  It is linear in x and circular in y.
- Each buffer keeps the range of tiles that it holds. In each picture it
  draws only the tiles that the view needs and it does not hold. A tile is
  one blit.
- The Copper list of each buffer sets the fine scroll (`BPLCON1`), loads
  ring row 0 again where the ring wraps, and loads the HUD at line 188.
- The ground tiles come from a hash of each cell, so the world needs no
  memory for them. Scrub grows in about one cell of eight.

After the tutorial, Next Yard opens the world. Hold W, A, S or D to move
the view.

### Build in the world

The HUD below the view has seven tools: gatherer, belt, sorter, bend,
plastic bin, steel bin and workshop. You place the bins where you want
them.

Each building costs plastic and steel from the resources. The two rows below
the palette show the cost of each tool: **P** for plastic and **S** for
steel. The world opens with 10 plastic and 24 steel. That pays for one
line like the tutorial line, with 4 plastic and 6 steel left over. An
amber frame marks a tool that costs more than the resources.

| Tool | Plastic | Steel |
| --- | --- | --- |
| Gatherer | 2 | 4 |
| Belt | 0 | 1 |
| Sorter | 2 | 3 |
| Bend | 0 | 1 |
| Plastic bin | 1 | 2 |
| Steel bin | 1 | 2 |
| Workshop | 4 | 6 |

- Click a tool, or press 1 to 7. The preview right of the palette shows
  the tool and its facing.
- Click **Turn** or the preview, or press R, to turn the tool.
- Click a cell in the view to place the tool there. A pile or a rock
  blocks a cell.
- Click **Lift**, then click a building to remove it. You get its full
  cost back.

The line runs as in the yards, with no goal: it never stops. A bin does
not keep a count. Each item that a bin receives adds one to the resources
available: plastic or steel. The HUD shows both amounts above the palette.
Each amount stops at 9999. All bins of one kind add to the same amount.
[worldplay.s](worldplay.s) holds the world clicks and the HUD.

### Workshops

A workshop makes parts from the resources. Turn it before you place it
to select its part. The hatch of the workshop shows the part. To change
the part, lift the workshop and place it again.

| Part | Plastic | Steel |
| --- | --- | --- |
| Frame | 0 | 3 |
| Casing | 3 | 0 |
| Motor | 1 | 2 |

A workshop takes the cost of a part when it starts the part. The part is
done 60 steps later: 300 frames, or 5 seconds on NTSC. If the resources
cannot pay for the next part, the workshop waits. The HUD shows the parts
right of the resources: **F** for frames, **C** for casings and **M** for
motors. Each count stops at 99. Turrets will use the parts.

Nothing enters or leaves a workshop on a belt. [workshop.s](workshop.s)
holds the rule. The workshops run after the line in each step, from the
last building of the list to the first. That order decides which
workshop gets the resources when both wait for them.

The `workshops` check does the `world-build` clicks with 20 plastic and
40 steel. It then places a frame workshop and a motor workshop and runs
300 steps. The parts and the resources must agree with the line model.
The steel runs short, so the workshops wait in the check. The
`free-parts` control does not take the cost of a part, and must fail.

The moving items are drawn in world pixels into the ring of the hidden
buffer. The order is from the smooth-scrolling guide: restore, then the
new tiles, then save and draw. Only items that touch the view are drawn. An
item that crosses ring row 167 is two blits, because the display reads
the rows after the wrap from ring row 0. No check covers that split yet.

A changed cell goes into a short list in each buffer. Each buffer draws
the cell again in its next picture, if the cell is in its view. A cell out
of view gets its building when it comes into view, because the edge draw
reads the building map first.

Person-run result: the owner built lines in the `world-start` build in
Amiberry 8.5.0. Placing, turning and lifting worked, and the buildings and
items looked correct. No physical Amiga was tested.

The `next-world` check completes the tutorial and clicks **Next Yard**.
The world must open, with the starting resources, no stock and an empty
building list.

The `world-build` check builds the tutorial line beside the pile at world
cell (89, 72) with clicks, as a player does. It also places a spare belt,
turns it and lifts it. Then it runs 300 steps. The building list, the
slots and the resources must agree with the line model. Each building
takes its cost, and the lifted belt returns its cost.

The `world-build-view` check draws two pictures after the build, and both
rings must agree with the model. These controls must fail:

- `bin-totals` counts into the bin totals of the tutorial, not into the
  resources.
- `free-build` does not take the cost from the resources.
- `no-pending` does not draw the changed cells again.

The `world-broke` check opens the world with no resources and does the
same build. It must place nothing. The `no-afford` control does not test
the cost, and must fail.

The `world-cargo` check runs the line for 300 steps after the build, then
draws two pictures. Both rings must show each item, cookie-cut over the
buildings, where the model puts it. The `cargo-low` control draws each
item one row low. It must fail.

The keys come from keyboard.device `KBD_READMATRIX`, read once for each
picture inside the state hold ([keys.s](keys.s)), as the keyboard input
guide describes. The view moves 3 pixels for each frame since the last
picture, so its speed stays the same when a picture takes two frames. The
view stays inside the world.

To go to the world with no tutorial, run the `world-start` variant:

```sh
uv run python scripts/amiga.py run projects/salvage-line --variant world-start
```

Person-run result: the owner held W, A, S and D in the `world-start`
build in Amiberry 8.5.0, on the host keyboard. The view moved smoothly in
each direction. No physical Amiga was tested.

The `world-pan` check moves the view along a path of 162 pictures. The
path crosses tile columns, tile rows and the ring wrap in both directions.
The check compares both rings, byte for byte, with a model in
[expected.py](expected.py). It also compares the fine scroll, the wrap line
and the plane pointers in the shown Copper list. These controls must fail:

- `shared-edges` keeps one tile range for both buffers, so each buffer
  misses the tiles that the other one drew.
- `wrong-delay` writes the fine scroll as 16 minus the delay.
- `no-wrap` does not load ring row 0 again where the ring wraps.

```sh
uv run python scripts/amiga.py check projects/salvage-line --variant world-pan
uv run python scripts/amiga.py check projects/salvage-line --variant no-wrap
```

The number keys and R act as a click on the palette slot or on **Turn**.
A key acts once when it goes down, not again while it is held. These
checks use synthetic matrices:

- `key-picks`: in the tutorial, 3 picks the tool of slot 3. Then 5 picks
  the tool of slot 5.
- `key-turns`: in the yard, 2 picks the belt and R turns it five times.
  6 does nothing, because the yard has four tools. 4 picks the bend and R
  turns it five times. The last R is held for three pictures. The bend
  must face 5.
- `no-edge`: each poll with a key down is a press. The held R then turns
  the bend three times. It must fail.

The `world-keys` check gives the key reader synthetic matrices for 66
pictures. It starts near the far corner of the world, holds S and D into
the edge, then W and A, then A, then S. The view and both rings must agree
with the model. The `no-clamp` control lets the view leave the world. It
must fail.

## Rates, capacity and queues

Each building has an entry rate, an exit rate and a capacity. It accepts
a new item only when its entry rate allows it and it has space. It sends
an item only when its exit rate allows it.

The line moves in steps of 5 frames, 12 steps each second. Each cell has
three 8-pixel slots along its path. An item moves one slot each step.

| Building | Capacity | Entry | Exit |
| --- | --- | --- | --- |
| Gatherer | 1 | From the junk pile | One item every 6 steps |
| Belt or bend | 3 | One item every step | One item every step |
| Sorter | 1 | One item every 10 steps | One item every step |
| Bin | 2 | One item every step | None |

A belt holds as many items as fit along it. When the items move freely,
the gaps between them come from the rate of the building that supplies
them. When the next building accepts items more slowly than they arrive,
the items close up on the belt until all three slots are full. A full
belt moves as one train, one slot each step.

When the queue reaches the building that supplies the belt, that building
cannot send its item. The gatherer then stops until there is space. A
queue is not a fault, so it shows no amber edge.

The sorter takes the scrap at its centre and sends it out as plastic or
steel. A bin counts an item when the item reaches its centre.

## Preview the conveyor motion

```sh
uv run python scripts/amiga.py run projects/salvage-line --variant motion-demo
```

The demo opens a working line in the second yard. The belts continue to
move items after both bins reach 3/3. Scrap stops in a queue in front of
the sorter. Close Amiberry to quit.

## Contract

- Model: Amiga 500 (starter default).
- Amiberry model: `A500` (starter default).
- Chipset: OCS (starter default).
- CPU: 68000 at the stock NTSC clock (starter default).
- Memory: 512 KiB chip RAM, 512 KiB slow RAM, and no fast RAM (starter default).
- Video: NTSC (starter default). The yard uses a 320 × 200 display
  with 24-pixel tiles at a fixed scale (agent choice).
- Firmware: Kickstart 1.3, `local/roms/kick13.rom` (starter default).
- Controls: mouse in port 1 with the left button (agent choice).
- Loader: OFS boot disk. Its startup sequence runs the tutorial
  (starter default).
- Checkpoint: 1, after the first frame, or after the test ticks in a
  test build (agent choice).

## Check the tutorial

```sh
uv run python scripts/amiga.py check projects/salvage-line
uv run python scripts/amiga.py check projects/salvage-line --variant complete-line
uv run python scripts/amiga.py check projects/salvage-line --variant wrong-tool
uv run python scripts/amiga.py check projects/salvage-line --variant hover-tool
uv run python scripts/amiga.py check projects/salvage-line --variant missing-bend
```

The normal build starts with empty bins and no pieces on the pads.
The complete-line test uses the same click handler as the game. It
checks that repeat clicks on occupied pads use no extra stock. It then
runs a fixed number of production ticks.

The wrong-tool test selects a belt and clicks the gatherer pad. The pad
must stay empty and the inventory must stay full. The hover test shows
the sorter description without selecting it. The missing-bend control
leaves out one piece. It must fail the complete-line check.

```sh
uv run python scripts/amiga.py check projects/salvage-line --variant north-route
uv run python scripts/amiga.py check projects/salvage-line --variant south-route
uv run python scripts/amiga.py check projects/salvage-line --variant stalled-route
uv run python scripts/amiga.py check projects/salvage-line --variant backlog
uv run python scripts/amiga.py check projects/salvage-line --variant lift-middle
```

The route tests build two working lines around the central rock. The south
route also reclaims a misplaced belt. The stalled route faces a belt the
wrong way. It checks that the gatherer reports a stall.

The lift-middle test places two spare belts and lifts the first one. Then
it builds the north route and lifts the second one. Neither is the last
building in the list, so each lift moves the last building into the gap.
The line must still match the model.

The backlog test builds the north route and runs it after both bins are
full. Scrap must fill all three slots of the two cells in front of the
sorter and of the bend after the gatherer. The gatherer must not show a
stall.

### The line model

[expected.py](expected.py) holds a model of the production line in Python.
It follows the rules in [Rates, capacity and queues](#rates-capacity-and-queues)
and the ports in [Build your own line](#build-your-own-line). It does not
copy the assembly. The model uses a grid of cells and resolves each cell
after the cell that it feeds. The game uses a list of buildings and
resolves them in repeated passes.

Each test runs the model for the same number of steps as the game. The
model then converts its grid to the layout of the
[building list](#the-building-list). The order in which the test adds
the buildings gives their numbers. The check compares the full line state
with the model:

- the terrain map and the occupancy map,
- the type, facing, column and row of each building,
- every back, middle and front slot, with the moved mark,
- the stall flag of each building,
- the totals of both bins,
- the material that the sorter sends next.

When you change a rule, change the README, the model and the game together.
A test that disagrees with the model shows a fault in one of the three.

## The building list

The line does not examine each cell of the map. It keeps a list of the
buildings, so the cost of a step follows the number of buildings. The
world of 128 × 128 tiles can then use the same code.

- The **terrain map** has one byte for each cell: ground, junk pile, rock,
  or a fixed bin of the second yard.
- The **occupancy map** has one byte for each cell: the number of the
  building on the cell, plus one. Zero is no building.
- The **building list** holds up to 64 buildings. Each building has its
  column, row, type, facing, three slots, entry wait, exit wait, stall
  flag and the side that its last item came from. The inventory allows
  at most 15 buildings.

The map width and height are variables: 8 × 3 cells in the tutorial and
8 × 5 cells in the second yard. A port at an edge of the map has no
neighbour.

Each value of the list is an array of 64 bytes, one byte for each
building number. A 68000 instruction reads the value of building *n*
with one indexed access. When the second yard starts, the fixed bins go
into the list first. A placed part goes to the end of the list. When you
lift a part, the last building moves into its place, so the list has no
gaps.

## Drawing cost

The screen is an interleaved bitmap. Each row holds plane 0 to plane 3,
40 bytes each. The blitter draws the cargo. In each frame it restores the
background under every item, then saves the background under each new
position and draws each item with its mask. One blit covers the four planes
of an item. The
[blitter objects guide](../../guidance/techniques/blitter-objects.md)
describes the method and its sources.

Measure the cost of this work with this command:

```sh
uv run python scripts/amiga.py snapshot projects/salvage-line --variant cargo-cost
```

The build fills the north route with a queue. It then times one restore
and one redraw of every item against the raster beam, with the display on.
The first word of `cargo_cost.bin` is the number of raster lines. The
second word is the number of items.

Measured in Amiberry on 2026-11-27: 11 items used 69 lines, about 6 lines
for each item. The world's cargo code (a size for each part, one call for
each part) added 3 lines. Before that it was 66 lines, and before the
building list, 75 lines.
The CPU method used 197 lines. An NTSC
frame has lines 0 to 262 (Hardware Reference Manual, node0053), so the
cargo uses less than a third of a frame.

## Display without flicker

The program owns the blitter through graphics.library for its whole life.
It turns off all DMA and makes no system call after that, so it never
gives the blitter back.

The game has two bitmaps and two Copper lists. It draws each frame into
the hidden bitmap. Then it writes that bitmap's Copper list to `COP1LC`,
so the display switches at the next frame start. It waits for the frame
wrap before it draws into the other bitmap. The
[blitter objects guide](../../guidance/techniques/blitter-objects.md)
describes the method, the beam read and their sources.

Each bitmap has its own cargo saves and its own tile cache. A repaint marks
both bitmaps. The game repaints the hidden bitmap after its cargo is
restored, and the other bitmap in the next frame.

The pointer is hardware sprite 0, a white crosshair in colour 17. The CPU
does not draw it. Each bitmap's Copper list points at its own copy of the
sprite, so the pointer moves with the display switch. `BPLCON2` `$24` puts
the sprite in front of the playfield. The
[hardware sprites guide](../../guidance/techniques/hardware-sprites.md)
describes the sprite data and its position.

```sh
uv run python scripts/amiga.py check projects/salvage-line --variant flicker-audit
uv run python scripts/amiga.py check projects/salvage-line --variant draw-shown
```

The flicker audit builds the backlog yard. It then runs the game loop for
60 frames. In each frame it sums the shown bitmap before and after the
drawing. The sum must not change. The `draw-shown` control draws into the
shown bitmap. It must fail.

Every check also compares the control words of the shown pointer
sprite with the mouse position.

## Real-time simulation

The line runs at 12 steps each second, however long a picture takes.
A vertical blank interrupt server counts the frames. It causes a software
interrupt, and the software interrupt runs one step every 5 frames. The
interrupt server stays short. The step runs at the software interrupt
level, below the hardware interrupts.

The main loop draws one picture at a time. While it reads the mouse and
draws, it holds the simulation state. A step that falls due during a
picture waits for the next vertical blank. Each picture ends with a wait
for the frame wrap outside the hold, so a step waits for at most one
picture.

A click changes the state only inside the hold, so the line and the mouse
never change the state at the same time. A slow picture skips a frame of
the display. It does not slow the factory.

The drawing reads the step progress that was current when the picture
began. A picture never shows parts of two steps.

```sh
uv run python scripts/amiga.py check projects/salvage-line --variant real-time
uv run python scripts/amiga.py check projects/salvage-line --variant main-step
uv run python scripts/amiga.py check projects/salvage-line --variant no-hold
```

The real-time test builds the backlog yard. Then it draws slow pictures
of about 2 frames each, for 300 frames. The interrupt must run 60 steps,
and the line must match the model after 360 steps. No step may run while
a picture holds the state.

Two controls must fail:

- `main-step` steps once every 5 pictures, as the game did before. It
  falls behind.
- `no-hold` does not hold the state. Steps then run during pictures.

To measure the step, run
`uv run python scripts/amiga.py snapshot projects/salvage-line --variant real-time`.
The first word of `real_time_cost.bin` is the number of pictures. The
second word is the raster lines of the longest step. Measured in Amiberry
on 2026-11-26: 149 pictures in 300 frames, and 27 lines for the longest
step, about a tenth of a frame. Before the building list, the longest
step used 53 lines.

## Display sources

Commodore-Amiga's *Amiga Hardware Reference Manual*, third edition, 1991,
describes the display window, Copper list and DMA. Read on 2026-11-26.

- Chapter 3 defines the [basic playfield][playfield]. Its
  [NTSC program][display] gives the 320 × 200 window and fetch limits.
- Chapter 2 describes how the [Copper reloads bitplane pointers][copper].
- Chapter 7 gives the [DMA controls][dma]. Appendix B lists the
  [register addresses][registers].
- Chapter 8 describes the [mouse counters and left button][mouse].
- Chapter 4 describes the sprites. Read the
  [hardware sprites guide](../../guidance/techniques/hardware-sprites.md)
  for the nodes.

[playfield]: https://web.archive.org/web/20260218121126/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0077.html
[display]: https://web.archive.org/web/20250805080752/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node02CC.html
[copper]: https://web.archive.org/web/20260114012113/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0053.html
[dma]: https://web.archive.org/web/20260716164723/http://www.amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0170.html
[registers]: https://web.archive.org/web/20261005181048/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0060.html
[mouse]: https://bastya.net/AmigaDevDocs/hard_8.html
