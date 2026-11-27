# Show hardware sprites over a playfield

This example shows how to put hardware sprites on the screen over a
playfield of four lowres planes. It shows these items:

- the position and the control words
- the colour registers of each sprite pair
- one sprite channel used three times down the screen
- an attached pair with 15 colours
- null sprites for unused channels
- the priority between sprites and the playfield.

The display does each sprite in each frame from its data list. The CPU and
the blitter do not draw it.

The example does not move the sprites, read the mouse, detect collisions or
use the operating system's sprite functions. It runs on the `a500` target
(OCS) with a 320 × 200 NTSC display.

## How to choose

| Option | Channels | Width | Colours | Colour registers | Notes |
| --- | --- | --- | --- | --- | --- |
| One sprite (default) | 1 | 16 pixels | 3 and transparent | 17–19, 21–23, 25–27 or 29–31, shared by the pair | Any height |
| Two sprites side by side | 2 | 32 pixels | 3 each | As above | Lower number in front |
| Attached pair (0+1, 2+3, 4+5, 6+7) | 2 | 16 pixels | 15 and transparent | 17–31 | ATTACH on the odd sprite |
| Reuse of one channel | 0 more | 16 pixels | As the channel | As the channel | One empty line between uses |
| Blitter object | 0 | Any | Playfield colours | 0–15 | Read [blitter-objects](../blitter-objects/README.md) |

Limits: 8 channels, so at most 8 sprites on one line. A playfield of four
planes or fewer uses only registers 0–15, so 17–31 are free for sprites.

Priority against the playfield is set by `BPLCON2`, for four groups of
sprites (0–1, 2–3, 4–5, 6–7):

| `BPLCON2` | Order, front to back | Use |
| --- | --- | --- |
| `$24` | all sprites, playfield | Pointer, units over everything |
| `$1B` | sprites 0–5, playfield, sprites 6–7 | |
| `$12` | sprites 0–3, playfield, sprites 4–7 | Flying units in front, low units behind |
| `$09` | sprites 0–1, playfield, sprites 2–7 | |
| `$00` | playfield, all sprites | Sprites only in colour 0 areas |

The order comes from `node0159`. The check covers `$00`, `$12` and `$24`.
Write the same value in both 3-bit fields. Playfield colour 0 never hides a
sprite.

## Where the example is

