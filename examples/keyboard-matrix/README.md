# Read the keyboard with the key matrix

This example shows how a game reads the keyboard while it holds `Forbid`
and keeps the system interrupts on. Once in each frame, the main loop asks
keyboard.device for the key matrix with `KBD_READMATRIX`. The matrix has
one bit for each key. The example decodes it into two results:

- A held-key bitmap: one bit for each of W, A, S and D. Use it for
  continuous actions, such as panning.
- A press queue: a key of 1 to 6 or R that is down now and was up at the
  last poll. Use it for single actions, such as a choice or a rotation.

A vertical blank (VERTB) server and a software interrupt run while the
main loop polls. They come from the
[real-time simulation guide](../../guidance/techniques/real-time-simulation.md).
The program also owns the blitter through graphics.library, as a game does.

The example does not show key repeat, text input, the keymap, the mouse or
a game that uses the keys. The tools send no keys, so the check cannot
press a key. Read [See and check it](#see-and-check-it) for what the check
proves and what only a person can see. It runs on the `a500` target (OCS,
Kickstart 1.3).

## How to choose

The program holds `Forbid` and never waits. These are the four methods, as
measured on `a500` in Amiberry 8.5.0.

| Method | Variant | Works under `Forbid` with no wait? | Conflicts with the system? | Cost | Misses |
| --- | --- | --- | --- | --- | --- |
| keyboard.device `KBD_READMATRIX`, polled (default) | (main build) | Yes: every call completes at once, 0 task switches in 300 frames | No: it reads the key state only | 4 raster lines or less for each poll | A tap that starts and ends between two polls |
| input.device handler (`IND_ADDHANDLER`) | `input-handler` | No: 0 calls in 300 frames | No, when the system runs | One call for each batch of events | Every key while `Forbid` holds |
| keyboard.device `KBD_READEVENT` | — | No: the program must wait for the reply | Yes: it takes the events from input.device (`node00CE`) | — | — |
| Read CIA-A directly (an own PORTS server) | — | Interrupts run under `Forbid` | Yes: the CIA-A serial port is the keyboard port (`node012E`), each `ICR` bit has one owner (`node0537`), and a read of the `ICR` clears it (`node0142`). The guide says how to see the owner | — | — |

Use the default for a game that holds `Forbid`. It is the only measured
method that reads keys while no other task runs.

The handler works only when the main loop waits or calls `Permit` in each
frame. The `input-handler-permit` control shows it: 50 calls in 300 frames.
Then every task runs, Intuition too, and a task that
draws waits for the blitter that the game owns. That is not measured here.

The limit of the default: the poll sees the state once in each frame. Two
presses of one key between two polls count as one. In the owner's test,
ten quick taps of R gave ten presses (read the
[guide](../../guidance/techniques/keyboard-input.md#person-run-result)).

## Where the example is

The example is the five marked parts of [main.s](main.s):

1. `; >>> EXAMPLE 1 of 5`: the reply port and the I/O request, built by
   hand. `AllocSignal(-1)`, `FindTask(0)`, then the port: `LN_TYPE`
   `NT_MSGPORT` (4) at offset 8, `MP_FLAGS` 0 (`PA_SIGNAL`) at 14,
   `MP_SIGBIT` at 15, `MP_SIGTASK` at 16 and an empty list at 20. The
   request has `MN_REPLYPORT` at 14 and `MN_LENGTH` 48 at 18.
2. `; >>> EXAMPLE 2 of 5`: `OpenDevice("keyboard.device", 0, ioreq, 0)`.
   If it fails, the game runs with no keys.
3. `; >>> EXAMPLE 3 of 5`: `poll`. `io_Command` 10 (`KBD_READMATRIX`),
   `io_Data` the matrix, `io_Length` exactly 13, then `DoIO`. Call it from
   the main loop, never from an interrupt.
4. `; >>> EXAMPLE 4 of 5`: `decode` and `key_down`. Key n is bit (n MOD 8)
   of byte (n DIV 8). `held` gets bits 0 to 3 for W, A, S and D. A new
   press goes into `queue` (8 bytes). `decode` keeps the matrix in `prev`.
5. `; >>> EXAMPLE 5 of 5`: `CloseDevice` and `FreeSignal`. A game that
   never exits does not need this part.

| Function | Offset (LVO) | Registers |
| --- | --- | --- |
| exec `AllocSignal` | −330 | number in d0 (−1: any), result in d0 |
| exec `FindTask` | −294 | name in a1 (0: this task) |
| exec `OpenDevice` | −444 | name in a0, unit in d0, request in a1, flags in d1 |
| exec `DoIO` | −456 | request in a1, error in d0 |
| exec `CloseDevice` | −450 | request in a1 |
| exec `FreeSignal` | −336 | number in d0 |

| Key | Code | Matrix byte, bit |
| --- | --- | --- |
| W | `$11` | 2, 1 |
| A | `$20` | 4, 0 |
| S | `$21` | 4, 1 |
| D | `$22` | 4, 2 |
| R | `$13` | 2, 3 |
| 1 to 6 (main row) | `$01` to `$06` | 0, 1 to 6 |
| 1 to 6 (numeric pad) | `$1D` `$1E` `$1F` `$2D` `$2E` `$2F` | not used |

The code under `; --- CONTEXT` is only context. It owns the blitter, calls
`Forbid` and runs the VERTB server and software interrupt. It also holds
the synthetic matrices, `consume`, the frame loop, the checkpoint and the
two variants `bands` and `input-handler`. The lines with "for the check only" or "for the measurement only"
exist only for the check.

## See and check it

Open a terminal in the starter folder. The `bands` variant shows the keys
for a person. It needs a person at the keyboard of the host computer:

```sh
uv run python scripts/amiga.py run examples/keyboard-matrix --variant bands   # keys as colour bands
```

It shows 13 bands, from top to bottom: W, A, S, D, R, 1, 2, 3, 4, 5, 6,
the R toggle and the frame band. A key band is bright while its key is down
and dark grey while it is up. The R toggle changes between blue and yellow
at each press of R. The frame band pulses green while the program runs.

```sh
uv run python scripts/amiga.py check examples/keyboard-matrix
uv run python scripts/amiga.py check examples/keyboard-matrix --variant bands
uv run python scripts/amiga.py check examples/keyboard-matrix --variant input-handler
```

`check` compares these results with the model in [expected.py](expected.py):

- `polls` is 300. `errors`, `not_quick`, `last_error` and `open_error` are
  0. `actual` is 13. Then every `DoIO` completed at once: `IOF_QUICK`
  stayed set, so no reply came and the task did not wait (`node0006`).
- `disp_loop` and `disp_open` are 0. ExecBase `DispCount` did not change,
  so no other task ran.
- `matrix_or` is 0: no key was down. The tools send no keys.
- `held_log`, `press_log`, `nlog` and `drops` agree with the model for 12
  synthetic matrices. They include two presses in one poll, held keys, the
  numeric pad, other keys and a full queue.
- `bands`: the key bands are dark grey (`$222`), the R toggle is blue,
  and the gaps are black, on 168 display lines.
- `input-handler`: `handler_calls` is 0 in 300 frames, and `disp_loop`
  is 0.

Read `max_lines.bin` after a check for the cost of the longest poll: 4
lines.

These failure controls must fail:

- `badlen` sets `io_Length` to 16. Kickstart 1.3 returns −4
  (`IOERR_BADLENGTH`) at each poll, as `node050F` says.
- `wrongbit` reads bit 7 − (n MOD 8). The synthetic results are wrong.
- `permit` calls `Permit` around each frame wait. `disp_loop` is about 131.
- `input-handler-permit` calls `Permit` in the handler loop. The handler
  gets 50 calls, and `disp_loop` is about 131.

```sh
uv run python scripts/amiga.py check examples/keyboard-matrix --variant badlen
uv run python scripts/amiga.py check examples/keyboard-matrix --variant wrongbit
uv run python scripts/amiga.py check examples/keyboard-matrix --variant permit
uv run python scripts/amiga.py check examples/keyboard-matrix --variant input-handler-permit
```

The check does not prove that the matrix changes when a person presses a
key. Only a person can show that. The owner did, in Amiberry 8.5.0 with
the host keyboard. Read the
[guide](../../guidance/techniques/keyboard-input.md#person-run-result).

## Sources

The ADCD 2.1 pages, read on 2026-11-26 from the Wayback copies at
`https://web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
The Includes and Autodocs are the 2.04 (V37) release. The `badlen` control
shows that the V34 rule of 13 bytes applies on this target.

Guide `Devices_Manual_guide` (*Amiga ROM Kernel Reference Manual: Devices*):

- `node0006`: quick I/O. `IOF_QUICK` stays set when a request completes at
  once.
- `node0101`, `node019D`: the matrix and Figure 7-1, the key codes (read as
  an image).
- `node0106`: key-up is the code OR `$80`. The type-ahead buffer drops keys
  when it is full.
- `node00CE`: input.device is a task. Do not read keyboard events directly.
- `node00D2`, `node00D3`: input handlers, priority 50 for Intuition, the
  registers.

Guide `Includes_and_Autodocs_2._guide`:

- Autodocs: `KBD_READMATRIX` (`node050F`), `DoIO` (`node034B`),
  `OpenDevice` (`node0366`), `CloseDevice` (`node033F`), `Forbid`
  (`node0353`), `CreateMsgPort` V36 (`node0345`), `AddICRVector`
  (`node0537`).
- Includes: `exec/io.i` (`node0098`), `exec/ports.i` (`node009D`),
  `exec/nodes.i` (`node0095`), `exec/lists.i` (`node0081`),
  `exec/execbase.i` (`node007C`), `exec/errors.i` (`node0093`),
  `devices/keyboard.i` (`node005D`), `devices/input.i` (`node004D`).
- `exec_lib.fd` (`node0586`) for the offsets.

Guide `Libraries_Manual_guide`: `node0308`, the functions that interrupt
code can call. `DoIO` is not one of them.

Guide `Hardware_Manual_guide` (*Amiga Hardware Reference Manual*, third
edition, resource `amiga-hardware-reference-manual`): the matrix table
(`node017A`), the CIA-A map (`node012E`) and the CIA `ICR` (`node0142`).

The check establishes these facts on the `a500` target in Amiberry 8.5.0.
It does not establish them on a physical Amiga:

- `KBD_READMATRIX` completes at once under `Forbid`, with no task switch
  (the `permit` control fails).
- An input.device handler gets no call while the program holds `Forbid`
  and does not wait (the `input-handler-permit` control fails).
- Kickstart 1.3 refuses a length other than 13 (`badlen`).
- The cost of a poll: 4 lines or less.
