# Run the simulation at real time from the vertical blank

Read this guide when the simulation of a game must keep real time. The
pictures can take a different time to draw. Examples are a production line, a
clock or enemies that move a fixed distance each second. It explains how to
run the step from the vertical blank interrupt while the operating system
stays alive. It explains how the main loop gets a consistent copy of the
state for each picture, and how input fits.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga and no ECS or AGA target was tested.
- The program calls `Forbid` and keeps the system interrupts on. It does
  not take over the interrupt vectors.
- The sources are the 2.04 (V37) Includes and Autodocs and the RKM
  Libraries. The checks show that the parts used here work on Kickstart
  1.3 in Amiberry.

The example [real-time-simulation](../../examples/real-time-simulation/README.md)
shows the method with a toy line and a slow busy-loop render. Its check
proves that the step count follows real frames, that no hold-off loses a
vertical blank, and that no picture is torn. For the drawing, double
buffering, the race-free beam read and the frame-wrap wait, read
[move objects over scenery with the blitter](blitter-objects.md).

## The sourced facts

The facts in this section are published explanations from the ADCD 2.1
pages, read on 2026-11-26 at
`https://web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
"RKM" is guide `Libraries_Manual_guide`, "I&A" is guide
`Includes_and_Autodocs_2._guide` and "HRM" is guide `Hardware_Manual_guide`
(resource `amiga-hardware-reference-manual`).

### The interrupt node

- An `Interrupt` is a `Node`, then `is_Data` and `is_Code` (RKM `node0307`,
  I&A `node008C`, and `exec/interrupts.i`, `node0090`).
- The `Node` fields are `ln_Succ` and `ln_Pred` (pointers), `ln_Type` and
  `ln_Pri` (bytes) and `ln_Name` (a pointer) (`exec/nodes.i`, I&A
  `node0095`). `exec/types.i` (`node009A`) gives 4 bytes for a pointer and
  1 for a byte. Our calculation: `ln_Type` is at offset 8, `ln_Pri` at 9,
  `ln_Name` at 10, `is_Data` at 14, `is_Code` at 18, and the size is 22.
- `NT_INTERRUPT` is 2 (`node0095`). `ln_Pri` is −128 to +127, higher first
  (RKM `node02D9`).
- `INTB_VERTB` is 5 (`hardware/intbits.i`, I&A `node00D1`). VERTB comes at
  line 0 (HRM `node0169`).

### The server

- VERTB is CPU level 3 and a server chain: many servers share it (RKM
  `node0303`, `node0306`).
- Exec calls the servers in priority order. It calls the next one only if
  the last one returned with Z set. A VERTB server must always return with
  Z set: `moveq #0,d0`, then `rts`. A `MOVEM` does not set the flags (RKM
  `node030B`, autodoc `AddIntServer`, I&A `node0326`).
- Registers: D0, D1, A0 and A6 are scratch. A1 holds `is_Data`, and A5 holds
  the address of the server. Both are scratch too. Keep all other
  registers (RKM `node030C`, `node0326`).
- The graphics VBLANK server expects A0 = `$DFF000`. A VERTB server at
  priority 10 or more must leave that value in A0 (`node030B`, `node0326`).
- Exec clears the interrupt request of a server chain. A server must not
  clear it (`node030C`).
- `AddIntServer` takes the number in d0 and the node in a1 (`node0326`).
  `ln_Name` should name the owner. `RemIntServer` takes the same values
  (`node0371`).
- An interrupt runs in supervisor mode on the system stack. It must not
  call a function that allocates memory, waits or changes the task, for
  example `Forbid` or `Permit`. It can call `Disable`, `Enable`, `Signal`
  and `Cause` (RKM `node0308`).
- Interrupt code must finish quickly. Move long work to a software
  interrupt or to a task (RKM `node0304`).

### The software interrupt

- A software interrupt runs above all tasks and below all hardware
  interrupts. Use it to move work out of a hardware interrupt (RKM
  `node030D`, autodoc `Cause`, I&A `node033D`).
- `Cause` takes the node in a1. Set `ln_Type` to `NT_INTERRUPT`. If you call
  it from a hardware interrupt, the software interrupt runs when the last
  hardware interrupt ends. A pending software interrupt is not caused
  twice (`node030D`, `node033D`).
