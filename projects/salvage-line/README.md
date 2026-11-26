# Salvage Line

Recover materials from discarded consumer goods. Build robots to run a
salvage yard. Use that yard to supply the machines that fabricate synthetic
humans. Beyond the fence, an alien species threatens what remains of
humanity.

The owner asked for the first graphics and interface for a cyberpunk
automation game. The first screen shows one production line.

The owner wants more materials and a progression from small robots to
androids. The [production design](production.md) describes that progression.

## Open the graphics

- [Yard concept](art/yard-concept.png) shows the stockpile and production line.
- [Sprite concept](art/sprite-concept.png) shows eight separate asset designs.
- [Amiga screen art](art/yard-ocs.png) shows the layout at game resolution.
- [Image prompts](art/prompts.txt) record how the two concepts were made.

The stockpile feeds the extractor. A belt carries scrap to the sorter.
Two belts carry copper coils and lithium cartridges to the fabrication pod.
These two belts illustrate part of the supply chain.
Use the stock counters to see what the base has. Use the sorter panel to
see what it consumes, what it produces, and whether it runs.

Use machine silhouettes and resource shapes to make each item easy to
identify. Use arrows for belt direction. Pair status colours with text.
The quantities and machine states are sample values for the screen study.

After you edit the Amiga screen art, run this command to pack the bitmap.

```sh
uv run python projects/salvage-line/pack_art.py
```

## Run the screen

Run this command from the starter folder.

```sh
uv run python scripts/amiga.py run projects/salvage-line
```

Close the emulator window to stop. The screen is static.

## Contract

- Model: Amiga 500 (starter default).
- Amiberry model: `A500` (starter default).
- Chipset: OCS (starter default).
- CPU: 68000 at the stock NTSC clock (starter default).
- Memory: 512 KiB chip RAM, 512 KiB slow RAM, and no fast RAM (starter default).
- Video: NTSC (starter default). Screen art uses 320 × 200 pixels and up to
  32 colours (agent choice).
- Firmware: Kickstart 1.3, `local/roms/kick13.rom` (starter default).
- Controls: none in this screen study (agent choice).
- Loader: OFS boot disk. Its startup sequence runs the screen program
  (starter default).
- Checkpoint: 1, after display setup (agent choice).

## Check the screen

```sh
uv run python scripts/amiga.py check projects/salvage-line
uv run python scripts/amiga.py check projects/salvage-line --variant planes-off
```

The normal check looks at the display registers and samples of the bitmap
in chip RAM. The control disables bitplane DMA. It must fail the register
check even when the bitmap data is correct.

## Display sources

Commodore-Amiga's *Amiga Hardware Reference Manual*, third edition, 1991,
describes the display window, Copper list and DMA. Read on 2026-11-26.

- Chapter 3 defines the [basic playfield][playfield]. Its
  [NTSC program][display] gives the 320 × 200 window and fetch limits.
- Chapter 2 describes how the [Copper reloads bitplane pointers][copper].
- Chapter 7 gives the [DMA controls][dma]. Appendix B lists the
  [register addresses][registers].

[playfield]: https://web.archive.org/web/20260218121126/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0077.html
[display]: https://web.archive.org/web/20250805080752/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node02CC.html
[copper]: https://web.archive.org/web/20260114012113/https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0053.html
[dma]: https://web.archive.org/web/20260716164723/http://www.amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0170.html
[registers]: https://web.archive.org/web/20261005181048/http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node0060.html
