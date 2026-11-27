# Read the keyboard while the game holds Forbid

Read this guide when a game must read held keys and single key presses.
It applies to a game that keeps the system interrupts on, calls `Forbid`
and never waits. Examples are keys that pan a map while they are down, and keys
that choose an item or rotate it once for each press. The guide compares
four methods and explains the method that works: poll the key matrix of
keyboard.device from the main loop.

## Targets and limits

- Target: `a500` (OCS, 68000, NTSC, Kickstart 1.3, 512 KiB chip RAM and
  512 KiB slow RAM). The measured results are from Amiberry 8.5.0. No
  physical Amiga, no ECS or AGA target and no other keyboard was tested.
- The program calls `Forbid`, owns the blitter through graphics.library,
  and runs a VERTB server and a software interrupt. Read
  [real-time simulation](real-time-simulation.md) for the server and the
  software interrupt.
- The sources are the 2.04 (V37) Includes and Autodocs and the RKM. The
  checks show that the parts used here work on Kickstart 1.3 in Amiberry.
- The starter's tools send no keys. A check proves the method installs,
  polls without a task switch and decodes correctly. Only a person can show
  that a real key changes the matrix. Read
  [person-run result](#person-run-result).

The example [keyboard-matrix](../../examples/keyboard-matrix/README.md)
shows the method. Its README lists every command.

## The sourced facts

The facts in this section are published explanations from the ADCD 2.1
pages, read on 2026-11-26 at
`https://web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/<guide>/<node>.html`.
"DEV" is guide `Devices_Manual_guide`, "RKM" is `Libraries_Manual_guide`,
"I&A" is `Includes_and_Autodocs_2._guide` and "HRM" is
`Hardware_Manual_guide` (resource `amiga-hardware-reference-manual`).

### Forbid, waits and interrupts

- `Forbid` stops the dispatcher from running other tasks until the
  matching `Permit`, or until this task waits. Interrupts stay on. A wait
  inside device I/O, such as `DoIO`, breaks the `Forbid` while the task
  waits (I&A `node0353`, RKM `node02C2`).
- Interrupt code must not call a function that can wait. `DoIO` is not in
  the list of functions that an interrupt can call (RKM `node0308`).
- `DoIO` sets `IOF_QUICK` before it calls the device. When the request
  completes at once, the device sends no reply and the flag stays set
  (I&A `node034B`, DEV `node0006`).

### The port and the request

- `CreateMsgPort` and `CreateIORequest` are V36 (I&A `node0345`,
  `node0344`). `CreatePort` and `CreateExtIO` are in amiga.lib (I&A
  `node0148`). On Kickstart 1.3 with no amiga.lib, build both by hand.
- Offsets, derived from `exec/nodes.i` (`node0095`), `exec/ports.i`
  (`node009D`) and `exec/io.i` (`node0098`):
  - Node and port: `LN_TYPE` 8, `MP_FLAGS` 14, `MP_SIGBIT` 15,
    `MP_SIGTASK` 16, `MP_MSGLIST` 20, `MP_SIZE` 34.
  - Message: `MN_REPLYPORT` 14, `MN_LENGTH` 18.
  - Request: `IO_COMMAND` 28, `IO_FLAGS` 30, `IO_ERROR` 31, `IO_ACTUAL`
    32, `IO_LENGTH` 36, `IO_DATA` 40, `IOSTD_SIZE` 48.
  - `NT_MSGPORT` is 4 and `PA_SIGNAL` is 0.
- The `NEWLIST` macro of `exec/lists.i` (`node0081`) makes an empty list.
- `IOERR_BADLENGTH` is −4 (`exec/errors.i`, `node0093`).
- Offsets from `exec_lib.fd` (`node0586`), −(30 + 6n): `FindTask` −294,
  `AllocSignal` −330, `FreeSignal` −336, `OpenDevice` −444, `CloseDevice`
  −450, `DoIO` −456, `Permit` −138.
- ExecBase `DispCount` (the dispatch counter) is at offset 284, derived
  from `exec/execbase.i` (`node007C`) and `exec/libraries.i` (`node009F`).

### keyboard.device

- `KBD_READMATRIX` is command 10 (`CMD_NONSTD` + 1, `devices/keyboard.i`,
  `node005D`). It returns the state of every key: key n is bit (n MOD 8) of
  byte (n DIV 8), 1 = down. On V33 and V34, `io_Length` must be exactly 13,
  else the error is `IOERR_BADLENGTH` (I&A `node050F`, DEV `node0101`).
- The key codes come from DEV `node019D` (figure 7-1, read as an image).
  HRM `node017A` agrees. W `$11`, A `$20`, S `$21`, D `$22`, R `$13`, 1 to 6
  on the main row `$01` to `$06`. The numeric pad 1 to 6 are `$1D`, `$1E`,
  `$1F`, `$2D`, `$2E`, `$2F`.
- A key-up event is the code OR `$80` (DEV `node0106`, HRM `node0174`).
- keyboard.device keeps a type-ahead buffer. When it is full and no task
  reads it, it drops the next keys (DEV `node0106`).
- Only the qualifier keys are "independently readable" and never ghost
  (HRM `node017A`). Our deduction: other combinations can ghost.

### input.device and CIA-A

- input.device is a task. It gets raw keys from keyboard.device and timer
  events from timer.device, and passes them down a chain of handlers. Do
  not read events from keyboard.device directly while input.device runs
  (DEV `node00CE`).
- `IND_ADDHANDLER` (9) adds an `Interrupt` as a handler. Intuition is at
  priority 50. The handler gets the events in A0 and `is_Data` in A1. It
  returns the events for the next handler in D0 (DEV `node00D2`,
  `node00D3`, `devices/input.i` `node004D`).
- The CIA-A serial data register is the keyboard port, and CIA-A causes the
  PORTS interrupt (HRM `node012E`). A read of the `ICR` clears it (HRM
  `node0142`). cia.resource gives each `ICR` bit one owner. The Autodoc
  says never to assume that a CIA register is free (I&A
  `node0537`).

## The method

Our adaptation of the sourced facts. The example shows each step.

1. Build a reply port by hand: `AllocSignal(-1)`, `FindTask(0)`, then a
   34-byte port with `NT_MSGPORT`, `PA_SIGNAL`, the signal and the task,
   and an empty message list. Build a 48-byte request with the port in
   `MN_REPLYPORT` and 48 in `MN_LENGTH`.
2. Open keyboard.device, unit 0. If the open fails, run with no keys.
3. Once in each frame, in the main loop, send `KBD_READMATRIX` with
   `DoIO`, `io_Length` exactly 13. Test d0. Never send it from the server
   or the software interrupt.
4. Decode the matrix. Set one held bit for each continuous key. For each
   single-action key that is down now and was up in the last matrix, add
   the code to a small queue. Keep the matrix for the next poll.
5. Act on the queue in the same frame, then empty it.
6. Close the device and free the signal before the program ends.

## Choose the options

| Method | Under `Forbid` with no wait | Conflict with the system | Cost | Evidence |
| --- | --- | --- | --- | --- |
| `KBD_READMATRIX`, polled | Works | None: it reads the state only | 4 lines or less a poll | Check, and a person-run test |
| input.device handler | Never called | None, when the system runs | One call for each event batch | Check (`input-handler`) |
| `KBD_READEVENT` | The program must wait for the reply | Takes events from input.device | — | Source (DEV `node00CE`) |
| Own CIA-A reader | Interrupts run | keyboard.device owns the bit | Handshake by hand (HRM `node0173`) | Source, and a measurement in words |

A handler works when the main loop waits or calls `Permit` in each frame.
Then every task runs. Intuition gets the keys unless the handler, above
priority 50, removes them. A task that draws waits for the blitter that
the game owns. That is an untested deduction.

## Measured results

Measured on `a500` in Amiberry 8.5.0. Run each command from the starter
folder, as the example README gives it.

- Every poll completes at once: 300 polls, `IOF_QUICK` still set each time,
  `io_Actual` 13, error 0. ExecBase `DispCount` did not change during the
  polls or `OpenDevice`. Check:
  `uv run python scripts/amiga.py check examples/keyboard-matrix`. The
  control `permit` (a `Permit` around each frame wait) shows about 131
  task switches, so the counter does see them.
- The decoder agrees with an independent Python model for 12 synthetic
  matrices. They include held keys, two presses in one poll, the numeric pad, other
  keys and a full queue. The control `wrongbit` fails.
- Kickstart 1.3 returns −4 for a length of 16 at each poll (control
  `badlen`). This agrees with I&A `node050F`.
- A poll costs 4 raster lines or less. Read `max_lines.bin` after the
  check.
- An input.device handler at priority 51 gets 0 calls in 300 frames while
  the program holds `Forbid` (variant `input-handler`). With `Permit`, it
  gets 50 calls and about 131 task switches occur (control
  `input-handler-permit`).
- `bands`: the check shows the 13 colour bands on the screen, all key
  bands dark with no key down.

Measured once, with no check that stays: in the lab, a program called
cia.resource `AddICRVector` for the CIA-A serial-port bit (bit 3) under
`Disable`. The call failed and returned the owner, an `Interrupt` named
"keyboard.device" with its code in ROM. The task lists showed
input.device but no keyboard.device task. To repeat it, call
`OpenResource("ciaa.resource")` (−498), then `AddICRVector` (−6, bias 6
in `cia_lib.fd`, I&A `node0576`) with d0 = 3. If it returns 0, call
`RemICRVector` (−12) at once. Read `ln_Name` of the returned owner.

## Person-run result

The tools send no keys, so a person did this test. The owner ran the
`bands` variant on 2026-11-26 in an Amiberry 8.5.0 window, with the host
computer's keyboard:

- Every band for W, A, S, D, R and 1 to 6 was bright while its key was
  down.
- Pairs of keys lit two bands together.
- Ten quick taps of R changed the R toggle ten times.

So, in Amiberry, the matrix changes for real keys while input.device
cannot run. The result does not cover a physical A500 keyboard, ghosting
on real hardware, or the host keyboard's own limits.

To repeat it, run
`uv run python scripts/amiga.py run examples/keyboard-matrix --variant bands`
and do these steps:

1. Hold W. Its band is bright. Release it. The band goes dark at once.
   Do the same for A, S and D.
2. Hold W and A, then W and D, then S and A, then S and D. Both bands of
   each pair are bright.
3. Tap 1 to 6 quickly, one at a time. Each band lights once.
4. Tap R ten times as fast as you can. Count the changes of the R toggle.
   Ten changes means no tap was lost.
5. Press the numeric pad 1 to 6. No band lights.
6. Type for a minute. The bands still follow the keys and the frame band
   still pulses.

## Use in a game

Our proposal for a game such as Salvage Line. It is not tested in a game.

- Poll once for each picture, inside the state hold, next to the mouse
  read. The VERTB server and the software interrupt do not touch the keys.
- Pan once for each picture by the held bits. A picture can take more
  than one frame. Then multiply the pan by the frames since the last
  picture, so that the speed stays the same.
- Act on the press queue before the picture draws.

## Failure cases

- `io_Length` other than 13 on Kickstart 1.3: every poll fails with −4.
  Test the `DoIO` result.
- A poll from an interrupt: `DoIO` can wait, which an interrupt must not
  do (RKM `node0308`).
- A handler under `Forbid`: it gets no events, so the game sees no keys.
- `KBD_READEVENT`: the program waits for each reply, and input.device
  loses the events.
- A tap that starts and ends between two polls is lost. Two presses of one
  key between two polls count as one.
- The numeric pad digits are other codes. A game that wants them must add
  them.

## Open questions

- Behaviour on a physical A500 and its keyboard. A person-run test on the
  hardware would settle it.
- Ghosting of W, A, S and D combinations on a real keyboard (HRM
  `node017A`).
- The shortest tap that a poll in each frame catches on real hardware.
- What the system does with the keys in the type-ahead buffer if the game
  calls `Permit` again. No game here does that.
- Tool input: Amiberry has `SEND_KEY`
  ([toolchain](../starter/toolchain.md#measured-abilities-of-the-control-socket)).
  A tool that sends keys would turn the person-run test into a check. Only
  the owner can start that work, in SYSTEM mode.
