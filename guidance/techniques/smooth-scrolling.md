# Scroll a large world smoothly

Read this guide for a game that shows part of a large tile map. The view
moves a few pixels in each frame, in any direction. The guide explains the
fine scroll, the vertical scroll in a ring bitmap, a fixed HUD and the
cost of the new tiles. It also explains double buffering, blitter objects
and the sprites that the scroll takes.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga and no ECS, AGA or PAL target was tested.
- Display: four lowres planes. A view of 320 × 144 pixels on lines 44–187
  and a HUD of 320 × 56 pixels on lines 188–243.
- World: 128 × 128 tiles of 24 × 24 pixels. The method works for other
  sizes, but the numbers in this guide are for these.
- Movement: a few pixels in each picture, in eight directions. A larger
  jump draws more tiles. It is handled, but not measured.

The example [ring-scroll](../../examples/ring-scroll/README.md) shows the
whole method. Its check proves the final picture of a path of 340 pictures
in both buffers, near both corners of the world, with and without blitter
objects. Its `sprites` variants check which sprites stay usable.

## Horizontal fine scroll

Published explanations from Commodore-Amiga, *Amiga Hardware Reference
Manual*, third edition, Addison-Wesley, 1991 (resource
`amiga-hardware-reference-manual`), chapter 3. We read the ADCD 2.1 pages
on 2026-11-26 through the Wayback Machine, at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`.

- For a horizontal scroll, the display fetches one more word in each line
  and delays its display. The extra word is to the left of the window.
  Each pixel of delay moves the picture one pixel to the right. The delay
  is 0 to 15 pixels (`node0088`).
- `BPLCON1` bits 3–0 hold the delay of playfield 1 (planes 1, 3 and 5)
  and bits 7–4 the delay of playfield 2 (planes 2, 4 and 6). With one
  playfield, set both to the same value, for example `$77` (`node008B`).
- For a scroll, set `DDFSTRT` to `$30`, one word before the normal `$38`.
  `DDFSTOP` stays `$D0` (`node0089`). In lowres, DDFSTRT = DDFSTOP − 8 ×
  (words − 1) (`node0072`). So `$30` to `$D0` fetches 21 words (our
  calculation).
- The modulo is two less than without a scroll (`node008C`). The example
  in `node008A` fetches 42 bytes of an 80-byte picture with modulo 38.

Our adaptation: for a view whose left edge is at world x X0, fetch from
the word that starts at Xf = 16 × ceil(X0 / 16) − 16. Then delay by
d = Xf + 16 − X0. Screen x 0 then shows world x X0. Write d × `$11` to
`BPLCON1`. When X0 is a multiple of 16, d is 0 and the extra word stays
hidden.

Measured result: the [ring-scroll](../../examples/ring-scroll/README.md)
check passes with this formula on `a500` in Amiberry 8.5.0. The control
`wrong-dir` (delay 16 − d) fails, so the delay moves the picture right.
The control `pf1-only` (d in bits 3–0 only) fails. The HUD passes at delay
0, and the control `hud-delay` shows the extra word at delay 12. So the
extra word is hidden only at delay 0.

## Vertical scroll in a ring

Published explanations:

- To scroll vertically, change the start address of the plane pointers by
  one line of the bitmap for each line of scroll (HRM `node0087`). Set the
  pointers again for each frame (`node0075`). The Copper starts again at
  `COP1LC` at each vertical blank (`node0050`).
- Georg Steger, *ScrollingTrick*, version 1.0, Aminet `dev/src`, 1999
  (resource `scrolling-trick`), read on 2026-11-26 from
  `https://ftp.fau.de/aminet/dev/src/ScrollingTrick.lha` (Wayback copy of
  the package page:
  `https://web.archive.org/web/20260421172002/http://aminet.net/package/dev/src/ScrollingTrick`).
  It is the report and code of one programmer. Its `Scroller_YUnlimited2`
  text uses a bitmap only a little taller than the screen. A Copper WAIT
  for the line where the display would leave the bitmap points the planes
  at its top again. A blit that crosses the end of the bitmap is two
  blits. Its demos use 16 × 16 blocks, one buffer and OS 3.0.

Our adaptation, the ring:

- Make each bitmap 384 pixels (48 bytes) wide in each plane line, and 168
  rows (7 tile rows) high, with four interleaved planes. World pixel
  (x, y) of plane p is at ring + x / 8 + p × 48 + (y mod 168) × 192.
- The ring is linear in x. When the view moves right by 16 pixels, the
  pointers move by 2 bytes. A line that leaves at the left comes back at
  the right of the line above. ScrollingTrick describes the same effect
  for an interleaved bitmap (`xlimited` text).
