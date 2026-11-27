# Move objects over scenery with the blitter

Read this guide for a game that draws many small moving objects over a
background bitmap. Examples are cargo, bullets or pickups. It explains how to
own the blitter while the system is present. It explains how to draw the
objects with the blitter and how to put the background back. It also
explains how to show only finished frames with two bitmaps.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga and no ECS or AGA target was tested.
- Display: 320 × 200, four lowres planes, 16 colours.
- Objects: 16 × 6 pixels with a mask, at any horizontal position.
- The program owns the blitter through `graphics.library` (version 34 on
  Kickstart 1.3, measured). It calls `Forbid` and makes no other system
  calls while it runs.
- Double buffering with two bitmaps and two Copper lists is the default.
  Single buffering is a variant.

The example [blitter-objects](../../examples/blitter-objects/README.md)
shows the whole method. Its check proves the draw and the restore in both
bitmaps. It also checks both Copper lists and the `COP1LC` register. The
`audit` variant proves that the shown bitmap does not change while the
program draws.

## Own the blitter

The facts in this section are published explanations from the ADCD 2.1
pages, read on 2026-11-26 at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
The autodocs are in guide `Includes_and_Autodocs_3._guide`, and the RKM
Libraries pages are in guide `Libraries_Manual_guide`.

- `OwnBlitter` locks the blitter for the calling task. If another task has
  it, the call sleeps until it is free. The old owner's blit can still run,
  so call `WaitBlit` before you write a blitter register. Calls do not nest:
  a second `OwnBlitter`, or a graphics function that owns the blitter, locks
  the task (autodoc `node030C`). `DisownBlitter` frees it (`node02CA`).
- `WaitBlit` returns when the blitter is idle. It keeps d0, d1, a0 and a1.
  It tests the busy bit more than once, because of two Agnus faults
  (`node0339`).
- For direct use, the RKM gives this order: `OwnBlitter`, `WaitBlit`, set
  the registers, start the blit, `DisownBlitter`. The system uses the
  blitter for disk and display work, so do not keep it longer than you must
  (RKM `node0369`). Graphics calls return before their last blit ends
  (`node0368`).
- `Forbid` stops task switches but not interrupts. A task that sleeps
  breaks the `Forbid` until it runs again (autodoc `node020C`). Our
  deduction: `OwnBlitter` is safe under `Forbid`. `WaitBlit` does not sleep.
- `OpenLibrary` takes the name in a1 and the lowest version in d0, and
  returns the base in d0, or 0 (`node0222`).

The library offsets come from the FD files in guide
`Includes_and_Autodocs_2._guide`: `exec_lib.fd` (`node0586`) and
`graphics_lib.fd` (`node058C`). Each file starts with `##bias 30`. Each
function line, public or private, takes the next 6-byte slot, until the
next `##bias` line. So the n-th function (from 0) has the offset
−(30 + 6n). This is our calculation:

| Function | Offset | Function | Offset |
| --- | --- | --- | --- |
| exec `Forbid` | −132 | graphics `WaitBlit` | −228 |
| exec `CloseLibrary` | −414 | graphics `OwnBlitter` | −456 |
| exec `OpenLibrary` | −552 | graphics `DisownBlitter` | −462 |

All six come before the line "functions in V36 or higher" in their FD
file. Measured result: on Kickstart 1.3, `lib_Version` of
`graphics.library` (offset 20, `exec/libraries.i`, `node009F`) is 34. The
example's `snapshot` writes it to `gfx_version.bin`.

Our adaptation: a program that takes over the display and makes no system
calls can own the blitter once, for its whole life. Own it for each frame
when the program also calls the system. That costs 2 lines for each frame
(measured, the `own-per-frame` variant). Free it and close the library
before the program gives the machine back.

## Show only finished frames

Published explanations from the *Amiga Hardware Reference Manual* (guide
`Hardware_Manual_guide`) and the RKM Libraries:

- If `COP1LC` stays the same, the Copper starts again at that address at
  each vertical blank (`node0056`).
- The bitplane pointers step through memory during the display. Set them
  again for each frame, with Copper moves or in the vertical blank
  (`node0075`, `node0053`).
- The vertical blank interrupt comes at line 0 (`node0169`). The NTSC beam
  goes from (0, 0) to (226, 262), so a frame has lines 0 to 262
  (`node0053`).
- The RKM describes double buffering with two Copper lists. Show one bitmap
  and draw into the other, then change the list at the top of the frame
  (`node0346`).

Our adaptation, without the system's view functions:

1. Make two bitmaps and two Copper lists. The lists are the same, except
   for the plane pointers at their top.
2. Give each bitmap its own save area and its own list of save offsets.
3. In each frame, restore, move, save and draw in the hidden bitmap only.
4. Write the Copper list of the hidden bitmap to `COP1LC`. The switch
   happens at the next vertical blank.
