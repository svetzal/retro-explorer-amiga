# Scroll a large tile world smoothly

This example shows how to scroll a view of four lowres planes over a large
world of tiles. The view moves a few pixels in each frame, in all eight
directions. The
world is 128 × 128 tiles of 24 × 24 pixels (3072 × 3072 pixels). The view
is 320 × 144 pixels. A fixed HUD of 320 × 56 pixels is below it. Two
buffers keep each picture hidden until it is complete.

Each buffer has a bitmap that is only a little larger than the view. It is
linear in x and circular in y, so this README calls it a ring. In each
picture, the program does these steps in the hidden buffer:

1. It draws the tiles that come into the view, one blit for each tile.
2. It writes the fine scroll (`BPLCON1`) and the plane pointers into the
   Copper list of that buffer.
3. It writes the Copper WAIT for the line where the view reaches the end
   of the ring. There, the Copper points the planes at the start of the
   ring again.

The Copper list also changes the pointers, the fine scroll and the modulo
at the first HUD line. So the HUD does not move.

The `cargo` variants also draw blitter objects at world positions while
the view moves. The `sprites` variants show which hardware sprites stay
usable when the data fetch starts early.

The example does not read input. It does not spread the edge work over
more than one picture. It does not scroll a PAL display or a view that
goes past line 255. It runs on the `a500` target (OCS, Kickstart 1.3) with an
NTSC display.

## How to choose

| Method | Chip RAM for each buffer | Work when the view moves | Limits |
| --- | --- | --- | --- |
| Ring: linear in x, circular in y (default) | 33,026 bytes | Only the new tiles: about 8 raster lines for each tile (measured) | A Copper WAIT and 8 moves at the wrap line. Sprites 6 and 7 are lost |
| One bitmap for the whole world | 4,718,592 bytes | None | Far more than the 512 KiB of chip RAM of the `a500` target |
| A bitmap of 16 × 8 tiles, redrawn when the view reaches its edge | 36,864 bytes | All 105 tiles of the view at each redraw: about 850 lines, so several frames (our estimate from the tile cost) | A pause at each redraw. Not measured |
| The new tiles spread over 16 steps, as in ScrollingTrick | As the ring | One part of a tile row in each picture | Needs a margin of tiles drawn ahead. Not measured here |

Our calculations: the whole world is 3072 × 3072 × 4 / 8 bytes. A view of
320 × 144 pixels covers at most 15 × 7 tiles. A bitmap of 16 × 8 tiles is
384 × 192 pixels. The ring uses 168 rows × 192 bytes, a tail of 768 bytes
and a pad of 2 bytes.

This example uses about 84 KB of chip RAM. That is the two rings, the HUD
(8,962 bytes), the tiles (7,680 bytes), the masks (768 bytes) and the two
Copper lists. The world map (16,384 bytes) is in any RAM.

The default draws the tiles for both buffers, one picture apart. Each
buffer keeps its own range of tiles. A picture that draws no tile costs no
blitter time.

Scroll registers for a view position (X0, Y0), all from the sources below:

| Item | Value |
| --- | --- |
| `DDFSTRT`, `DDFSTOP` | `$30`, `$D0`: 21 words, one word before the normal start |
| First fetched pixel Xf | 16 × ceil(X0 / 16) − 16 |
| Plane p pointer at the top | ring + Xf / 8 + p × 48 + (Y0 mod 168) × 192 |
| Delay d | Xf + 16 − X0, from 0 to 15 |
| `BPLCON1` | d × `$11` (both playfields) |
| `BPL1MOD`, `BPL2MOD` | 192 − 42 = 150 in the view, 160 − 42 = 118 in the HUD |
| Wrap line | 44 + 168 − (Y0 mod 168), when it is in the view |
| HUD at line 188 | pointers hud − 2 + p × 40, `BPLCON1` 0, modulo 118 |

## Where the example is

