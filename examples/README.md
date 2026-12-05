# Examples

Each example shows one practice on the Amiga. Examples are how to set up a
screen, read the controls or play sound while a game draws. An agent reads an example
to decide what to do in a project.

An example can have code that builds up a context, and that context is not
part of the example. After the context comes the marked code of the one
practice that the example is about.

An example is not always the best way. It shows one technique, and a starting
point when you do not know what else to do. Treat the examples as building
blocks to study, not as code to copy as it is.

## Run one

Open a terminal in the starter folder. Run an example with this command,
then close the emulator window to stop it:

```sh
uv run python scripts/amiga.py run examples/<name>
```

Each example README gives the commands for that example.

## Catalogue

| Task | Example | Targets | Scope |
| --- | --- | --- | --- |
| Put a known picture on the screen | [first-screen](first-screen/README.md) | `a500`, `a1200` | A copper list sets the background on three bands of lines. No bitplanes. |
| Move objects over a background | [blitter-objects](blitter-objects/README.md) | `a500` | Owns the blitter, then saves, draws and restores 20 masked objects in a hidden bitmap. Two Copper lists switch at the frame wrap, so there is no flicker. Variants: single buffer, separate planes. |
| Show hardware sprites over a playfield | [hardware-sprites](hardware-sprites/README.md) | `a500` | Sprites over four planes: position, colour pairs, reuse down the screen, an attached 15-colour pair, null sprites and `BPLCON2` priority. No movement or input. |
| Scroll a large tile world in eight directions | [ring-scroll](ring-scroll/README.md) | `a500` | A ring bitmap, linear in x and circular in y, for each of two buffers. `BPLCON1` fine scroll, a Copper reload at the wrap line and a fixed HUD split. Only new tiles are drawn. Variants: `cargo` (blitter objects in world positions), `sprites` (which sprites survive `DDFSTRT` `$30`). No input. |
| Keep the simulation at real time | [real-time-simulation](real-time-simulation/README.md) | `a500` | A vertical blank server counts frames and causes a software interrupt that runs the step. Each picture copies a consistent snapshot. Pictures of about 2.4 frames keep 120 steps in 600 frames. No input. |
| Read held keys and key presses | [keyboard-matrix](keyboard-matrix/README.md) | `a500` | Under `Forbid`, with a VERTB server running, the main loop polls keyboard.device `KBD_READMATRIX` once a frame. It decodes a held-key bitmap (WASD) and a queue of new presses (1–6, R). Variants: `bands` (colour bands for a person), `input-handler` (comparison). |
| Give a program or a saved file a Workbench icon | [workbench-icon](workbench-icon/README.md) | `a1200`, `a500` | Builds a `DiskObject`, writes the `.info` file with `PutDiskObject`, reads it with `GetDiskObject` and `FindToolType`, and draws the image with `DrawImage`. Variants: `project`, `select`, `handmade`, `from-picture` (`build` makes the icon from a picture), `wb13` (icon.library 34.2 from the owner's Workbench 1.3 disk). The main build on `a500` has no icon.library and continues with no icon. No Workbench window. |

A result on one emulator configuration does not establish another model or
physical hardware. Each example names its own targets and the procedure that
reproduces its result. Read the [technique guides](../guidance/techniques/README.md)
to understand the design and its sources before you adapt a program.

## Checks

`scripts/amiga.py` builds, runs and checks every example. Run it with `--help` to see
its commands. The `expected.py` model and `scripts/amiga.py check` are the test of an
example. The root pytest suite runs the real check of each example and its
negative controls.

To write or change an example, read [the rules for examples](AGENTS.md).