5. Wait until the beam line number falls (the frame wrap). If the write was
   in line 0 or 1, wait for a second wrap, because the Copper can already
   have started again in that frame. Then swap the two buffers.

A frame that takes longer than one frame only delays the switch. Measured
result: the `audit` variant takes two frames for each step, and its check
passes.

## How the blitter does it

The facts in this section are published explanations from Commodore-Amiga,
*Amiga Hardware Reference Manual*, third edition, Addison-Wesley, 1991
(resource `amiga-hardware-reference-manual`), chapter 6. We read the ADCD
2.1 pages on 2026-11-26 through the Wayback Machine, at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`.
Each fact names its node.

- The blitter works on 16-bit words. A blit is a rectangle: `BLTSIZE` holds
  the height in bits 15–6 and the width in words in bits 5–0. A write to
  `BLTSIZE` starts the blit, so write it last (`node011A`, `node012D`).
- It has three sources, A, B and C, and one destination, D. Each has a
  pointer and a modulo. Pointers are even byte addresses in chip RAM. The
  modulo, in bytes, is added at the end of each row (`node011A`, `node011B`).
- `BLTCON0` holds the A shift (bits 15–12), the channel enables USEA, USEB,
  USEC and USED (bits 11–8) and the logic function (bits 7–0). `BLTCON1`
  holds the B shift in bits 15–12 and the descending-mode bit DESC in bit 1
  (Appendix A, `node001A`).
- The logic function byte has one bit for each combination of A, B and C
  (`node011C`). The cookie-cut function `$CA` gives AB + /AC. Where A is 1,
  D takes B. Where A is 0, D takes C (`node011F`).
- A and B can shift right by 0 to 15 bits at no cost. The first word of a
  blit gets zeros from the left. Each later word gets the bits that the
  shift moved out of the previous word (`node011F`).
- A shifted object can cover one more word than the source. Make the blit
  wide enough for both, and use ascending mode for a right shift
  (`node0121`).
- BBUSY, bit 14 of `DMACONR`, is 1 while a blit runs. Read `DMACONR` once
  before you test the bit. The first read can miss a blit that has not
  started its DMA yet (`node0123`). Write no blitter register while a
  blit runs, and test BBUSY before the first blit of the program
  (`node0124`).
- The time of a blit is n × H × W / 7.16 microseconds on NTSC. H is the
  height and W is the width in words. The cycle n is 4 ticks, plus 2 if B
  is in use, plus 2 if both C and D are in use (`node012A`). Setup time and
  DMA contention are not included.

## The method

This is our adaptation of the chapter 6 steps for objects.

1. Store each object in chip RAM as an image and a mask. Give each row of
   each plane one more word, set to zero. The zero word takes the bits that
   the shift moves out. It also gives zeros to the start of the next row,
   so `BLTAFWM` and `BLTALWM` can stay `$FFFF`.
2. Save the background under every object. Use a copy blit: A reads the
   screen, D writes a save buffer, `BLTCON0` = `$09F0` (USEA, USED, D = A).
   Record the offset of each save in its bitmap. With two bitmaps, keep a
   list for each bitmap.
3. Draw every object. A is the mask and B is the image. C and D are the
   screen. Put the same shift, x mod 16, in `BLTCON0` and `BLTCON1`. Use the
   function `$CA`.
4. The next time that you draw into the same bitmap, copy each save of
   that bitmap back to its offset. With two bitmaps, that is two frames
   later. Then move the objects and go to step 2.

Save every object before you draw any of them. Then each save holds clean
background, and the restore order does not matter. If you save and draw
one object at a time, you must restore in the reverse order.

For each step, write the registers that stay the same once. Then write only
the pointers and `BLTSIZE` for each blit. Deduction: this removes 5 to 8
register writes from each blit.

## Choose a bitmap layout

| Layout | Row r, plane p starts at | Blits for each object and step | Mask size |
| --- | --- | --- | --- |
| Interleaved | r × 160 + p × 40 | 1 (4 × the object rows) | Repeated for each plane |
| Separate planes | p × 8000 + r × 40 | 4 (one for each plane) | One mask |

In an interleaved bitmap, the four plane rows of a screen row are next to
each other. One blit of 24 rows then covers the 6 rows of all four planes.
The screen modulo is 36 bytes in both layouts, because the next blit row is
40 bytes on. For an interleaved display, set `BPL1MOD` and `BPL2MOD` to 120
and point plane p at the bitmap plus p × 40.

## Measured cost

Measured result. Each value is the number of raster lines from the start of
the frame's work to the end of the last blit. The display is on. The
target is `a500` in Amiberry 8.5.0, with 20 objects of 16 × 6 pixels.

| Method | One frame: restore, save and draw | Chip RAM for bitmaps, saves and lists |
| --- | --- | --- |
| Double buffer, interleaved | 87 | 2 × 32000 + 2 × 1920 + 2 × 136 |
| Double buffer, separate planes | 169 | the same |
| Single buffer, interleaved | 89 | 32000 + 1920 + 136 |
| Double buffer, own the blitter for each frame | 89 | as double |

Double buffering costs 34056 more bytes of chip RAM and no more time. The
single buffer starts at line 16, and the double buffer at about line 8.
Our deduction: that difference, not the method, gives the 2 lines.

To measure again, run the example's `snapshot` and read `frame_lines.bin`,
as [its README](../../examples/blitter-objects/README.md#see-and-check-it)
describes.

For comparison, a CPU routine that saves, draws and restores an 8 × 6 item
in four separate planes measured 18 lines for each item. Run
`uv run python scripts/amiga.py snapshot projects/salvage-line --variant cargo-cost`
and read `cargo_cost.bin` to repeat it.

Derived calculation from `node012A`: for one interleaved object, the save
and the restore take 4 × 24 × 2 = 192 ticks each, and the draw takes
8 × 24 × 2 = 384 ticks. That is 768 ticks, or 107 microseconds. Each
raster line is about 63.5 microseconds (our calculation from the NTSC clock
in `node012A`), so the DMA takes about 1.7 lines. The measured 4.4 lines show
that the CPU setup takes most of the time. The setup code was in slow RAM,
which is on the chip bus.

## Failure cases

- **A save pointer that moves too little.** An interleaved save blit writes
  96 bytes (24 rows × 2 words). If the pointer moves by one plane row of
  the object (24 bytes) after each blit, the saves overlap. The draw is
  still correct, but the restore leaves marks. Check the restore with a
  model of the whole bitmap, not only the draw.
- **Blitter priority.** Measured result: with BLTPRI set in `DMACON`
  (`node0170`), the interleaved frame took 99 lines instead of 87. The
  blitter holds off the CPU, and the setup code runs from slow RAM on the
  chip bus. Leave BLTPRI off unless your setup code runs from fast RAM.
  The example's `blitter-priority` variant measures it again.
- **A wrong logic function.** `$C0` (D = AB) draws the objects but clears
  the background around them. The example's `wrong-minterm` control shows
  this.
- **A missing restore.** The objects leave trails. The example's
  `no-restore` control shows this.
- **The saves of the other buffer.** Each bitmap has objects at other
  positions, so restore a bitmap only from its own saves. The example's
  `wrong-saves` control leaves trails in both bitmaps.
- **A draw into the shown bitmap.** A model of the final bitmaps does not
  find this fault. The example's `draw-shown` control matches the model in
  bitmap 0. Only its audit, a sum of the shown bitmap before and after each
  frame's blits, finds it: 120 of 120 frames.
- **A torn beam read.** `VPOSR` holds V8 in bit 0 and `VHPOSR` holds V7–V0
  in bits 15–8 (Appendix A, `node0045`). One long read of `VPOSR` is two
  word reads, and the line can change between them. Line 255 to 256 then
  reads as line 0. Measured result: the `racy-line` control saw 18 to 20 false
  frame wraps in 120 frames. Read `VPOSR`, `VHPOSR` and `VPOSR` again, and
  read again if the two `VPOSR` words differ.
- **A wait for line 0 by equality.** Under `Forbid` the system's vertical
  blank interrupt still runs in line 0 (`node020C`, `node0169`). Measured
  result: the first read after a wrap is at line 7 to 10, so the loop never
  ends with a correct read. The `zero-wait` control does not reach its
  checkpoint. Wait for the line number to fall instead.
- **Two calls to `OwnBlitter`.** The task locks (`node030C`). The
  `own-twice` control does not reach its checkpoint.
- **Data registers.** Load a channel's data register only after you set its
  shift. The data register shifts its value when you load it (`node011F`).
  This method does not load data registers.

## Open questions

- **Where V34 records the owner.** `gb_BlitOwner` at offset 188 of the
  2.04 `graphics/gfxbase.i` (`Includes_and_Autodocs_2._guide`, `node00B2`)
  read 0 after `OwnBlitter` on Kickstart 1.3 in one trial. No check repeats
  this, and the layout of V34 is not known. The evidence of ownership is only the behaviour of
  the `own-twice` control.
- **The blitter queue and the disk.** `QBlit` requests usually go before
  `OwnBlitter` users (autodoc `node030E`). No check runs system blits, or
  `trackdisk.device`, while the program owns the blitter.
- **Physical hardware and other chip sets.** All results are from Amiberry
  on an emulated A500 with OCS. ECS and AGA are not tested. The torn beam
  read is measured only in the emulator.
- **Smaller objects.** An object of 8 pixels still needs a 2-word blit. Its
  cost is not measured separately.