The example is the six marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 6`: the `SPRITE` macro. It makes the two control
   words. For playfield pixel (x, y) with `DIWSTRT` `$2c81`, HSTART is
   `$80` + x and VSTART is 44 + y. VSTOP is VSTART + height.
2. `; >>> EXAMPLE 2 of 6`: the data lists `null`, `spr0`, `spr2`, `spr4`,
   `spr6` and `spr7`, in a `DATA_C` section. Each line has two words: the
   first word gives bit 0 of each pixel and the second gives bit 1. Two
   zero words end a list. `spr0` has three uses. `spr7` has ATTACH set.
3. `; >>> EXAMPLE 3 of 6`: the loop that writes the eight sprite pointers
   into `copper_sprites`. Unused channels 1, 3 and 5 point to `null`.
4. `; >>> EXAMPLE 4 of 6`: the start of the Copper list. It writes the eight
   pointers, the sprite colours and `BPLCON2` in each frame.
5. `; >>> EXAMPLE 5 of 6`: stop DMA, write 0 to each `SPRxCTL` to disarm the
   sprites, start the Copper, then set `DMACON` to `$83E0`. SPREN is bit 5.
6. `; >>> EXAMPLE 6 of 6`: a Copper write of `BPLCON2` on line 104 and again
   on line 112. Priority can change on any line.

The code under `; --- CONTEXT` sets up the display and fills a test
playfield. The playfield is colour 1, with 16-pixel holes of colour 2. In
each test band, the Copper sets `COLOR00`, `COLOR01` and the sprite colour
to one band colour. Then a line is one colour only when the sprite fills its
hole exactly. These colour moves, the holes and the checkpoint are only for
the check. The `COST` code is only for the `dma-*` measurements.

| Band | Lines | What it shows |
| --- | --- | --- |
| A | 64–73 | Sprite 0: position, height, colour 17, word order |
| C | 84–93, 95–99 | Sprite 0 used again twice, with one empty line (94) |
| B | 104–111 | `BPLCON2` `$12`: sprite 2 in front, sprite 4 behind |
| B2 | 114–121 | `BPLCON2` `$00`: sprite 2 over a colour 0 hole |
| D | 134–141 | Sprites 6 and 7 attached: value 9, colour 25 |

## See and check it

Open a terminal in the starter folder. Run one line:

```sh
uv run python scripts/amiga.py run examples/hardware-sprites                  # the sprites
uv run python scripts/amiga.py run examples/hardware-sprites --variant gap0   # reuse with no empty line
```

`run` opens Amiberry in a window. Close the window to stop it.

```sh
uv run python scripts/amiga.py check examples/hardware-sprites
uv run python scripts/amiga.py check examples/hardware-sprites --variant gap0
```

`check` compares 58 whole display lines with [expected.py](expected.py).
The `gap0` variant starts the third use of sprite 0 on the line where the
second use stops. Its check passes: the use loses its first line. The
`pf2-only` variant writes `$10` (PF2P only). Its check passes. These
failure controls must fail:

- `shift-left` and `shift-right` move sprite 0 by one pixel.
- `word-order` swaps the two data words, so the pixel value is 2.
- `no-reuse` ends the list of sprite 0 after its first use.
- `gap0-mark` gives the first row of the `gap0` use another colour. It shows
  on line 95, so the use starts one line late.
- `all-behind` (`$00`) and `all-front` (`$24`) change the priority in band B.
- `pf1-only` (`$02`) sets only PF1P, which has no effect on a single
  playfield.
- `no-attach` clears ATTACH.
- `zero-hidden` claims that the playfield hides sprite 2 over colour 0.

To measure what sprite DMA costs, run three snapshots:

```sh
uv run python scripts/amiga.py snapshot examples/hardware-sprites --variant dma-off   # no sprite DMA
uv run python scripts/amiga.py snapshot examples/hardware-sprites --variant dma-null  # 8 null sprites
uv run python scripts/amiga.py snapshot examples/hardware-sprites --variant dma-full  # 8 sprites on lines 30-249
```

Then read the four longs of `build/hardware-sprites-<variant>/a500/times.bin`.
Each long is `VPOSR` and `VHPOSR`: the line is bits 16–8 and the colour
clock is bits 7–0. The first pair times one D-only blit of 256 × 32 words.
The second pair times 2000 reads of chip RAM by the CPU.

The `ddf30` variant starts the data fetch at `$30`. Run `snapshot` and look
at band D in `screen.png`. The playfield also moves 16 pixels to the left.

## Sources

Commodore-Amiga, *Amiga Hardware Reference Manual*, third edition,
Addison-Wesley, 1991 (resource `amiga-hardware-reference-manual`). Read on
2026-11-26 from the Wayback copies of the ADCD 2.1 pages at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`:

- Chapter 4 (`node00B9` to `node00BD`): the data list, the control words
  and the end words.
- Chapter 4 (`node00B2`, `node00B3`): the position is relative to the start
  of the display window.
- Chapter 4 (`node00BF`, `node00C0`, `node00C2`): the pointers, their rewrite
  in each frame and null sprites for unused channels.
- Chapter 4 (`node00C4`): reuse, with one empty line between uses.
- Chapter 4 (`node00C6`, `node00D0`): attached sprites and the colour
  registers.
- Chapter 4 (`node00C8`): a write to `SPRxCTL` disarms a sprite.
- Chapter 3 (`node0095`): a playfield of four planes uses registers 0–15.
- Chapter 7 (`node0159`): `BPLCON2`. Chapter 7 (`node0170`): `DMACON`.
- Appendix B (`node0060`): the register addresses.

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
It does not establish them on a physical Amiga.

- HSTART `$80` + x for `DIWSTRT` `$2c81`. Controls `shift-left` and
  `shift-right`.
- The first data word is bit 0. The *ROM Kernel Reference Manual:
  Libraries* (ChangeSprite, Libraries_Manual_guide `node037C`) says that it
  holds the high bit. Control `word-order`.
- PF2P alone sets the priority of a single playfield, as `node0159` says.
  Variant `pf2-only` and control `pf1-only`.
- Colour 0 does not hide a sprite. Control `zero-hidden`.
- A use with no empty line starts one line late. Variant `gap0` and control
  `gap0-mark`.
