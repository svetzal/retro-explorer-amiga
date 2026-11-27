# Move objects over a background with the blitter

This example shows how to draw small moving objects over a picture with the
blitter, and how to put the picture back. Each object has an image and a
mask. In each frame, the program does four things. It restores the
background under every object and moves the objects. Then it saves the
background under each new position and draws each object with the
cookie-cut function. There are 20 objects of 16 × 6
pixels, in 16 colours, over a 320 × 200 background of four lowres planes.

The example does not show double buffering, sprites, collision, input or
sound. It draws into the displayed bitmap, so an object can flicker when the
beam passes it during a blit. The example runs on the `a500` target (OCS).

## How to choose

| Option | Blits for each object and step | Measured lines for each object (save, draw, restore) | Memory |
| --- | --- | --- | --- |
| Interleaved bitmap (default) | 1 | 4.4 | Mask repeated for each plane: 4 × the mask size |
| Separate planes | 4 | 8.5 | One mask |
| CPU copy (no blitter) | — | 18 for an 8 × 6 item | No mask table |

The measured values are for one frame with all 20 objects, on the `a500`
target in Amiberry 8.5.0. Read [How to see and check it](#see-and-check-it)
to measure them again. The CPU value comes from the Salvage Line project
(`uv run python scripts/amiga.py snapshot projects/salvage-line --variant cargo-cost`).

The blitter does the copy work. Most of the measured time is the CPU code
that sets the registers for each blit. An interleaved bitmap needs a quarter
of the blits, so it costs about half as much.

Other ways to keep the background:

- **Save and restore** (this example). It works when the background changes,
  because each save is from the current screen.
- **Copy from a clean copy of the background.** The restore copies from a
  second bitmap that never shows objects. This removes the save blit, but
  it uses 32000 more bytes of chip RAM, and you must draw each background
  change into both bitmaps.
- **Hardware sprites.** The display shows them without a blit. OCS has eight
  sprites of 16 pixels and 3 colours. That is a different practice.

## Where the example is

The example is the five marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 5`: `wait_blit`. It reads `DMACONR` once, then waits
   while BBUSY (bit 14) is 1. Call it before you write a blitter register,
   and before the first blit of the program.
2. `; >>> EXAMPLE 2 of 5`: `object_image` and `object_mask` in
   [object.i](object.i), in a `DATA_C` section. The blitter reads only chip
   RAM. Each row of each plane is the object word and a zero word.
   [pack_object.py](pack_object.py) writes this file from `PICTURE` in
   [expected.py](expected.py).
3. `; >>> EXAMPLE 3 of 5`: `save_all`. A copy blit (A to D, `BLTCON0`
   `$09F0`) for each object, 2 words wide. It records the screen address of
   each save. It saves every object before any draw.
4. `; >>> EXAMPLE 4 of 5`: `draw_all`. A cookie-cut blit for each object.
   A is the mask and B is the image. C and D are the screen. The logic
   function is `$CA`. `BLTCON0` and `BLTCON1` hold the same shift.
5. `; >>> EXAMPLE 5 of 5`: `restore_all`. A copy blit from each save buffer
   to its recorded address.

Each part sets the registers that stay the same for all its blits once.
Then, for each blit, it writes only the pointers and `BLTSIZE`.

| Register | Save | Draw | Restore |
| --- | --- | --- | --- |
| `BLTCON0` | `$09F0` | shift in bits 15–12, `$0FCA` | `$09F0` |
| `BLTCON1` | `$0000` | shift in bits 15–12 | `$0000` |
| `BLTAFWM`, `BLTALWM` | `$FFFF` | `$FFFF` | `$FFFF` |
| A pointer and modulo | screen, 36 | mask, 0 | save buffer, 0 |
| B pointer and modulo | — | image, 0 | — |
| C pointer and modulo | — | screen, 36 | — |
| D pointer and modulo | save buffer, 0 | screen, 36 | screen, 36 |
| `BLTSIZE` | rows << 6 \| 2 | rows << 6 \| 2 | rows << 6 \| 2 |

The blit has 24 rows for an interleaved bitmap (6 rows × 4 planes) and 6
rows for separate planes. The screen modulo is 36 in both layouts, because
the next blit row is 40 bytes on.

The code under `; --- CONTEXT` sets up the display, fills the background,
moves the objects for 120 frames, times the last frame and writes the
checkpoint. The checkpoint and the timing are only for the check. The
program calls `Forbid`, so no other task starts a blit. It does not call
`OwnBlitter`.

## See and check it

Open a terminal in the starter folder. Run one line:

```sh
uv run python scripts/amiga.py run examples/blitter-objects                            # interleaved bitmap
uv run python scripts/amiga.py run examples/blitter-objects --variant separate-planes  # separate planes
```

`run` opens Amiberry in a window. The objects move for two seconds. Then
they stop. Close the window to stop it.

```sh
uv run python scripts/amiga.py check examples/blitter-objects
uv run python scripts/amiga.py check examples/blitter-objects --variant separate-planes
```

`check` compares all 32000 bytes of the bitmap with
[expected.py](expected.py). The model draws each object at its final
position over the background. A restore that misses a byte leaves a trail,
and the check fails. Two failure controls must fail:

- `no-restore` leaves out the restore, so trails stay.
- `wrong-minterm` uses the logic function `$C0` (D = AB), so the
  background around each object is lost.

To measure the time of one frame, run `snapshot`. Then read the first word
of `build/blitter-objects/a500/frame_lines.bin`. It is the number of raster
lines from line 16 to the end of the last blit. The interleaved bitmap
measured 87 lines for 20 objects, and separate planes measured 169 lines.

```sh
uv run python scripts/amiga.py snapshot examples/blitter-objects --variant blitter-priority  # BLTPRI on
```

The `blitter-priority` variant sets BLTPRI in `DMACON`. Then the blitter
has full priority over the CPU. It measured 98 lines, which is slower. The
setup code runs from slow RAM, and the blitter holds it off.

## Sources

Commodore-Amiga, *Amiga Hardware Reference Manual*, third edition,
Addison-Wesley, 1991 (resource `amiga-hardware-reference-manual`). Read on
2026-11-26 from the Wayback copies of the ADCD 2.1 pages at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`:

- Chapter 6, Memory Layout (`node011A`): `BLTSIZE` has the height in bits
  15–6 and the width in words in bits 5–0. Modulos are in bytes.
- Chapter 6, DMA Channels (`node011B`): sources A, B and C, destination D,
  and even chip RAM addresses.
- Chapter 6, Function Generator (`node011C`): the logic function byte.
- Chapter 6, Shifts and Masks (`node011F`): the A and B shifts, the word
  masks and the cookie-cut function `$CA`.
- Chapter 6, Copying Arbitrary Regions (`node0121`): a shifted object needs
  one more word, and a right shift uses ascending mode.
- Chapter 6, Blitter Done Flag (`node0123`, `node0124`): BBUSY, the double
  read and the check before the first blit.
- Chapter 6, Blitter Key Points (`node012D`): write `BLTSIZE` last.
- Appendix A (`node001A`): the bits of `BLTCON0` and `BLTCON1`.
  Appendix A (`node0045`): `VPOSR` bit 0 is V8.
- Appendix B (`node0060`): the register addresses.
- Chapter 7, DMA Control (`node0170`): the `DMACON` bits.

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
The draw and the restore give the expected bitmap in both layouts. The
frame times are as above. It does not establish them on a physical Amiga.