- The five priorities are −32, −16, 0, +16 and +32 (`node030D`).
- A software interrupt must keep A6 (`node030D`, `node033D`). The pages
  that we read give no other register rule.

### Holding off interrupts

- `Disable` stops interrupt processing until the matching `Enable`. The
  calls nest. Both keep all registers (autodocs `node034A`, `node034C`,
  RKM `node030E`).
- Do not hold off interrupts for more than about 250 microseconds
  (`node034A`, RKM `node02C3`).
- To hold off only one interrupt, write its bit to `INTENA` (`node034A`).
  `INTENA` is `$DFF09A`. A 1 in bit 15 sets the selected bits, and a 0
  clears them (HRM `node0036`, `node0166`).
- Paula records a request in `INTREQ`, then tests `INTENA` (RKM
  `node0303`). Our deduction: a request that comes during a short hold-off
  waits in `INTREQ` and runs at the end. Two requests during one hold-off
  would become one.
- Do not change the CPU priority with `MOVE SR` (RKM `node02C3`).
- `Forbid` stops task switches but not interrupts (RKM `node02C2`).

### The library offsets

Each function line of `exec_lib.fd` (I&A `node0586`), public or private,
takes the next 6-byte slot after `##bias 30`. The n-th function (from 0)
has the offset −(30 + 6n). Our calculation: `Disable` −120 (n = 15),
`Enable` −126, `Forbid` −132, `AddIntServer` −168 (n = 23),
`RemIntServer` −174, `Cause` −180 (n = 25). `Forbid` agrees with the
offset that the other examples check.

## The method

This is our adaptation of the sources.

1. Make two `Interrupt` nodes: a server and a software interrupt. Set
   `ln_Type` to `NT_INTERRUPT`, `ln_Pri` to 0 and `ln_Name`. Priority 0 is
   below 10, so the server has no rule for A0.
2. Call `AddIntServer` with number 5 under `Forbid`.
3. In the server, count the frame. Every N frames, call `Cause` for the
   software interrupt. End with `moveq #0,d0` and `rts`.
4. In the software interrupt, keep D2–D7 and A2–A6, apply the queued
   input, and run one step.
5. In the main loop, for each picture, copy the state that the picture
   draws. Read the frame counter, copy, and copy again if the counter
   changed. Then draw from the copy, never from the live state.
6. Before the program ends, or before a checkpoint, stop the clock and call
   `RemIntServer`. Keep the nodes and the code in memory until then.

Why the copy works (our deduction): the main loop does not run while an
interrupt runs. The server and the software interrupt both finish before
the main loop continues. So the main loop sees each step as complete. A
copy is torn only when a step comes between its first and its last read,
In that case the frame counter changed too.

## Choose the options

| Option | Where the step runs | Snapshot | What it holds off | Use it when |
| --- | --- | --- | --- | --- |
| Default | Software interrupt | Retry copy | Nothing | Most games |
| Step in the server | VERTB server, level 3 | Retry copy | Levels 1 to 3 while the step runs | The step takes only a few lines |
| `Disable` copy | Software interrupt | `Disable`, copy, `Enable` | All interrupts while the copy runs | The copy is below about 3.9 lines |
| VERTB-only hold-off | Software interrupt | Clear the VERTB bit, copy, set it | VERTB only | A copy that must not repeat |
| Hold the state for each picture | Software interrupt | None: the step waits | A step, for at most one picture | The drawing code reads the live state |
| Step for each picture | Main loop | None needed | Nothing | Never for real time: it falls behind |

Our adaptation, "hold the state": the main loop sets a flag while it
reads input and draws. A step that falls due then waits for the next
vertical blank. Each picture ends with the frame-wrap wait outside the
hold, so a step waits for at most one picture. No copy is needed, and
clicks can change the state inside the hold. The Salvage Line check
`real-time` shows real time with it, and its control `no-hold` must fail.

The retry copy has no limit on its length. It repeats when a frame starts
during the copy, so a long copy repeats more often.

