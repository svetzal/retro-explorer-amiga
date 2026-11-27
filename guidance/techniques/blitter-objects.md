# Move objects over scenery with the blitter

Read this guide for a game that draws many small moving objects over a
background bitmap. Examples are cargo, bullets or pickups. It explains how to
draw them with the blitter, and how to put the background back after them.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga and no ECS or AGA target was tested.
- Display: 320 × 200, four lowres planes, 16 colours.
- Objects: 16 × 6 pixels with a mask, at any horizontal position.
- The objects are drawn into the displayed bitmap (single buffering).
  Flicker and double buffering are open. Read [Open questions](#open-questions).

The example [blitter-objects](../../examples/blitter-objects/README.md)
shows the whole method. Its check proves the draw and the restore.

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
   Record the screen address of each save.
3. Draw every object. A is the mask and B is the image. C and D are the
   screen. Put the same shift, x mod 16, in `BLTCON0` and `BLTCON1`. Use the
   function `$CA`.
4. In the next frame, copy each save buffer back to its recorded address.
   Then move the objects and go to step 2.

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

Measured result. Each value is the number of raster lines from a start line
to the end of the last blit, with the display on. The target is `a500` in
Amiberry 8.5.0, with 20 objects of 16 × 6 pixels.

| Layout | One frame: restore, save and draw | Lines for each object |
| --- | --- | --- |
| Interleaved | 87 | 4.4 |
| Separate planes | 169 | 8.5 |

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
  (`node0170`), the interleaved frame took 98 lines instead of 87. The
  blitter holds off the CPU, and the setup code runs from slow RAM on the
  chip bus. Leave BLTPRI off unless your setup code runs from fast RAM.
  The example's `blitter-priority` variant measures it again.
- **A wrong logic function.** `$C0` (D = AB) draws the objects but clears
  the background around them. The example's `wrong-minterm` control shows
  this.
- **A missing restore.** The objects leave trails. The example's
  `no-restore` control shows this.
- **Data registers.** Load a channel's data register only after you set its
  shift. The data register shifts its value when you load it (`node011F`).
  This method does not load data registers.

## Open questions

- **Blitter ownership.** The manual tells programs to own the blitter with
  `OwnBlitter` from the ROM Kernel (`node0124`). The example calls only
  `Forbid` and tests BBUSY before the first blit. An interrupt routine of
  the operating system could still start a blit. A check that runs disk or
  graphics activity during the blits would settle this.
- **Flicker.** The example draws into the displayed bitmap from line 16.
  The beam can show a half-drawn object. Double buffering, or drawing while
  the beam is outside the objects, is a different practice.
- **Physical hardware and other chip sets.** All results are from Amiberry
  on an emulated A500 with OCS. ECS and AGA are not tested.
- **Frame length.** A lab program saw beam lines 0 to 262, so 263 lines in
  a frame. No check repeats this yet, and no source in this repository
  states it. A check that records the highest 9-bit beam line would settle
  it.
- **Smaller objects.** An object of 8 pixels still needs a 2-word blit. Its
  cost is not measured separately.