- Deduction: memory at (x, plane p) is also (x − 384, plane p + 1). So a
  new tile column overwrites only the column 16 tiles to its left. The
  320-pixel view touches at most 15 tiles (360 pixels), so it never needs
  that column. The 144-line view touches at most 7 tile rows. So the slot of
  a new tile row holds a row that the view no longer needs.
- Deduction: over the full width of the world, the view moves on through
  memory by 3072 / 8 = 384 bytes. Add 4 rows (768 bytes) after the ring
  for that creep, and 2 bytes before it for the extra word when X0 < 16.
  Each ring is then 33,026 bytes.
- Ring row 0 comes at view line kw = 168 − (Y0 mod 168). When kw < 144,
  put a WAIT for line 44 + kw at horizontal position 0 in the Copper list,
  then 8 moves that point the four planes at ring row 0.

Measured result: the ring-scroll check passes after a path that crosses
the wrap in both directions. The control `no-wrap` fails from the wrap
line, where the display reads the tail.

## Fixed HUD below the view

Our adaptation: the HUD is its own bitmap. At the first HUD line, the
Copper sets the 8 HUD pointers, `BPLCON1` to 0 and both modulos for the
HUD. The fetch still starts at `$30`, so point plane p at hud − 2 + p × 40
and use the modulo 160 − 42 = 118.

Measured result: the HUD split at WAIT (188, h 0) with these 11 moves
leaves no wrong line and no blank line in the ring-scroll check. The
control `hud-scroll` (no split) and the control `hud-delay` (no `BPLCON1`
reset) fail from line 188.

## Copper limits

Published explanations (HRM chapter 2):

- A MOVE takes 4 memory cycle times and a WAIT takes 6 (`node0049`).
- WAIT holds the line in bits 15–8, so line 255 is the largest. Line 256
  compares as 0 (`node004B`). For a line past 255, wait for line 255 first.
  Then wait for the line − 256 (`node004D`).
- The horizontal position is `$00` to `$E2`, and its lowest bit is not
  used. The horizontal blank is `$0F` to `$35` (`node004C`).

Deduction: after WAIT (line, h 0), 8 moves end at about h `$26`, before the
fetch at `$30`. The view and the HUD are on lines 44–243, so no wait in
this design is past line 255. A PAL display or a taller view needs the
two-wait form. ScrollingTrick also says that 7 or 8 planes can need more
moves than the horizontal blank holds. It changes the modulo on the line
before instead.

## Draw only the new tiles

Our adaptation:

1. Keep a tile range for each buffer: the columns and the rows that it
   holds.
2. For each picture, find the range that the view needs. Draw each needed
   column that the buffer does not hold, for all needed rows. Then draw
   each needed row that it does not hold, for all needed columns.
3. Store the needed range as the range of that buffer.

Both buffers get the same new tiles, one picture apart. Measured result:
the control `shared-state` keeps one range for both buffers and fails from
the first line. The control `no-right-edge` fails with a stale column.

Our adaptation for 24-pixel tiles: tile column c starts at byte 3c. For
even c, blit 2 words from byte 3c. For odd c, start at byte 3c − 1. Store
each tile twice, aligned and moved right by 8 pixels, with a mask for each
version. Then each tile is one blit with no shift: A = mask, B = tile,
C = D = ring, function `$CA` (HRM `node011F`). It is 96 lines (24 rows ×
4 planes) high, with C and D modulo 44, and keeps the next tile's pixels.

## Double buffering and blitter objects