The example is the ten marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 10`: the ring layout. A world pixel (x, y) of plane
   p is at ring + x / 8 + p × 48 + (y mod 168) × 192. The 384-pixel line
   and the 7 tile rows are the reasons why a new tile never overwrites a
   tile that the view needs.
2. `; >>> EXAMPLE 2 of 10`: the two buffer records `buf0` and `buf1`. Each
   has its ring, its Copper list, its held tile range and its cargo saves.
3. `; >>> EXAMPLE 3 of 10`: `mask_even` and `mask_odd`. A tile of 24
   pixels starts at byte 3c of a line. For an odd column c that byte is
   odd, so the tile has a second, shifted version and its own mask.
4. `; >>> EXAMPLE 4 of 10`: `draw_tile`. One 2-word blit of 96 lines (24
   rows × 4 planes), `BLTCON0` `$0FCA`, C and D modulo 44.
5. `; >>> EXAMPLE 5 of 10`: `update_edges`. It compares the tile range that
   the view needs with the range that the hidden buffer holds. It draws
   new columns, then new rows.
6. `; >>> EXAMPLE 6 of 10`: `patch_copper`. It calculates the delay, the
   top pointers and the wrap WAIT, and writes them into the list.
7. `; >>> EXAMPLE 7 of 10`: the Copper list: the fetch, the modulo,
   `BPLCON1`, the top pointers, the wrap and the HUD split.
8. `; >>> EXAMPLE 8 of 10`: the HUD pointers, one word before the HUD.
9. `; >>> EXAMPLE 9 of 10`: `picture`, the order of the work. Restore the
   cargo, draw the edges and draw the cargo. Then patch the list, show it
   at the next frame and swap the buffers.
10. `; >>> EXAMPLE 10 of 10`: `restore_cargo` and `draw_cargo`, in the
    `cargo` variants only. An item is drawn only when it touches the view.
    An item that crosses ring row 167 is two blits.

The code under `; --- CONTEXT` is only context. It makes test tiles, a
test world and a test HUD, and moves the view along a fixed path of 340
pictures. It also measures the cost (`record_cost`, `bench`) and reports
the checkpoint. The sprite code is only for the `sprites` variants.

The test makes a wrong result visible. The world is coloured stripes,
except for a window of colour 0 at the end of the path. Colour 0 and the
HUD colour 7 are both `$246`. So each line of the final picture is `$246`
only if the view shows exactly that window and the HUD is correct. The
rings start filled with colour 15, so a tile that is not drawn shows. The
path crosses many tile columns and rows in both directions, and crosses
the ring wrap in both directions.

## See and check it

Open a terminal in the starter folder. Run one line:

```sh
uv run python scripts/amiga.py run examples/ring-scroll                     # the scroll
uv run python scripts/amiga.py run examples/ring-scroll --variant odd       # the other buffer at the end
uv run python scripts/amiga.py run examples/ring-scroll --variant far       # near the far corner of the world
uv run python scripts/amiga.py run examples/ring-scroll --variant cargo     # with blitter objects
uv run python scripts/amiga.py run examples/ring-scroll --variant sprites   # with eight sprites over the HUD
```

`run` opens Amiberry in a window. Close the window to stop it. When the
path ends, the picture stays.

```sh
uv run python scripts/amiga.py check examples/ring-scroll
uv run python scripts/amiga.py check --variant odd examples/ring-scroll
```

`check` compares the 200 display lines 44–243 with
[expected.py](expected.py). It also compares the final X0 and Y0, the
`BPLCON1` value and the wrap WAIT of the shown Copper list. These variants
must pass:

| Variant | What it shows |
| --- | --- |
| (default) | Buffer 1 shows at (868, 1039): delay 12, wrap at line 181 |
| `odd` | One more picture at the same place, so buffer 0 shows |
| `far` | The path near tile column 127 and row 127, with the full x creep |
| `cargo`, `cargo-odd` | Five blitter objects in world positions, then a clean final view |
| `sprites` | Sprites 0–5 show correctly, and sprite 7 shows nothing |
| `sprites-ddf38` | With `DDFSTRT` `$38`, sprites 0–6 show correctly (HUD bands 0–6 only) |
| `hog` | The measurement with `BLTPRI` on. The picture does not change |

These failure controls must fail:

- `no-right-edge` does not draw a column that comes in at the right.
- `shared-state` keeps one tile range for both buffers.
- `wrong-dir` uses the delay 16 − d, as if the delay moved the picture
  left.
- `pf1-only` writes d only in bits 3–0 of `BPLCON1`.
- `no-wrap` does not point the planes at ring row 0 at the wrap line.
- `hud-scroll` does not change the pointers, the delay or the modulo at
  the HUD.
- `hud-delay` changes the HUD pointers and modulo, but not `BPLCON1`. The
  hidden early word then shows at the left of the HUD.
- `cargo-no-clip` draws each item in each picture, also when it is not in
  the view.
- `cargo-restore-late` restores the cargo after the edge tiles.
- `cargo-no-restore` does not restore the cargo.
- `sprites-off` has no sprite DMA, so the holes under sprites 0–5 show.
- `sprite6-correct` claims that sprite 6 shows its data at `DDFSTRT`
  `$30`.
- `sprites-ddf38-band7` claims that sprite 7 shows nothing at `DDFSTRT`
  `$38`.

To measure the cost of the edges, run a snapshot:

```sh
uv run python scripts/amiga.py snapshot examples/ring-scroll                 # the cost
uv run python scripts/amiga.py snapshot --variant hog examples/ring-scroll   # the bench with BLTPRI on
```

Then read `build/ring-scroll[-hog]/a500/costs.bin`: ten big-endian words.
The words are, in order:

1. the number of path pictures that drew a tile
2. the worst picture, in raster lines, and its number of tiles
3. the worst picture with columns only, and the worst with rows only
4. the column count and the row count of those two pictures
5. the bench from line 60: one column (7 tiles), one row (14 tiles) and
   one tile.

Each time starts before the first blit and ends when the last blit is
done. The display is on.

| Measured on `a500`, Amiberry 8.5.0 | Lines |
| --- | --- |
| Path pictures that drew a tile | 76 of 340 |
| Worst picture: one column and one row, 22 tiles | 161 |
| Worst picture with one column only (7 tiles) | 42 |
| Worst picture with one row only | 100 |
| Bench: 1 tile, 1 column, 1 row | 10, 58, 114 |
| Bench with `BLTPRI` on (`hog`) | 8, 52, 103 |

The data hunk was in slow RAM in these runs, and the CPU polls BBUSY
during each blit.

To see what sprite 6 shows, run
`uv run python scripts/amiga.py snapshot --variant sprite6-correct examples/ring-scroll`
and look at lines 231–235 of `screen.png`. In our run, sprite 6 was
transparent on every second line, and some pixels had another value on
the other lines. This pattern is an observation only. Do not use sprite 6
or 7 with `DDFSTRT` `$30`.

## Sources

Commodore-Amiga, *Amiga Hardware Reference Manual*, third edition,
Addison-Wesley, 1991 (resource `amiga-hardware-reference-manual`). Read on
2026-11-26 from the Wayback copies of the ADCD 2.1 pages at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/<node>.html`:

