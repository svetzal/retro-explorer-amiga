# Move objects over a background with the blitter

This example shows how to draw small moving objects over a picture with the
blitter, with no flicker, and how to put the picture back. There are 20
objects of 16 × 6 pixels, in 16 colours, over a 320 × 200 background of four
lowres planes. Each object has an image and a mask.

The program owns the blitter through `graphics.library`. It has two
bitmaps. The screen shows one bitmap while the blitter draws into the other
bitmap. In each frame, the program does these steps in the hidden bitmap:

1. It restores the background from the saves of that bitmap.
2. It moves the objects.
3. It saves the background under each new position.
4. It draws each object with the cookie-cut function.

Then the Copper shows that bitmap from the next frame.

The example does not show sprites, collision, input, sound or CPU drawing.
It runs on the `a500` target (OCS, Kickstart 1.3).

## How to choose

| Option | Flicker | Measured lines for one frame (20 objects) | Chip RAM for bitmaps and saves |
| --- | --- | --- | --- |
| Double buffer, interleaved (default) | None: the shown bitmap does not change | 87 | 2 × 32000 + 2 × 1920 |
| Double buffer, separate planes | None | 169 | 2 × 32000 + 2 × 1920 |
| Single buffer, interleaved | Yes, when the beam passes an object during its blits | 89 | 32000 + 1920 |
| CPU copy (no blitter) | Yes, with one bitmap | 18 for each 8 × 6 item | No mask table |