Derived calculation: a line is about 63.5 microseconds on NTSC (from the
NTSC clock in HRM `node012A`, the calculation in
[the blitter guide](blitter-objects.md#measured-cost)). So 250
microseconds is about 3.9 lines.

The VERTB-only hold-off also stops the software interrupt: no VERTB, no
`Cause`. A software interrupt from an earlier frame finished before the
main loop continued. This is our deduction. The `intena` check agrees.

## Measured results

The example's measurements, on `a500` in Amiberry 8.5.0. Run
`uv run python scripts/amiga.py check examples/real-time-simulation --variant <v>`
or `snapshot` from the starter folder. The example README lists every
command and the files to read.

- Real time: 120 steps in 600 frames, while a picture took about 2.4
  frames (main build, `step-in-server`). The control `main-step` made 50
  steps. Check: `frames`, `steps`, the belt and the total.
- No lost vertical blank: the server counted 600 frames and the main loop
  saw 600 frame wraps, in every variant. This includes a 62-line hold-off
  by `Disable` (`slow-disable`) or by the VERTB bit (`slow-intena`).
- No torn picture with the retry copy, `Disable` or the VERTB bit, also with
  a 62-line copy (`slow-retry`, `slow-disable`, `slow-intena`). With no
  protection, 8 of 231 pictures were torn (`slow-unprotected`, a control).
- The retry copy of 24 bytes repeated 2 to 3 times in 251 pictures. The
  62-line copy repeated 89 to 92 times in 221 pictures (`cost`,
  `cost-slow`). The counts change a little from run to run.
- The server starts as late as line 11, not at line 0. Something runs
  before it in some frames. A server call takes less than 3 lines. A toy
  step takes less than 3 lines (`cost`, `cost-server`).

Measured result in a real game: the Salvage Line project runs its line step
in a software interrupt. On its backlog yard the longest step took 53
lines. Run
`uv run python scripts/amiga.py snapshot projects/salvage-line --variant real-time`
and read the second word of `real_time_cost.bin`.

So a real step can take a fifth of a frame. At level 3, that holds off the
disk, the CIA-A timers and keyboard, the Copper and the blitter interrupts
(RKM `node0303`, table 26-1). Run it in a software interrupt.

## Input

Our adaptation, untested in the example: keep one owner of the simulation
state.

- The main loop reads the mouse and the keyboard, moves the pointer and
  sets the hover marks. These are picture state.
- A click goes into a ring of 8 entries. The main loop writes the entry,
  then the head index with one `move.w`. Only the software interrupt moves
  the tail. Each index has one writer, so the ring needs no hold-off.
- The software interrupt applies the clicks before its step. A click
  handler must not draw: move bitmap work to the render and request it
  with a counter.
- A dirty flag that the main loop clears with `tst` and `clr` can lose a
  set that an interrupt made between the two instructions. Use a counter
  that only the step increments. Each buffer keeps the last value that it
  drew.

## Failure cases

- **The server returns with Z clear.** Exec skips the servers after it in
  the chain (`node030B`). Use `moveq #0,d0` after the last `MOVEM`.
- **A server at priority 10 or more changes A0.** The graphics VBLANK
  server expects `$DFF000` in A0 (`node0326`).
- **The server clears the VERTB request.** Exec does that. A server that
  clears it can lose an interrupt on other chains (`node030C`).
- **Long work at level 3.** The step holds off levels 1 to 3 (`node0304`).
  Move it to a software interrupt.
- **The software interrupt changes A6.** It must keep A6 (`node030D`).
- **The main loop waits for line 0 by equality.** The vertical blank
  interrupt runs in line 0, and the main loop never sees it. Wait for the
  frame wrap (read [the blitter guide](blitter-objects.md)).
- **The step runs from the picture loop.** A slow picture slows the
  simulation (`main-step`).
- **The picture reads the live state.** A step can come during the draw,
  and the picture mixes two steps (`slow-unprotected`).
- **A hold-off of one frame or more.** Two requests become one, and a frame
  is lost. This is our deduction from `node0303`. No check measures it.
- **The server stays in the chain after the program frees its memory.**
  Call `RemIntServer` first.

## Open questions

- The register rules of a software interrupt, other than A6. The example
  keeps D2–D7 and A2–A6. A source that states the rules would settle it.
- What runs before a priority-0 server in some frames (entry at line 11).
- The loss of a vertical blank during a hold-off of more than one frame:
  a deduction only. The main loop would miss the wrap too, so the check
  cannot see it.
- The input ring: a proposal. A check with sent input would settle it, and
  the tools do not send input yet.
- The behaviour on a physical A500.