- Chapter 3 (`node0087`): vertical scroll by a change of the plane
  pointers.
- Chapter 3 (`node0088`): the extra fetch word, and one pixel of delay
  moves the picture one pixel right, from 0 to 15.
- Chapter 3 (`node0089`): `DDFSTRT` `$30` for scrolling, `DDFSTOP` the
  same. The manual says that this disables sprite 7.
- Chapter 3 (`node008A`, `node008C`): the modulo is two less than without
  scrolling (42 bytes fetched).
- Chapter 3 (`node008B`): `BPLCON1` bits 3–0 for playfield 1 and 7–4 for
  playfield 2. Set both.
- Chapter 3 (`node0072`, `node0085`): the fetch start and stop, the words
  fetched, and that a start before `$38` disables some sprites.
- Chapter 2 (`node0049`, `node004B`, `node004C`, `node0050`): the time of a
  MOVE and a WAIT, the WAIT format, the horizontal positions and the
  restart at `COP1LC`.
- Chapter 6 (`node011F`, `node012A`, `node012B`): the cookie-cut function,
  the blit time and the DMA priority.
- Chapter 4 (`node00BA`, `node00BB`) and chapter 7 (`node0159`): the sprite
  control words and `BPLCON2`.

Georg Steger, *ScrollingTrick*, version 1.0, Aminet `dev/src`, 1999
(resource `scrolling-trick`), read on 2026-11-26 from
`https://ftp.fau.de/aminet/dev/src/ScrollingTrick.lha`. Wayback copy of
the package page:
`https://web.archive.org/web/20260421172002/http://aminet.net/package/dev/src/ScrollingTrick`.
It is the report and code of one programmer. Its `Scroller_YUnlimited2`
text describes a bitmap only a little taller than the screen and a Copper
WAIT that points the planes at its top again. Its notes spread the new
blocks over 16 steps. Its demos use 16 × 16 blocks and one buffer.

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
It does not establish them on a physical Amiga:

- The delay moves the picture right, as `node0088` says. Controls
  `wrong-dir` and `pf1-only`.
- At delay 0, the early fetch word does not show. The HUD passes, and the
  control `hud-delay` shows the word at delay 12.
- The Copper wrap with WAIT (line, h 0) and 8 moves, and the HUD split
  with 11 moves, leave no wrong line. Controls `no-wrap` and `hud-scroll`.
- Each buffer needs its own tile range. Control `shared-state`.
- Cargo drawn only in the view, and restored before the edges, leaves no
  mark. Controls `cargo-no-clip`, `cargo-restore-late` and
  `cargo-no-restore`.
- With `DDFSTRT` `$30`, sprites 0–5 show correctly. Control
  `sprites-off`.
- With `DDFSTRT` `$30`, sprite 6 shows wrong data. Control
  `sprite6-correct`. The variant `sprites-ddf38` passes the same test at
  `$38`.
- With `DDFSTRT` `$30`, sprite 7 shows nothing. The control
  `sprites-ddf38-band7` fails at `$38`. `node0089` names only sprite 7.
- The costs above (the `snapshot` measurement).
