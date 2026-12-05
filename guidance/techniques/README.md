# Techniques for games and demos

Start with the effect that you want. Each guide explains a practical approach,
credits its sources and states what has been tested. Read one guide at a
time. Each guide ends with its sources and open questions.

| I want to… | Read | Current evidence |
| --- | --- | --- |
| Move objects over scenery | [Blitter objects](blitter-objects.md) | The [blitter-objects](../../examples/blitter-objects/README.md) check on `a500` in Amiberry. The program owns the blitter through graphics.library (V34 measured) and double-buffers with two Copper lists. Both bitmaps, both Copper lists and `COP1LC` match the model. The audit shows that the shown bitmap does not change during drawing. Variants: single buffer, separate planes. The controls `no-restore`, `wrong-minterm`, `wrong-saves`, `draw-shown`, `racy-line`, `zero-wait` and `own-twice` must fail. Frame times are measured. Physical hardware, ECS and AGA are not tested. |
| Show a pointer, cursor or units without drawing them | [Hardware sprites](hardware-sprites.md) | The [hardware-sprites](../../examples/hardware-sprites/README.md) check on `a500` in Amiberry: position, colour, data word order, reuse, an attached pair and priority over four planes. Ten controls must fail, among them `word-order`, `pf1-only` and `zero-hidden`. PF2P alone sets a single playfield, as the manual says. DMA cost is measured. The [ring-scroll](../../examples/ring-scroll/README.md) `sprites` variant checks `DDFSTRT` `$30`: sprites 0–5 correct, 6 wrong, 7 absent. Physical hardware, ECS and AGA are not tested. |
| Scroll a large tile world smoothly, with a fixed HUD | [Smooth scrolling](smooth-scrolling.md) | The [ring-scroll](../../examples/ring-scroll/README.md) check on `a500` in Amiberry: the final picture of a 340-picture path in both buffers and near the far corner, the delay, the ring wrap, the HUD split and blitter objects in world positions. The controls `wrong-dir`, `pf1-only`, `no-wrap`, `hud-scroll`, `hud-delay`, `shared-state`, `no-right-edge` and the three `cargo-*` controls must fail. Sprites 0–5 survive `DDFSTRT` `$30`; 6 and 7 do not. Edge costs are measured. Copper slot timing, PAL and physical hardware are not tested. |
| Keep the game at real time when pictures are slow | [Real-time simulation](real-time-simulation.md) | The [real-time-simulation](../../examples/real-time-simulation/README.md) check on `a500` in Amiberry: the step follows real frames while pictures are slow, no hold-off loses a vertical blank, and no snapshot is torn. The controls `main-step`, `no-server` and `slow-unprotected` must fail. Costs are measured. The Salvage Line `real-time` check covers holding the state for each picture. The input ring is untested. Physical hardware is not tested. |
| Read the keyboard while the game holds `Forbid` | [Keyboard input](keyboard-input.md) | The [keyboard-matrix](../../examples/keyboard-matrix/README.md) check on `a500` in Amiberry. Each `KBD_READMATRIX` poll completes at once with no task switch, and the decoder matches the model. An input.device handler gets 0 calls under `Forbid` (`input-handler`). The controls `badlen`, `wrongbit`, `permit` and `input-handler-permit` must fail. The owner tested real keys by hand (`bands`, host keyboard). Physical hardware is not tested. |
| Give a program, a saved file or a drawer its Workbench icon | [Workbench icons](workbench-icons.md) | The [workbench-icon](../../examples/workbench-icon/README.md) check in Amiberry on `a1200` (Kickstart 3.1) and on `a500` (Kickstart 1.3 with icon.library 34.2 in `LIBS:`): every byte that `PutDiskObject` writes, the fields that `GetDiskObject` reads, the tool type value and the drawn image. `scripts/icon.py` makes the icon from a picture (`from-picture`). The controls `no-magic`, `wb13-no-magic`, `moved` and `wrong-picture` must fail. Drawer icons, Kickstart 3.2 and a Workbench window are not tested. |

When no guide covers the work, use the
[reference lookup](../starter/references.md) procedure for each
hardware-dependent fact, and say that no guide covers the work.

## How guides get here

A guide comes from real work, not from a plan to write guides. There are two
ways:

- **A lab.** A BUILD problem has no answer in the guides. The owner agrees to
  a lab. The lab finds an answer and codifies it as a guide, an example or a
  tool ability. Read [the lab procedure](../starter/lab.md).
- **BUILD work.** A project uses a technique that is sourced and checked, and
  the next project could use it again. Write the guide from the sources and
  the check, not from the project's code alone.

Write each guide to the [guide contract](../AGENTS.md#guide-contract). Then
add one row to the table above:

- **I want to…** names the effect in the owner's words, such as "Move objects
  over scenery".
- **Read** links to the guide.
- **Current evidence** names the example and the targets that its check
  covers, the controls that must fail, and what remains untested.

## Read the evidence correctly

**Published explanation** means that we examined the cited passage. It does
not mean that we ran its program, or that we know who invented the idea.
**Our adaptation** means that the starter's authors derived the advice or
procedure. **Measured result** means that a linked example or check measured
a stated outcome. A proposal stays untested until a check supplies that
evidence.

Citations are beside the claims that they support. PDF page numbers are
one-based positions in the source file. Printed page numbers appear
separately when known. Resource IDs resolve to locations and checksums in
`resources.json`.

These guides explain techniques in our own words. They do not redistribute
books, magazine listings, music or art. The availability of a file in an
archive grants no licence to reuse its code or assets.

## Before you write a game

Read the selected guide. Then read its cited hardware passages for your
target. Record the machine choices in the project contract, as
[development practice](../starter/development.md#establish-the-contract)
describes. Keep unresolved details visible. Do not fill gaps from model
memory.

Treat each of these as separate evidence:

- an assembled program
- emulator execution
- visible output
- audible output
- physical-machine behaviour

BASIC articles can explain useful ideas. Their firmware calls, storage
formats and performance do not transfer to assembly language.