The measured values are on the `a500` target in Amiberry 8.5.0. Read
[See and check it](#see-and-check-it) to measure them again. The CPU value
comes from the Salvage Line project
(`uv run python scripts/amiga.py snapshot projects/salvage-line --variant cargo-cost`).

Double buffering costs 34056 more bytes of chip RAM: one bitmap, one save
area and one Copper list. It does not make a frame slower. The blitter can
work at any beam position, and only the total time must be less than one
frame. A frame that takes longer only delays the switch. It does not tear.

An interleaved bitmap needs a quarter of the blits. Most of the time is the
CPU code that sets the registers for each blit, so it costs about half as
much as separate planes.

Own the blitter once for the life of the program (default), or own it for
each frame. Each frame then costs 2 more lines (the `own-per-frame`
variant). Own it for each frame when the program also calls the system.

Other ways:

- **Copy from a clean copy of the background.** The restore copies from a
  third bitmap that never shows objects. This removes the save blit. It
  uses 32000 more bytes, and you must draw each background change into it.
- **Beam-synchronised drawing.** Draw each object while the beam is not on
  it, with one bitmap. `QBSBlit` in `graphics.library` does this. This
  example does not show it.
- **Hardware sprites.** The display shows them without a blit. That is a
  different practice.

## Where the example is

The example is the nine marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 9`: take the blitter. `OpenLibrary` of
   `graphics.library`, then `OwnBlitter` and `WaitBlit` before the first
   blit.
2. `; >>> EXAMPLE 2 of 9`: `wait_blit`. It reads `DMACONR` once, then waits
   while BBUSY (bit 14) is 1. Call it before you write a blitter register.
3. `; >>> EXAMPLE 3 of 9`: `object_image` and `object_mask` in
   [object.i](object.i), in a `DATA_C` section. The blitter reads only chip
   RAM. Each row of each plane is the object word and a zero word.
   [pack_object.py](pack_object.py) writes this file from `PICTURE` in
   [expected.py](expected.py).
4. `; >>> EXAMPLE 4 of 9`: the two buffer records `buf0` and `buf1`. Each
   has its bitmap, its save area, its list of save offsets, its Copper
   list and a link to the other buffer. `hidden` names the buffer to draw
   into.
5. `; >>> EXAMPLE 5 of 9`: `save_all`. A copy blit (A to D, `BLTCON0`
   `$09F0`) for each object, 2 words wide, from the hidden bitmap. It
   records the offset of each save in the list of that buffer.
6. `; >>> EXAMPLE 6 of 9`: `draw_all`. A cookie-cut blit for each object.
   A is the mask and B is the image. C and D are the hidden bitmap. The
   logic function is `$CA`. `BLTCON0` and `BLTCON1` hold the same shift.
7. `; >>> EXAMPLE 7 of 9`: `restore_all`. A copy blit from each save of the
   hidden buffer back to its offset in the same bitmap. Use the saves of
   that buffer only. The saves of the other buffer are from other positions.
8. `; >>> EXAMPLE 8 of 9`: `show_hidden` and `read_line`. It writes the
   Copper list of the hidden buffer to `COP1LC`. Then it waits until the
   beam line number falls (the frame wrap), and it swaps the buffers.
   `read_line` reads `VPOSR`, `VHPOSR` and `VPOSR` again, until the two
   `VPOSR` words agree.
9. `; >>> EXAMPLE 9 of 9`: give the blitter back. `wait_blit`,
   `DisownBlitter`, then `CloseLibrary`.

Each blit part sets the registers that stay the same for all its blits once.
Then, for each blit, it writes only the pointers and `BLTSIZE`.

| Register | Save | Draw | Restore |
| --- | --- | --- | --- |
| `BLTCON0` | `$09F0` | shift in bits 15–12, `$0FCA` | `$09F0` |
| `BLTCON1` | `$0000` | shift in bits 15–12 | `$0000` |
| `BLTAFWM`, `BLTALWM` | `$FFFF` | `$FFFF` | `$FFFF` |
| A pointer and modulo | screen, 36 | mask, 0 | save area, 0 |
| B pointer and modulo | — | image, 0 | — |
| C pointer and modulo | — | screen, 36 | — |
| D pointer and modulo | save area, 0 | screen, 36 | screen, 36 |
| `BLTSIZE` | rows << 6 \| 2 | rows << 6 \| 2 | rows << 6 \| 2 |

The blit has 24 rows for an interleaved bitmap (6 rows × 4 planes) and 6
rows for separate planes. The screen modulo is 36 in both layouts, because
the next blit row is 40 bytes on.

| Library function | Offset (LVO) | Library | Registers |
| --- | --- | --- | --- |
| `OpenLibrary` | −552 | exec | name in a1, version in d0, base back in d0 |
| `CloseLibrary` | −414 | exec | base in a1 |
| `Forbid` | −132 | exec | — |
| `WaitBlit` | −228 | graphics | — |
| `OwnBlitter` | −456 | graphics | — |
| `DisownBlitter` | −462 | graphics | — |

The code under `; --- CONTEXT` calls `Forbid`, fills both backgrounds and
builds both Copper lists. Then it moves the objects for 120 frames, times
the last frame and writes the checkpoint. The checkpoint, the timing, the audit and
the false-wrap count are only for the check. The second `OwnBlitter` and
`DisownBlitter` in part 9 are only for the check too.

## See and check it

Open a terminal in the starter folder. Run one line:

```sh
uv run python scripts/amiga.py run examples/blitter-objects                            # double buffer, interleaved
uv run python scripts/amiga.py run examples/blitter-objects --variant separate-planes  # double buffer, separate planes
uv run python scripts/amiga.py run examples/blitter-objects --variant single-buffer    # single buffer, interleaved
```

`run` opens Amiberry in a window. The objects move for two seconds. Then
they stop. Close the window to stop it.

```sh
uv run python scripts/amiga.py check examples/blitter-objects
uv run python scripts/amiga.py check examples/blitter-objects --variant separate-planes
uv run python scripts/amiga.py check examples/blitter-objects --variant single-buffer
uv run python scripts/amiga.py check examples/blitter-objects --variant audit
```

`check` compares these results with the model in
[expected.py](expected.py):

- Both bitmaps, all 32000 bytes of each. Buffer 0 must show the objects
  after 120 moves, and buffer 1 after 119 moves. With `single-buffer`,
  buffer 1 must show only the background.
- Both Copper lists, byte for byte, with the plane pointers of their own
  bitmap.
- The `COP1LC` register. It must point to the list of buffer 0.
- The false-wrap count. It must be 0.
- The audit count. It must be 0. Only the `audit` variant counts. It sums
  the shown bitmap before and after the blits of each frame. A change in
  the sum adds 1. The sum takes about 110 lines, so each step then takes
  two frames.

The audit shows that the bitmap that the program shows does not change
while the program draws. It does not show which bitmap the Copper really
read in each frame. That fact comes from the source (`node0056`) and from
the `COP1LC` register at the checkpoint.

These failure controls must fail:

- `no-restore` leaves out the restore, so trails stay.
- `wrong-minterm` uses the logic function `$C0` (D = AB), so the
  background around each object is lost.
- `wrong-saves` restores the hidden bitmap with the saves of the other
  buffer. Trails stay in both bitmaps.
- `draw-shown` always draws into the shown bitmap, with the audit on. The
  audit counts 120. Bitmap 0 still agrees with the model, so only the
  audit finds this fault.
- `racy-line` reads the beam line with one long read of `VPOSR`. Some
  frame wraps are false, and the count is not 0.
- `zero-wait` waits for line 0 by equality. The checkpoint does not come in
  10 seconds.
- `own-twice` calls `OwnBlitter` two times. The checkpoint does not come in
  10 seconds.

To measure the time of one frame, run `snapshot`. Then read the first word
of `build/blitter-objects[-<variant>]/a500/frame_lines.bin`. It is the
number of raster lines from the start of the frame's work to the end of the
last blit. `gfx_version.bin` holds the version of
`graphics.library`.

```sh
uv run python scripts/amiga.py snapshot examples/blitter-objects                              # 87 lines
uv run python scripts/amiga.py snapshot examples/blitter-objects --variant single-buffer      # 89 lines
uv run python scripts/amiga.py snapshot examples/blitter-objects --variant separate-planes    # 169 lines
uv run python scripts/amiga.py snapshot examples/blitter-objects --variant own-per-frame      # 89 lines
uv run python scripts/amiga.py snapshot examples/blitter-objects --variant blitter-priority   # 99 lines
```

The `blitter-priority` variant sets BLTPRI in `DMACON`. Then the blitter
has full priority over the CPU. It is slower, because the setup code runs
from slow RAM, and the blitter holds it off.

## Sources

The ADCD 2.1 pages, read on 2026-11-26 from the Wayback copies at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.

Commodore-Amiga, *Amiga Hardware Reference Manual*, third edition,
Addison-Wesley, 1991 (resource `amiga-hardware-reference-manual`), guide
`Hardware_Manual_guide`:

- Chapter 6 (`node011A`, `node011B`, `node011C`, `node011F`, `node0121`,
  `node012D`): `BLTSIZE`, the channels and the logic function. Also the
  shifts, the masks, the extra word for a shift, and `BLTSIZE` last.
- Chapter 6, Blitter Done Flag (`node0123`, `node0124`): BBUSY, the double
  read, and `OwnBlitter` for a program that shares the machine.
- Chapter 2 (`node0053`, `node0056`): the Copper starts again at `COP1LC` at
  each vertical blank. The NTSC beam goes to line 262.
- Chapter 3 (`node0075`): set the plane pointers again for each frame.
- Chapter 7 (`node0169`, `node0170`): the vertical blank interrupt at line
  0, and the `DMACON` bits.
- Appendix A (`node001A`, `node0045`) and appendix B (`node0060`): the
  register bits and addresses. `VPOSR` bit 0 is V8.

Guide `Includes_and_Autodocs_3._guide` (autodocs): `OwnBlitter`
(`node030C`), `DisownBlitter` (`node02CA`), `WaitBlit` (`node0339`),
`Forbid` (`node020C`), `OpenLibrary` (`node0222`), `CloseLibrary`
(`node01F7`). Guide `Includes_and_Autodocs_2._guide`: `exec_lib.fd`
(`node0586`) and `graphics_lib.fd` (`node058C`) for the offsets, and
`exec/libraries.i` (`node009F`) for `lib_Version` at offset 20. Guide
`Libraries_Manual_guide` (RKM Libraries): double buffering (`node0346`) and
direct use of the blitter (`node0368`, `node0369`).

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
It does not establish them on a physical Amiga:

- The draw and the restore give the expected bitmaps in both layouts.
- `graphics.library` on Kickstart 1.3 has version 34 (`gfx_version.bin`).
- A second `OwnBlitter` locks up (`own-twice`), as `node030C` says.
- One long read of `VPOSR` gives false frame wraps (`racy-line`). A wait
  for line 0 by equality never ends (`zero-wait`), because the system's
  vertical blank interrupt runs in line 0.
- The frame times above.
