# Show hardware sprites over a playfield

Read this guide when a game needs a mouse pointer, a cursor, a few moving
units or an overlay. The CPU and the blitter do not draw sprites. This guide
explains how the OCS sprite hardware shows small objects over or under a
playfield, what it costs and where its limits are.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga and no ECS or AGA target was tested.
- Display: 320 × 200, four lowres planes, `DIWSTRT` `$2c81`, `DDFSTRT`
  `$38`.
- The program takes the machine with `Forbid` and its own Copper list. The
  guide does not cover the operating system's sprite functions.

The example [hardware-sprites](../../examples/hardware-sprites/README.md)
shows the whole method. Its check proves the position, the colours, the
data word order, reuse, an attached pair and the priority. Read
[What the check proves](#what-the-check-proves).

## How the sprite hardware works

The facts in this section are published explanations from Commodore-Amiga,
*Amiga Hardware Reference Manual*, third edition, Addison-Wesley, 1991
(resource `amiga-hardware-reference-manual`). We read the ADCD 2.1 pages on
2026-11-26 through the Wayback Machine, at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`.
Each fact names its node.

- There are 8 sprite DMA channels. A sprite is 16 pixels wide and of any
  height. Each pixel is one of 3 colours or transparent (`node00AF`,
  `node00B5`).
- Sprite pixels are always lowres and non-interlaced, in any playfield mode
  (`node00B5`, `node00CD`).
- Sprite data must be in chip RAM, on even addresses (`node00B9`).
- A data list is a use, then two zero words. A use is two control words,
  then two data words for each line (`node00B9`, `node00BD`).
- `SPRxPOS` holds VSTART bits 7–0 in bits 15–8 and HSTART bits 8–1 in bits
  7–0. `SPRxCTL` holds VSTOP bits 7–0 in bits 15–8, ATTACH in bit 7,
  VSTART bit 8 in bit 2, VSTOP bit 8 in bit 1 and HSTART bit 0 in bit 0.
  VSTOP is the line after the last line (`node00BA`, `node00BB`,
  `node00CE`).
- The position is relative to the start of the display window. The manual's
  example window starts at pixel 64 and line 44, so it adds 64 and 44
  (`node00B2`, `node00B3`).
- The first data word of a line goes to `SPRxDATA` and the second to
  `SPRxDATB`. The first word is the low word: bit 0 of the pixel value
  (`node00BC`, `node00C8`).
- `SPRxPTH` and `SPRxPTL` hold the address of the list. The DMA moves them,
  so write them again in each vertical blank. The Copper usually does this
  (`node00BF`, `node00C0`).
- SPREN, bit 5 of `DMACON`, turns on all 8 channels. Then each channel needs
  a pointer to a real sprite or to a null sprite (`node0170`, `node00C2`).
- If sprite DMA stops while a sprite shows, its last line repeats as a
  vertical bar. A write to `SPRxCTL` disarms a sprite (`node00BE`,
  `node00C8`).
- Change the control words only when the hardware does not read them. The
  vertical blank is safe (`node00C1`).
- Register addresses: `SPR0PTH` `$120`, 4 bytes on for each sprite.
  `SPR0POS` `$140`, `SPR0CTL` `$142`, 8 bytes on for each sprite.
  `COLOR16` to `COLOR31` are `$1A0` to `$1BE` (Appendix B, `node0060`).

### Colours

- Each pair of sprites shares 4 colour registers. Value 0 is transparent.
  Sprites 0 and 1 use 17–19, 2 and 3 use 21–23, 4 and 5 use 25–27, 6 and 7
  use 29–31 (`node00B7`, `node00D0`).
- A lowres playfield of four planes or fewer uses only registers 0–15
  (`node0095`, table 3-17). Our deduction: with four planes, registers
  17–31 belong to the sprites only.
- An attached pair (0+1, 2+3, 4+5, 6+7) has 15 colours, from registers
  17–31. Set ATTACH in the control word of the odd sprite. The odd sprite
  gives bits 3 and 2 and the even sprite bits 1 and 0. Keep both at the
  same position (`node00C6`, `node00CE`).

### Reuse and priority

- A channel can show again lower on the screen. Put the next use after the
  last data line, instead of the zero words. Leave one empty line between
  uses, because the channel reads the next control words in that line
  (`node00C4`).
- A lower-numbered sprite is always in front of a higher one (`node00C3`,
  `node0156`).
- Against the playfield, sprites act as four groups: 0–1, 2–3, 4–5 and 6–7.
  `BPLCON2` bits 2–0 (PF1P) and 5–3 (PF2P) put each playfield at a place
  from 0 (in front of all sprites) to 4 (behind all sprites) (`node0157`,
  `node0159`).

### DMA time

- Each line has 226 memory cycles for DMA, the CPU and the blitter. Sprites
  have 16 of them, 2 for each channel. A slot that a channel does not use
  is free for other work. The 68000 uses only the even cycles
  (`node012B`).
- Bitplane DMA has priority over sprite DMA. A wider display or a scrolled
  display can take the slots of the highest-numbered sprites (`node012B`,
  Figure 6-9 at `node02D4`). A `DDFSTRT` earlier than `$38` disables some
  sprites (`node0085`).

### The operating system

The source is Commodore-Amiga, *Amiga ROM Kernel Reference Manual:
Libraries*, third edition. We read it in ADCD 2.1 (Libraries_Manual_guide)
on 2026-11-26 the same way. Intuition shows its mouse pointer with sprite 0
(`node0392`, `node037F`).
A program that takes the display also takes the pointer.

## The method

This is our adaptation of the chapter 4 steps.

1. Choose the channels. Pairs share colours and priority, so put objects
   that need the same colours or the same depth in one pair.
2. Make each data list in chip RAM: the control words, two words for each
   line, then two zero words. For more uses of the channel, add each use
   before the zero words, at least one empty line lower.
3. Make a null sprite: two zero words. Point each unused channel at it.
4. In the Copper list, before the display starts, write the 8 pointers, the
   sprite colours and `BPLCON2`.
5. Stop DMA, write 0 to each `SPRxCTL`, start the Copper, then set SPREN.
6. To move a sprite, change its control words when the beam is below the
   display or in the vertical blank.

For `DIWSTRT` `$2c81`, playfield pixel (x, y) is HSTART `$80` + x and
VSTART 44 + y. The VSTART value follows `node00B3`. The HSTART value is a
measured result: the controls `shift-left` and `shift-right` fail. The
general rule is the start of the display window (`node00B2`). Only the
`$2c81` case is measured.

## Options and limits

| Item | Limit | Evidence |
| --- | --- | --- |
| Channels | 8, so at most 8 sprites on one line | `node00AF`, `node00C4` |
| Width | 16 pixels; side by side for more | `node00B5`, `node00C5` |
| Colours | 3 and transparent, or 15 for an attached pair (2 channels) | `node00D0`, `node00C6`; check |
| Colour registers | 17–31, free with four planes or fewer | `node0095`; deduction |
| Reuse | Lower on the screen only, one empty line between uses | `node00C4`; check |
| Fetch start | `DDFSTRT` `$38` keeps all 8; `$30` keeps 0–5 only | `node0085`, `node0089`; check |
| Pointer | Sprite 0 under Intuition | RKM `node0392` |
| Priority | Fixed between sprites; four groups against the playfield | `node0156`, `node0159`; check |

## Priority and depth

Our adaptation of `node0159`, with the measured results below:

| `BPLCON2` | Front to back | Use |
| --- | --- | --- |
| `$24` | sprites, playfield | Pointer and cursors over everything |
| `$12` | sprites 0–3, playfield, sprites 4–7 | Flying units in front, low units behind |
| `$00` | playfield, sprites | Sprites show only through colour 0 |

- Measured result: playfield colour 0 never hides a sprite, even with
  `BPLCON2` `$00`. A rear sprite shows through each colour 0 pixel. Use
  colour 0 for pits, grates and gaps that a rear unit can show through. The
  control `zero-hidden` fails.
- Measured result: the Copper can change `BPLCON2` on any line. The example
  changes it for band B only. A HUD band and a play area can have different
  priorities.
- A sprite pixel shows one colour register. Our deduction: a "shadow"
  sprite is a flat dark colour. It does not darken the playfield under it.

### PF2P sets a single playfield

The manual says that PF2P (bits 5–3) is the priority for a normal, single
playfield (`node0159`). The check agrees. With `$10`, sprite 2 is in front
of a pixel of colour 2, and the variant `pf2-only` passes. With `$02` (PF1P
only), sprite 2 is hidden, and the control `pf1-only` fails.

PF1P has no effect on a single playfield. You can write the same value in
both fields (`$00`, `$09`, `$12`, `$1B` or `$24`), but it is not necessary.

## Measured cost

Measured result on `a500` in Amiberry 8.5.0, with four lowres planes on.
Each value is in colour clocks, from line 60. Run the three `dma-*` variants
of the example and read `times.bin`, as
[its README](../../examples/hardware-sprites/README.md#see-and-check-it)
describes.

| Sprite DMA | One D-only blit of 256 × 32 words | 2000 CPU reads of chip RAM |
| --- | --- | --- |
| Off | 26201 | 19474 |
| On, 8 null sprites | 26189 | 19464 |
| On, 8 sprites on lines 30–249 | 29503 (+12.6 %) | 19803 (+1.7 %) |

- Null sprites cost nothing that this measures.
- 8 sprites on every line of the blit made it about 12 % slower: about 25
  colour clocks on each line. The source gives 16 slots. The difference is
  an open question.
- The CPU lost less than 2 %. It uses even cycles only (`node012B`).

The sprites themselves need no CPU or blitter work. To move one, the
program writes two words.

## When to use sprites and when to use blitter objects

Use sprites for a few objects that move often: a pointer, a cursor or
selection box, and some units. They need no save, draw or restore, and they
do not touch the bitmap. Use [blitter objects](blitter-objects.md) in these
cases:

- More than 8 objects can be on one line.
- An object needs the playfield colours.
- An object is wide.

For example, a factory game with up to 24 cargo items on one line must
draw the cargo with the blitter. Its pointer and a few drones can be
sprites.

## Failure cases

- **A channel without a pointer.** With SPREN on, a channel with no valid
  pointer can show random data (`node00C2`). Point unused channels at a
  null sprite.
- **A sprite left armed.** The firmware can leave a sprite armed. When DMA
  stops, its last line repeats as a bar (`node00BE`). Write 0 to each
  `SPRxCTL` first.
- **The wrong word order.** The *ROM Kernel Reference Manual: Libraries*
  (ChangeSprite, Libraries_Manual_guide `node037C`) says that the first
  word holds the high bit. The Hardware Reference Manual says the low bit.
  The check agrees with the Hardware Reference Manual. The control
  `word-order` fails.
- **No empty line between uses.** Measured result: a use that starts on
  the line where the last one stops starts one line late, and its last row
  is lost. The variant `gap0` passes and the control `gap0-mark` fails. Our
  deduction from `node00C8`: the lost row is then read as the next control
  words, which can make a stray sprite.
- **An early data fetch.** `DDFSTRT` `$30` "will disable sprite 7"
  (`node0089`). Measured result with `DDFSTRT` `$30` and four planes, on
  `a500` in Amiberry 8.5.0: sprites 0–5 show correctly, sprite 6 shows
  wrong data and sprite 7 shows nothing. The
  [ring-scroll](../../examples/ring-scroll/README.md) `sprites` variant
  checks it. Its controls `sprites-off`, `sprite6-correct` and
  `sprites-ddf38-band7` fail, and its variant `sprites-ddf38` passes the
  same test at `$38`. The code obeys the check, not `node0089`: with this
  fetch start, use sprites 0–5 only. Read
  [smooth scrolling](smooth-scrolling.md#sprites-and-the-early-fetch).
  This example's `ddf30` snapshot is not a clean test: its plane pointers
  do not start 2 bytes early, so the playfield moves 16 pixels to the left.
- **A Copper macro named `MOVE`.** vasm then reads each `move` instruction
  as the macro. Name Copper macros `CMOVE` and `CWAIT`.

## What the check proves

`uv run python scripts/amiga.py check examples/hardware-sprites` compares 58
whole display lines. In each test band, the playfield has a 16-pixel hole
of another colour. The sprite must fill it exactly, in the band colour and
in front. So the check proves these facts: the position to one pixel, the
height, the colour and the data word order. It also proves reuse, the
attached colour and the priority of band B.

Ten failure controls must fail. The example README lists them.

The check is a fact about Amiberry 8.5.0, not a physical Amiga. It covers
only `DIWSTRT` `$2c81` and `DDFSTRT` `$38`. The ring-scroll check covers
`DDFSTRT` `$30`.

## Open questions

- **Blitter cost per line.** 8 sprites cost a D-only blit about 25 colour
  clocks on each line, but the source gives 16 slots. A cycle-exact trace
  or a physical machine would settle it.
- **`DDFSTRT` `$30` on a physical Amiga.** In Amiberry, sprite 6 shows
  wrong data and sprite 7 shows nothing (ring-scroll check). `node0089`
  names only sprite 7. A physical A500 would settle the conflict.
- **Other display windows.** Only `DIWSTRT` `$2c81` is measured.