Use two buffers, each with its own ring and its own Copper list, as in
[blitter objects](blitter-objects.md#show-only-finished-frames). Patch only
the hidden list: `BPLCON1`, the 8 top pointer words, the wrap WAIT and its
8 pointer words.

For blitter objects, our adaptation is this order in each picture:

1. Restore the saves of the hidden buffer.
2. Draw the new edge tiles.
3. Save and draw each object that touches the view, at its ring address.
   An object that crosses ring row 167 is two blits.

Deduction: an object that touches the view stays within 64 pixels of it in
x and within the 24 hidden ring rows in y. So a spill of its blit lands in
memory that this frame does not show. The next restore of that buffer puts
it back before the edge tiles draw over it.

Measured result: the `cargo` and `cargo-odd` variants pass with five
objects, one of which moves through the final view area. The control
`cargo-no-clip` (draw every object) fails, because an object outside the
view lands in a ring slot that now holds a view row. The control
`cargo-no-restore` leaves a trail. The control `cargo-restore-late`
(restore after the edges) fails on the 3 rows that spill into a new tile
row.

Limit: the check compares only the final frame. Deduction: a restore from
the saves of the other buffer can pass it. Each list holds absolute
addresses, so the other list restores the other buffer one picture later,
into the shown buffer. That flickers, but leaves no mark at the end. Keep
the saves and the list of each buffer apart.

## Sprites and the early fetch

Published explanations (HRM):

- `DDFSTRT` `$30` "will disable sprite 7" (`node0089`).
- A fetch start earlier than `$38` disables some sprites (`node0085`).
  Bitplane DMA has priority over sprite DMA (`node012B`). Figure 6-9
  (`node02D4`) shows that a fetch that starts early takes the slots of
  the highest sprites. We read the figure as an image.

Measured result on `a500` in Amiberry 8.5.0, with four planes and
`DDFSTRT` `$30` (the ring-scroll `sprites` variants):

- Sprites 0–5 show correctly. The control `sprites-off` fails.
- Sprite 6 shows wrong data. The control `sprite6-correct` fails. The
  variant `sprites-ddf38` passes the same test at `$38`.
- Sprite 7 shows nothing. The control `sprites-ddf38-band7` fails at `$38`.

The check and `node0089` disagree about sprite 6. The code obeys the check:
use only sprites 0–5 with this scroll. More about sprites is in
[hardware sprites](hardware-sprites.md).

## Measured cost

Measured result. Each value is the number of raster lines from the start
of the edge work to the end of the last blit. The display is on, with four
planes. The CPU polls BBUSY during each blit, and the data hunk was in
slow RAM. The target is `a500` in Amiberry 8.5.0.

| Work | Lines |
| --- | --- |
| Path pictures that drew a tile | 76 of 340 |
| One new column (7 tiles), worst on the path | 42 |
| One new row, worst on the path | 100 |
| One column and one row (22 tiles), worst on the path | 161 |
| Bench: 1 tile, 1 column, 1 row of 14 tiles | 10, 58, 114 |
| Bench with `BLTPRI` on | 8, 52, 103 |

So one tile costs about 8 lines. Each buffer gets the same edge one
picture apart, so one tile boundary costs two such pictures. At 2 pixels
for each frame, a boundary in one direction comes every 12 frames (our
calculation).

To measure again, run the ring-scroll `snapshot` (and `--variant hog` for
`BLTPRI`), then read `costs.bin`, as
[its README](../../examples/ring-scroll/README.md#see-and-check-it)
describes.

Derived calculation from `node012A`: a tile blit uses A, B, C and D, so
each word costs 8 ticks. 96 lines × 2 words × 8 ticks is 1536 ticks, or
215 microseconds. That is 3.4 lines. The measured 8 lines also hold the
display DMA, the Copper, the CPU setup and the BBUSY polls on the chip
bus (deduction).

A corner costs 161 lines, and 20
[blitter objects](blitter-objects.md#measured-cost) cost 87 lines.
Together they can take more than one frame. Then that picture shows for
two frames. These ways can cut the peak, but they are not measured:
`BLTPRI` during the edge (the bench is 10 % faster) and setup code in fast
RAM. Also an eighth ring row drawn ahead in parts, as in ScrollingTrick,
or a limit on the edge work in each picture.

## Failure cases

- **The delay in the wrong direction.** A delay of 16 − d moves the
  picture the wrong way (control `wrong-dir`).
- **One delay field only.** Bits 3–0 alone delay only planes 1 and 3
  (control `pf1-only`).
- **No reload at the wrap.** The display reads past the ring (control
  `no-wrap`).
- **A HUD with the view's delay.** The extra word shows at the left of the
  HUD (control `hud-delay`).
- **One tile range for two buffers.** The second buffer misses the tiles
  that the first buffer drew (control `shared-state`).
- **Objects drawn outside the view.** Their spill lands on visible rows
  (control `cargo-no-clip`).
- **The restore after the edges.** The restore puts old background over
  new tiles (control `cargo-restore-late`).
- **Sprites 6 and 7.** They do not show correctly with `DDFSTRT` `$30`.

## What the check proves

`uv run python scripts/amiga.py check examples/ring-scroll` compares the
200 display lines 44–243 with a model. It also compares the final view
position, the `BPLCON1` value and the wrap WAIT. The model comes from
the path and the sources, not from the program.

The check proves the ring
addresses, the delay, the separate tile ranges, the wrap and the HUD split
at the end of the path. The variants prove the other buffer, the far
corner, the blitter objects and the sprites. Thirteen failure controls
must fail (the example README lists them). The check is a fact about
Amiberry 8.5.0, not a physical Amiga. It looks only at the final frame.

## Open questions

- **Physical hardware.** All results are from Amiberry 8.5.0. The sprite
  6 result disagrees with `node0089`. A physical A500 would settle it.
- **Copper time at the wrap and the HUD.** 8 moves after WAIT (line, h 0)
  and 11 moves at the HUD work in the emulator. The slot time on hardware
  is not measured. One blank line before the HUD would remove the doubt.
- **The edge and the objects together.** A corner and 20 objects may take
  more than one frame. That is not measured together.
- **Large jumps.** A move of more than one tile in one picture is handled,
  but not measured.
- **PAL or a taller view.** A wait past line 255 needs two waits
  (`node004D`). It is not tested.
