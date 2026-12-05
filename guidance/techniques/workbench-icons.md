# Workbench icons

Read this guide when a program, a saved file, a drawer or a disk needs its
own Workbench icon. It explains the `.info` file and the icon types. It
gives the differences between Kickstart 1.3 and 2.x/3.x, and tells how a
program reads and writes icons with icon.library. It also explains how to make the bytes of a
`.info` file from a four-colour picture drawn on another computer.

## Targets and limits

- Measured: `a1200` (Kickstart 3.1, icon.library in ROM) and `a500`
  (Kickstart 1.3, with icon.library 34.2 of Workbench 1.3 in `LIBS:`) in
  Amiberry 8.5.0. No physical Amiga was tested.
  Kickstart 3.2 was not tested.
- The check shows what icon.library writes and reads, and what `DrawImage`
  puts in the bitplanes. The starter's disk has no Workbench, so no check
  shows an icon in a Workbench window. No person looked at one.
- On Kickstart 1.3, icon.library is not in ROM. The boot disk must hold
  `libs/icon.library`. Read [Kickstart 1.3 and 2.x/3.x](#kickstart-13-and-2x3x).
- The OS 3.5 colour icons and NewIcons are out of scope. The
  [Stöcker description](#sources) explains both.

The example [workbench-icon](../../examples/workbench-icon/README.md)
shows the method. Its README lists every command.

## The sourced facts

The ADCD 2.1 pages, read on 2026-12-05 at
`https://web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
"RKM" is `Libraries_Manual_guide` (resource `amiga-rkm-libraries`). "I&A"
is `Includes_and_Autodocs_2._guide` (resource `amiga-autodocs-2`, the 2.04
includes). "Stöcker" is Dirk Stöcker, "Amiga Icon Formats", 17 February
2002 (resource `stoecker-icon-formats`), the description of one author.

### Where the icon is

- The icon of an object is a file in the same directory. Its name is the
  name of the object with `.info` added: `myapp` has `myapp.info` (RKM
  `node0238`).
- The icon of a drawer is beside the drawer, not in it. The icon of a disk
  is `disk.info` in the root directory (RKM `node0238`).

### The icon types

| `do_Type` | Name | Object | Needs `DrawerData` |
| --- | --- | --- | --- |
| 1 | `WBDISK` | The root of a disk | Yes |
| 2 | `WBDRAWER` | A directory | Yes |
| 3 | `WBTOOL` | A program | No |
| 4 | `WBPROJECT` | A data file. `do_DefaultTool` names its program | No |
| 5 | `WBGARBAGE` | The Trashcan directory | Yes |
| 6 | `WBDEVICE` | Not in a file (Stöcker) | — |
| 7 | `WBKICK` | A Kickstart disk | — |
| 8 | `WBAPPICON` | Not in a file. New in Release 2 | — |

The values come from `workbench/workbench.i` (I&A `node0138`). The
meanings and the `DrawerData` rule come from RKM `node0241`.

### The DiskObject

The `.info` file starts with a `DiskObject` of 78 bytes (I&A `node0138`,
`node00D8`). All values are big-endian.

| Offset | Size | Field | Value for an icon |
| --- | --- | --- | --- |
| 0 | 2 | `do_Magic` | `WB_DISKMAGIC`, `$E310` |
| 2 | 2 | `do_Version` | `WB_DISKVERSION`, 1 |
| 4 | 44 | `do_Gadget` | An Intuition `Gadget`. Read the next table |
| 48 | 1 | `do_Type` | 1 to 8 |
| 49 | 1 | `do_PAD_BYTE` | 0 |
| 50 | 4 | `do_DefaultTool` | Not 0 when a default tool text follows |
| 54 | 4 | `do_ToolTypes` | Not 0 when tool types follow |
| 58 | 4 | `do_CurrentX` | Position in the drawer, or `NO_ICON_POSITION` (`$80000000`) |
| 62 | 4 | `do_CurrentY` | The same |
| 66 | 4 | `do_DrawerData` | Not 0 when a `DrawerData` follows |
| 70 | 4 | `do_ToolWindow` | 0. Reserved (RKM `node0241`) |
| 74 | 4 | `do_StackSize` | Stack for a tool, in bytes. With 0, Workbench uses 4096 (RKM `node0241`) |

The `Gadget` holds the picture (RKM `node0242`, I&A `node00D8`):

| Offset in the file | Field | Value |
| --- | --- | --- |
| 4 | `gg_NextGadget` | 0 |
| 8, 10 | `gg_LeftEdge`, `gg_TopEdge` | 0 |
| 12, 14 | `gg_Width`, `gg_Height` | The area that selects the icon. Usually the image height + 1 |
| 16 | `gg_Flags` | `GADGIMAGE` (4) + a highlight mode |
| 18 | `gg_Activation` | `RELVERIFY` + `GADGIMMEDIATE` (3) |
| 20 | `gg_GadgetType` | `BOOLGADGET` (1) |
| 22 | `gg_GadgetRender` | Not 0: the first image follows |
| 26 | `gg_SelectRender` | Not 0 only with `GADGHIMAGE`: a second image follows |
| 30 to 43 | Text, exclude, special, ID | 0 |
| 44 | `gg_UserData` | Low byte: 0 for a 1.x icon, 1 (`WB_DISKREVISION`) for 2.x |

There are three highlight modes (RKM `node0242`, I&A `node0138`):

- `GADGHCOMP` (0): Workbench inverts the colours.
- `GADGHIMAGE` (2): Workbench shows the second image.
- `GADGBACKFILL` (1): as `GADGHCOMP`, but colour 0 outside the picture
  stays colour 0.

The meaning of `gg_UserData` comes from `workbench.i` and Stöcker.

### The order of the parts

After the `DiskObject`, the file holds these parts, in this order
(Stöcker). Each part is present only when its field is not 0:

1. `DrawerData`, 56 bytes: a `NewWindow` (48 bytes) and the scroll
   position `dd_CurrentX`, `dd_CurrentY` (I&A `node0138`).
2. The first `Image` (20 bytes) and its plane data.
3. The second `Image` and its plane data.
4. The default tool text.
5. The tool types.
6. The tool window text. Workbench never used it.
7. For a drawer with `gg_UserData` 1: `dd_Flags` (4 bytes) and
   `dd_ViewModes` (2 bytes). In `workbench.i` they extend `DrawerData` to
   62 bytes (`DRAWERDATAFILESIZE`).

A text is a long with its length, the NUL included, then the text, then
the NUL: `SOUND=ON` is `00000009`, then 9 bytes. The tool types start with
a long that is (count + 1) x 4, then each text (Stöcker). On disk, a
pointer field only tells whether its part follows (Stöcker).

### The image

An `Image` is 20 bytes (I&A `node00D8`). It holds left, top, width,
height and depth (words), the data pointer (long), `PlanePick` and
`PlaneOnOff` (bytes) and the next image (long). For an icon, the depth is 2, `PlanePick` is
3, `PlaneOnOff` is 0 and the next image is 0 (RKM `node0242`).

The plane data follows the `Image`: all rows of plane 0, then all rows of
plane 1. Each row is rounded up to whole 16-bit words (Stöcker). The size
is ((width + 15) / 16) x 2 x height x depth bytes. A 40 x 18 image has 3
words a row and 216 bytes.

Plane 0 holds bit 0 of each pen number, and
plane 1 holds bit 1. The pens are 0 to 3 of the Workbench screen. The
colours of those pens depend on the version and on the owner's settings.

### Tool types

Each tool type is a text of the form `NAME=value|value`, at most 128 bytes
(RKM `node0244`). `FindToolType(array, "NAME")` returns a pointer to the
text after `=`, or 0 (I&A `node0186`). Workbench reads `TOOLPRI`,
`STARTPRI` and `DONOTWAIT` itself. Do not use them for other things (RKM
`node0244`).

## Read and write an icon in a program

1. Open `icon.library`, version 33. It can fail: continue with no icon.
2. Build a `DiskObject` with `do_Magic` `$E310` and `do_Version` 1. Put the
   plane data in chip RAM. Image data must be in chip memory (RKM
   `node01BA`).
3. Call `PutDiskObject(name, diskobject)`. It writes `name.info`. If it
   returns 0, `IoErr()` gives the reason (I&A `node018E`).
4. Call `GetDiskObject(name)` to read an icon. It returns a `DiskObject` or
   0 (I&A `node018A`). Read its fields. Do not change its pointers.
5. Call `FreeDiskObject` for each result of `GetDiskObject`, and for
   nothing else (I&A `node0187`).

To copy an icon, use `GetDiskObject` and `PutDiskObject`, not a file copy
(I&A `node018E`).

| Function | Offset (LVO) | Registers |
| --- | --- | --- |
| `GetDiskObject` | −78 | name in a0, result in d0 |
| `PutDiskObject` | −84 | name in a0, `DiskObject` in a1, result in d0 |
| `FreeDiskObject` | −90 | `DiskObject` in a0 |
| `FindToolType` | −96 | array in a0, name in a1, result in d0 |

The offsets come from `icon_lib.fd` (I&A `node056E`).

## Kickstart 1.3 and 2.x/3.x

| Item | 1.3 | 2.x and 3.x | Evidence |
| --- | --- | --- | --- |
| icon.library | Not in ROM. Workbench 1.3 loads it from `LIBS:` | In ROM | Measured (`a500`, `a1200`). Nico Bendlin reports the same |
| The bytes of a tool or project icon | The same | The same | Measured: icon.library 34.2 and the 3.1 ROM write and read the same file |
| `GetDiskObjectNew`, `DeleteDiskObject`, `Get`/`PutDefDiskObject` | No | V36 and V37 | RKM `node0243` |
| `PutDiskObject` tells Workbench about the new icon | No | Yes, from V2.0 | I&A `node018E` |
| `gg_UserData` revision and `DrawerData` flags | 0, 56 bytes | 1, 62 bytes | I&A `node0138`, Stöcker |
| `WBAPPICON` | No | Yes | RKM `node0241` |

The file layout is the same for 1.x and 2.x icons (Stöcker). A tool or
project icon with `gg_UserData` 0 and no `DrawerData` has no part that
changed.

To use icon.library on Kickstart 1.3, put `libs/icon.library` on the boot
disk. At boot, `LIBS:` is the `libs` drawer of the boot disk: the `wb13`
variants of the example open the library from there. The starter copies the
library from the owner's Workbench 1.3 disk. Read
[system files](../starter/toolchain.md#system-files-from-the-owners-workbench-disks).

## Make an icon from a picture

This procedure is our adaptation. `scripts/icon.py` does it, and `build`
runs it for each icon table of `amiga.toml` (read
[project settings](../starter/toolchain.md#project-settings)). The
`from-picture` variants of the example check its output with icon.library
on both targets.

1. Draw the picture with 4 colours. Number the colours 0 to 3 in the order
   of the Workbench pens. Colour 0 is the background.
2. Write the `DiskObject` from the table above. Use the picture size for
   the image, and the height + 1 for the gadget. Write 1 in each pointer
   field whose part follows, and 0 in the others.
3. Write the `Image` and the plane data: plane 0 then plane 1, each row
   rounded up to 16 bits.
4. Write the texts and the tool types in the order above.
5. Put the file beside the program, with the name of the program and
   `.info` added.

`icon.py` makes tool and project icons. A drawer or disk icon needs a
`DrawerData`, which it does not write.

## Measured results

The [workbench-icon](../../examples/workbench-icon/README.md) check, in
Amiberry 8.5.0:

- On `a1200` (Kickstart 3.1), `PutDiskObject` writes the file in the order
  above. It writes `do_Magic` and `do_Version` as the program set them,
  and each pointer as the address of the program's structure. RKM
  `node0241` says that `PutDiskObject` puts the magic in the structure.
  The `no-magic` control shows that it does not: the file starts with 0,
  and `GetDiskObject` refuses it. The code sets the magic.
- `GetDiskObject` reads the file. It accepts 1 in each pointer field
  (`handmade`). The image comes back with depth 2, `PlanePick` 3 and
  `PlaneOnOff` 0, and with the same plane data.
- `FindToolType(tooltypes, "SOUND")` returns `ON`.
- `DrawImage` puts the picture at the given position in a two-plane
  bitmap. The `moved` control shows that the check finds a 1-pixel error.
- On `a500` (Kickstart 1.3), `OpenLibrary("icon.library", 33)` fails on a
  disk with no `LIBS:`. dos.library and intuition.library open in the same
  run.
- With icon.library 34.2 in `libs/` (`wb13`), every result agrees with the
  model of the `a1200` build. `PutDiskObject` of 34.2 also writes the magic
  as the program set it (`wb13-no-magic`).
- `GetDiskObject` reads the icon that `icon.py` made from a picture, on
  both targets (`from-picture`, `wb13-from-picture`). The `wrong-picture`
  control fails.

## Open questions

- How does Workbench show the icon, with its name and highlight? Only a
  person at a Workbench screen can see it.
- RKM `node0244` says that the case of a tool type name is significant.
  The `FindToolType` autodoc (I&A `node0186`) shows "filetype" that finds
  "FILETYPE". Not measured. Use the case of the icon.
- Drawer and disk icons (`DrawerData`) and Kickstart 3.2 are not measured.
- Only icon.library 34.2 of Workbench 1.3 is measured.

## Sources

- Commodore-Amiga, *Amiga ROM Kernel Reference Manual: Libraries*, ADCD
  2.1 `Libraries_Manual_guide`, `node0238` to `node0244` (resource
  `amiga-rkm-libraries`).
- Commodore-Amiga, *Includes and Autodocs 2.0*, ADCD 2.1
  `Includes_and_Autodocs_2._guide`: `node0138` (`workbench.i`), `node00D8`
  (`intuition.i`), `node0186` to `node018E` (icon.library autodocs),
  `node056E` (`icon_lib.fd`) (resource `amiga-autodocs-2`).
- Dirk Stöcker, "Amiga Icon Formats", 17 February 2002, at
  <http://www.evillabs.net/index.php/Amiga_Icon_Formats> (page edited
  2011-11-06), read 2026-12-05,
  [Wayback copy](http://web.archive.org/web/20240411120617/http://www.evillabs.net/index.php/Amiga_Icon_Formats)
  (resource `stoecker-icon-formats`). One author's description of the file.
- Nico Bendlin, BootWB1x readme, Aminet `disk/misc/BootWB1x`, read
  2026-12-05, <https://aminet.net/disk/misc/BootWB1x.readme>,
  [Wayback copy](http://web.archive.org/web/20260317153031/http://aminet.net/package/disk/misc/BootWB1x).
  The report of one person: 1.x ROMs need `libs/icon.library` from disk,
  and 2.0 and later ROMs include it.
