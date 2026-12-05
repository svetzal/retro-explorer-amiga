# Give a program a Workbench icon

This example shows how a program makes a Workbench icon and reads it. An
icon is a `.info` file beside the object that it shows: the icon of
`workbench-icon` is `workbench-icon.info`. The program does four steps:

1. It builds a `DiskObject` with its `Image` and its tool types.
2. It writes the `.info` file with icon.library `PutDiskObject`.
3. It reads the file with `GetDiskObject` and finds the tool type `SOUND`
   with `FindToolType`.
4. It draws the icon's image with Intuition `DrawImage`, then frees the
   `DiskObject` with `FreeDiskObject`.

The example does not show a drawer or disk icon (`DrawerData`), a
Workbench window, the OS 3.5 colour icons or NewIcons. It does not start
the program from Workbench. The disk has no Workbench, so the check cannot
show the icon in a Workbench window. Read the
[Workbench icons guide](../../guidance/techniques/workbench-icons.md) for
the file layout and for how to make an icon from a picture.

## How to choose

| Variation | Variant | Icon type | Images | Highlight | What the file holds |
| --- | --- | --- | --- | --- | --- |
| Tool icon of the program (default) | (main build) | `WBTOOL` (3) | 1 | `GADGHCOMP`: Workbench inverts the colours | 346 bytes: `DiskObject`, `Image`, planes, tool types |
| Project icon of a saved file | `project` | `WBPROJECT` (4) | 1 | `GADGHCOMP` | 365 bytes: as the tool icon, and the default tool `workbench-icon` |
| Tool icon with a selected image | `select` | `WBTOOL` | 2 | `GADGHIMAGE`: Workbench shows the second image | 582 bytes: a second `Image` and its planes |
| Bytes from a host tool | `handmade` | `WBTOOL` | 1 | `GADGHCOMP` | 346 bytes, written with DOS `Write`, each pointer field 1 |
| Icon made from a picture by `build` | `from-picture` | `WBTOOL` | 1 | `GADGHCOMP` | 346 bytes from [crate.png](crate.png). The program only reads it |

Use a tool icon for the program and a project icon for each file that the
program saves. A project icon names the program in `do_DefaultTool`, so a
double-click on the file starts the program. Use `select` when the inverted
colours look wrong.

