# Run the simulation at real time from the vertical blank

This example shows how to run a game simulation at a fixed real-time rate,
while the main loop draws pictures as fast as it can. A vertical blank
(VERTB) interrupt server counts the frames. Every 5 frames it causes a
software interrupt, and the software interrupt runs one step of the
simulation. The main loop copies a consistent snapshot of the state, then
draws a picture from the snapshot. A slow picture does not slow the
simulation.

The simulation is a toy production line: a belt of 16 cells. The "render"
is a busy loop of about 2.5 frames for each picture. It draws nothing. The
program keeps the operating system's interrupts on, and calls `Forbid`.

The example does not show the drawing, double buffering, input, sound or a
real game step. For double buffering, the race-free beam read and the
frame-wrap wait, read the
[blitter objects guide](../../guidance/techniques/blitter-objects.md). It
runs on the `a500` target (OCS, Kickstart 1.3).

## How to choose

Choose where the step runs, and how the picture gets a consistent copy.

| Option | Variant | Where the step runs | Snapshot protection | What it holds off | Measured |
| --- | --- | --- | --- | --- | --- |
| Software interrupt, retry copy (default) | (main build) | Software interrupt, below all hardware interrupts | Read the frame counter, copy, copy again if it changed | Nothing | 120 steps in 600 frames; 0 to 2 copies done again in about 250 pictures |
| Step in the server | `step-in-server` | VERTB server, CPU level 3 | Retry copy | Levels 1 to 3 while the step runs | 120 steps in 600 frames |
| Disable copy | `disable` | Software interrupt | `Disable` and `Enable` around the copy | All interrupts while the copy runs | 0 torn |
| VERTB-only hold-off | `intena` | Software interrupt | Clear and set the VERTB bit in `INTENA` | VERTB only | 0 torn |
| Step for each picture (control) | `main-step` | Main loop, once for each 5 pictures | — | — | 50 steps in 600 frames: it falls behind |