Most programs do not write their own tool icon. They come with the `.info`
file on their disk. Do that with an icon table in `amiga.toml`, as the
`from-picture` variant does. `build` makes the icon from a picture with
`scripts/icon.py` and puts it beside the program. Read
[project settings](../../guidance/starter/toolchain.md#project-settings).

| Item | Value |
| --- | --- |
| Image | 40 x 18 pixels, depth 2, `PlanePick` 3, `PlaneOnOff` 0 |
| Gadget | 40 x 19: one line more than the image, for space above the name |
| Plane data | 3 words a row (40 rounded up to 48 bits), 18 rows, 2 planes: 216 bytes |
| Memory | The `Image` plane data must be in chip RAM (RKM `node01BA`). The data section is `DATA_C` |
| Stack | `do_StackSize` 8192. With 0, Workbench uses 4096 |
| Position | `NO_ICON_POSITION` (`$80000000`): Workbench picks a place |
| Tool types | `SOUND=ON`, `SPEED=FAST` |

| Kickstart | icon.library | Result of this example |
| --- | --- | --- |
| 3.1 (`a1200`) | In ROM | The icon is written, read and drawn |
| 1.3 (`a500`) | Not in ROM. Workbench 1.3 loads it from `LIBS:` | Main build: `OpenLibrary` fails, and the program continues with no icon |
| 1.3 (`a500`), `wb13` variants | Version 34.2 from the owner's Workbench 1.3 disk, in `libs/` | The icon is written, read and drawn, with the same bytes as on 3.1 |

## Where the example is

The example is the four marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 4`, at `diskobj`: the `DiskObject`, the `Image`
   (`image`, `planes`), the selected image (`selimage`, `selplanes`), the
   tool type array (`tooltypes`) and the default tool text (`deftool`).
   Set `do_Magic` to `WB_DISKMAGIC` (`$E310`) and `do_Version` to
   `WB_DISKVERSION` (1). `PutDiskObject` writes them as they are.
2. `; >>> EXAMPLE 2 of 4`: `OpenLibrary("icon.library", 33)`. If it fails,
   continue with no icon. Then `PutDiskObject(name, diskobj)`. It appends
   `.info` to the name. The `handmade` variant writes the bytes at
   `handmade` with DOS instead. The `from-picture` variants write nothing.
   Their icon table in [amiga.toml](amiga.toml) makes the file from
   [crate.png](crate.png), and `build` puts it on the disk. The palette
   indexes of the picture are the pens 0 to 3. [crate-selected.png](crate-selected.png) is the
   picture of the `wrong-picture` control.
3. `; >>> EXAMPLE 3 of 4`: `GetDiskObject(name)` and `FindToolType`. The
   copies into the result block are for the check only.
4. `; >>> EXAMPLE 4 of 4`: `DrawImage` of `gg_GadgetRender` and, if it is
   not 0, `gg_SelectRender`. Then `FreeDiskObject`.

| Function | Offset (LVO) | Registers |
| --- | --- | --- |
| icon `GetDiskObject` | −78 | name in a0, `DiskObject` or 0 in d0 |
| icon `PutDiskObject` | −84 | name in a0, `DiskObject` in a1, 0 in d0 if it fails |
| icon `FreeDiskObject` | −90 | `DiskObject` in a0 |
| icon `FindToolType` | −96 | tool type array in a0, name in a1, value or 0 in d0 |
| intuition `DrawImage` | −114 | `RastPort` in a0, `Image` in a1, x in d0, y in d1 |

The code under `; --- CONTEXT` is only context. It opens dos.library and
intuition.library, and reads the written file back as bytes. It opens a
screen on a bitmap in the data section, and reports the checkpoint. The data section
has a fixed layout, so that the model can find each part:

| Offset from `data` | Part |
| --- | --- |
| 0, 80, 100 | `DiskObject`, `Image`, plane data |
| 316, 336 | Selected `Image`, its plane data |
| 552, 564, 584 | Tool type array, tool type texts, default tool text |
| 1536 | The `.info` file, read back with DOS (for the check only) |
| 2304 | The result block (for the check only) |
| 4096, 12096 | Screen planes 0 and 1. The image is at (16, 8), the selected image at (64, 8) |

To use the example in a program, give the file name of the program to
`PutDiskObject`. Here it is `workbench-icon`, the name that `build` gives
the program on the disk.

## See and check it

Open a terminal in the starter folder. These commands show each variation
on the `a1200` target:

```sh
uv run python scripts/amiga.py run examples/workbench-icon                      # tool icon
uv run python scripts/amiga.py run examples/workbench-icon --variant project    # project icon
uv run python scripts/amiga.py run examples/workbench-icon --variant select     # two images
uv run python scripts/amiga.py run examples/workbench-icon --variant handmade   # host-tool bytes
```

```sh
uv run python scripts/amiga.py run examples/workbench-icon --variant from-picture --target a1200
uv run python scripts/amiga.py run examples/workbench-icon --variant wb13      # Kickstart 1.3
```

The `wb13` variants need icon.library from the owner's Workbench 1.3 disk.
Install it once:

```sh
uv run python scripts/setup.py --system-file wb13-icon-library
```

The screen is grey with a crate at the top left. The `select` variant shows
a second crate with white and blue swapped. The screen uses the default
colours of Kickstart 3.1, not the Workbench colours.

```sh
uv run python scripts/amiga.py check examples/workbench-icon
uv run python scripts/amiga.py check examples/workbench-icon --variant project
uv run python scripts/amiga.py check examples/workbench-icon --variant select
uv run python scripts/amiga.py check examples/workbench-icon --variant handmade
uv run python scripts/amiga.py check examples/workbench-icon --variant from-picture
uv run python scripts/amiga.py check examples/workbench-icon --variant wb13
uv run python scripts/amiga.py check examples/workbench-icon --variant wb13-from-picture
```

`check` compares these memory regions with the model in
[expected.py](expected.py):

- `diskobject`: the program's own `DiskObject`.
- `file`: every byte of the `.info` file. The order of the parts and the
  encoding of the texts come from the guide. The pointer fields hold the
  addresses of the program's structures, so the model uses `data`. In the
  `handmade` and `from-picture` files they are 1.
- `result`: the fields that `GetDiskObject` returned, the plane data of
  each image, and `ON` from `FindToolType`. Its last two longs are 1 when
  dos.library and intuition.library opened.
- `drawn_plane0` and `drawn_plane1`: the 18 screen rows after `DrawImage`.
- On `a500`, the main build shows no icon in every region: icon.library did
  not open, and the program continued. The `wb13` variants give the same
  results as the `a1200` builds.

These failure controls must fail:

- `no-magic` leaves `do_Magic` and `do_Version` 0. The file has 0 where the
  magic is, and `GetDiskObject` refuses it: `result` and the drawn planes
  are wrong.
- `moved` draws the image 1 pixel to the right. The drawn planes are wrong.
- `wrong-picture` makes the icon from `crate-selected.png`. The file, the
  result and the drawn planes are wrong.
- `wb13-no-magic` is `no-magic` with the Workbench 1.3 icon.library.

```sh
uv run python scripts/amiga.py check examples/workbench-icon --variant no-magic
uv run python scripts/amiga.py check examples/workbench-icon --variant moved
uv run python scripts/amiga.py check examples/workbench-icon --variant wrong-picture
uv run python scripts/amiga.py check examples/workbench-icon --variant wb13-no-magic
```

The check proves what icon.library writes and reads, and what `DrawImage`
puts in the bitplanes, in Amiberry 8.5.0. It covers Kickstart 3.1, and
Kickstart 1.3 with icon.library 34.2. It does not show the icon in a
Workbench window.
The screen picture is not compared. No person looked at it.

## Sources

The ADCD 2.1 pages, read on 2026-12-05 at
`https://web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
"RKM" is `Libraries_Manual_guide` (resource `amiga-rkm-libraries`). "I&A"
is `Includes_and_Autodocs_2._guide` (resource `amiga-autodocs-2`).

- RKM `node0238`: the `.info` file and the four main icon types.
- RKM `node0241`: the `DiskObject` fields, `do_DefaultTool`,
  `NO_ICON_POSITION` and the 4096-byte default stack.
- RKM `node0242`: the `Gadget` and `Image` of an icon: `GADGIMAGE`, the
  highlight modes, depth 2, `PlanePick` 3, `PlaneOnOff` 0.
- RKM `node0243` and `node0244`: the icon.library functions and tool types.
- RKM `node01BA`: image data must be in chip memory.
- I&A `node0138` (`workbench/workbench.i`): the structures and constants.
  `node00D8` (`intuition/intuition.i`): `Gadget`, `Image` and the flags.
  `node00E1`, `node00BC`: the `Screen` and `ViewPort`, so `sc_RastPort` is
  at 84.
- I&A autodocs: `node018A` `GetDiskObject`, `node018E` `PutDiskObject`,
  `node0187` `FreeDiskObject`, `node0186` `FindToolType`. FD files:
  `node056E` icon, `node0584` dos, `node0577` intuition, `node0586` exec.
- Dirk Stöcker, "Amiga Icon Formats", 17 February 2002 (resource
  `stoecker-icon-formats`): the order of the parts in the file and the
  text encoding.

These facts come from the check, not from a source:

- `PutDiskObject` writes `do_Magic` and `do_Version` as the program set
  them, and writes each pointer as an address. RKM `node0241` says that
  it supplies the magic. The `no-magic` and `wb13-no-magic` controls show
  that it does not, with Kickstart 3.1 and with icon.library 34.2.
- `GetDiskObject` accepts 1 in each pointer field (`handmade`,
  `from-picture`, `wb13-from-picture`).
- Kickstart 1.3 has no icon.library in ROM (`a500`). In the same run,
  dos.library and intuition.library open.