The measured values are on the `a500` target in Amiberry 8.5.0. Read
[See and check it](#see-and-check-it) to measure them again.

Use the default for most games. A step that takes many lines must not run at
level 3: the RKM tells you to move long work to a software interrupt
(`node0304`). A step of Salvage Line takes about 53 lines. Read
[the guide](../../guidance/techniques/real-time-simulation.md#measured-results).

Use the retry copy for a large snapshot. `Disable` must not hold off
interrupts for more than about 250 microseconds (`node034A`). That is about
3.9 lines, at about 63.5 microseconds for each line (the calculation in the
[blitter objects guide](../../guidance/techniques/blitter-objects.md#measured-cost)).
A snapshot of 24 bytes takes less than 2 lines.

Other ways:

- **Two copies of the state.** The step writes the copy that the picture
  does not read, then swaps. This example does not show it.
- **A task that waits for a signal.** The server calls `Signal` (`node0308`
  allows it). Under `Forbid`, no other task runs until the main loop waits
  (`node02C2`), so this needs a main loop that waits. This example does not
  show it.

## Where the example is

The example is the six marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 6`: `vb_node` and `step_node`, two `Interrupt`
   structures. `ln_Type` is `NT_INTERRUPT` (2) at offset 8, `ln_Pri` is 0
   at offset 9, `ln_Name` is at offset 10, `is_Data` at 14 and `is_Code` at 18.
2. `; >>> EXAMPLE 2 of 6`: start the clock. `AddIntServer` with d0 = 5
   (`INTB_VERTB`) and a1 = `vb_node`, then set `running`.
3. `; >>> EXAMPLE 3 of 6`: `vb_server`. It counts `frames`. Every
   `STEP_FRAMES` frames it calls `Cause` with a1 = `step_node`. It ends with
   `moveq #0,d0` and `rts`, so Z is set.
4. `; >>> EXAMPLE 4 of 6`: `step_soft`, the software interrupt. It keeps
   D2–D7 and A2–A6, and calls the step.
5. `; >>> EXAMPLE 5 of 6`: `snapshot`. It copies `state` to `snap` and
   copies again if `frames` changed. The `disable` and `intena` variants
   put a hold-off around the copy instead.
6. `; >>> EXAMPLE 6 of 6`: stop the clock. Clear `running`, then
   `RemIntServer` with the same number and node. Do this before the
   checkpoint, so that memory does not change after it.

| Exec function | Offset (LVO) | Registers |
| --- | --- | --- |
| `Disable` | −120 | — |
| `Enable` | −126 | — |
| `Forbid` | −132 | — |
| `AddIntServer` | −168 | number in d0, node in a1 |
| `RemIntServer` | −174 | number in d0, node in a1 |
| `Cause` | −180 | node in a1 |

| Register in the server | Rule |
| --- | --- |
| D0, D1, A0, A6 | Scratch |
| A1 | `is_Data` of the node (scratch) |
| A5 | The address of the server (scratch) |
| All others | Keep them |
| Z flag at `rts` | Set, so that Exec calls the next server |

Below priority 10, A0 need not hold `$DFF000` at the exit. In a software
interrupt, keep A6.

The code under `; --- CONTEXT` is the toy line (`sim_step`), the slow render,
the frame-wrap count, the torn-picture count and the checkpoint. The start
at line 100, the wrap count, `check_snapshot`, `retries`, `pictures` and
the `COST` code are only for the check or the measurement.

## See and check it

Open a terminal in the starter folder. Use `snapshot` and read the files
in `build/real-time-simulation[-<variant>]/a500/`. Nothing shows on the
screen, so `run` shows nothing useful.

```sh
uv run python scripts/amiga.py snapshot examples/real-time-simulation --variant cost         # server, step and copy lines
uv run python scripts/amiga.py snapshot examples/real-time-simulation --variant cost-server  # the step in the server
uv run python scripts/amiga.py snapshot examples/real-time-simulation --variant cost-slow    # the long copy
```

`cost.bin` holds four words:

1. The latest beam line at the server's entry.
2. The lines in one server call.
3. The lines in one software interrupt.
4. The lines for one snapshot.

 The values are whole lines, so 2 means less than 3.

| Variant | Entry line | Server | Software interrupt | Snapshot | Copies done again |
| --- | --- | --- | --- | --- | --- |
| `cost` | 11 | 2 | 2 | 2 | 2 to 3 of 251 |
| `cost-server` | 11 | 3 | — | 2 | 1 of 252 |
| `cost-slow` | 11 | 2 | 2 | 62 | 89 to 92 of 221 |

```sh
uv run python scripts/amiga.py check examples/real-time-simulation
uv run python scripts/amiga.py check examples/real-time-simulation --variant step-in-server
uv run python scripts/amiga.py check examples/real-time-simulation --variant disable
uv run python scripts/amiga.py check examples/real-time-simulation --variant intena
uv run python scripts/amiga.py check examples/real-time-simulation --variant slow-retry
uv run python scripts/amiga.py check examples/real-time-simulation --variant slow-disable
uv run python scripts/amiga.py check examples/real-time-simulation --variant slow-intena
```

`check` compares these results with the model in
[expected.py](expected.py):

- `frames`, the frames that the server counted, and `wraps`, the frame
  wraps that the main loop saw. Both must be 600. Then no hold-off lost a
  vertical blank.
- `steps` must be 120, `phase` 0, and the belt and the total must agree
  with the model after 120 steps.
- `torn` must be 0. After each copy, the main loop tests the snapshot: in a
  complete step, cell 0 holds 7 × steps + 3, and each cell is 7 more than
  the next.

The `slow-` variants make the copy 62 lines long. A step then often comes
inside the copy. This long hold-off is only for the check. It is far above
the 250 microsecond limit.

These failure controls must fail:

- `main-step` runs the step once for each 5 pictures. The pictures take
  about 2.4 frames, so it makes 50 steps, not 120.
- `no-server` does not add the server. `frames` and `steps` are 0.
- `slow-unprotected` copies for 62 lines with no protection. 8 of 231
  pictures are torn. The count depends on where the steps fall in the
  copies. Amiberry starts each run at power-on, and three runs gave 8. On
  other timing the count can change, but a long copy with no protection is
  rarely clean.

## Sources

The ADCD 2.1 pages, read on 2026-11-26 from the Wayback copies at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
The Includes and Autodocs are the 2.04 (V37) release. The target runs
Kickstart 1.3, so the check is the evidence that they apply to it.

Guide `Libraries_Manual_guide` (*Amiga ROM Kernel Reference Manual:
Libraries*, Exec Interrupts):

- `node0303`: Paula records a request in `INTREQ`, then tests `INTENA`.
  VERTB is CPU level 3 and a server chain.
- `node0304`: interrupt code must finish quickly. Move long work to a
  software interrupt or a task.
- `node0306`, `node030B`, `node030C`: server chains, priority order, the Z
  flag, A0 at priority 10 or more, the registers, and Exec clears the
  interrupt.
- `node0307`, `node02D9`: the `Interrupt` and `Node` structures.
- `node0308`: the functions that an interrupt can call.
- `node030D`: software interrupts, their five priorities, keep A6.
- `node030E`, `node02C2`, `node02C3`: `Disable`, `Enable`, `Forbid`, the
  250 microsecond limit.

Guide `Includes_and_Autodocs_2._guide`:

- Autodocs: `AddIntServer` (`node0326`), `RemIntServer` (`node0371`),
  `Cause` (`node033D`), `Disable` (`node034A`), `Enable` (`node034C`).
- Includes: `exec/interrupts.i` (`node0090`), `exec/nodes.i` (`node0095`),
  `exec/types.i` (`node009A`), `hardware/intbits.i` (`node00D1`).
- `exec_lib.fd` (`node0586`) for the offsets.

Guide `Hardware_Manual_guide` (*Amiga Hardware Reference Manual*, third
edition, resource `amiga-hardware-reference-manual`): `INTENA` (`node0036`),
set and clear (`node0166`) and VERTB at line 0 (`node0169`).

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
It does not establish them on a physical Amiga:

- The server runs once in each frame, and the step keeps real time while a
  picture takes 2.4 frames (main build). The `main-step` control fails.
- The registers, the Z flag, `Cause` and `RemIntServer` work as the V37
  documents say on Kickstart 1.3.
- A hold-off of 62 lines, by `Disable` or by the VERTB bit, delays the
  vertical blank but does not lose it (`slow-disable`, `slow-intena`).
- A long copy with no protection gives torn pictures (`slow-unprotected`).
- The costs in the table above.
