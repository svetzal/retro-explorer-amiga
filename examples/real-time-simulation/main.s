; real-time-simulation: run the simulation at real time from the vertical
; blank interrupt, and draw a consistent snapshot of it as fast as the
; display allows.
;
; There are six example parts: the two interrupt nodes (part 1), start the
; clock (part 2), the vertical blank server (part 3), the software
; interrupt that runs the step (part 4), the snapshot (part 5) and stop the
; clock (part 6). The context is a toy production line (a belt of 16
; cells), a slow render of about 2.5 frames for each picture, a count of
; the frame wraps that the main loop sees, and the checkpoint.
;
; Sources, read 2026-11-26 from the ADCD 2.1 pages, Wayback copies under
; web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/:
; Libraries_Manual_guide (RKM Libraries, Exec Interrupts): node0303,
; node0304, node0306, node0307, node0308, node030B, node030C, node030D,
; node030E; Exec Tasks node02C2, node02C3; lists node02D9.
; Includes_and_Autodocs_2._guide: AddIntServer node0326, RemIntServer
; node0371, Cause node033D, Disable node034A, Enable node034C;
; exec/interrupts.i node0090, exec/nodes.i node0095, exec/types.i
; node009A, hardware/intbits.i node00D1, exec_lib.fd node0586.
; Hardware_Manual_guide: INTENA node0036, set and clear node0166, VERTB
; node0169.

CUSTOM   equ $dff000
VPOSR    equ $004
VHPOSR   equ $006
INTENA   equ $09a                ; node0036
CHECK    equ $100

; Library vector offsets: -(30 + 6 x n) for the n-th function line (from 0,
; private lines included) of exec_lib.fd (node0586), ##bias 30.
Disable      equ -120           ; n = 15
Enable       equ -126           ; n = 16
Forbid       equ -132           ; n = 17
AddIntServer equ -168           ; n = 23
RemIntServer equ -174           ; n = 24
Cause        equ -180           ; n = 25

INTB_VERTB   equ 5              ; hardware/intbits.i (node00D1)
INTF_VERTB   equ 1<<5
INTF_SETCLR  equ 1<<15
NT_INTERRUPT equ 2              ; exec/nodes.i (node0095)

STEP_FRAMES  equ 5              ; one step every 5 frames
RUN_FRAMES   equ 600
BELT         equ 16
STATE_LONGS  equ 6              ; steps, belt (4 longs), total
RENDER_ITER  equ 1000           ; beam reads: about 2.5 frames
MID_LINE     equ 100
SLOW_LOOPS   equ 400            ; SLOW builds only: widen the copy

        section code,CODE
start:
; --- CONTEXT: keep other tasks off the CPU; start at line 100 of a frame
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        bsr     wait_wrap               ; for the check only: the server's
        bsr     wait_mid                ; frames and the main loop's wraps
        bsr     read_line               ; start at the same point
        move.w  d0,prev_line

; >>> EXAMPLE 2 of 6: start the clock
; Add the server to the VERTB chain (number 5). Then let it count. The
; interrupt node and the code must stay in memory until RemIntServer.
    ifnd NO_SERVER
        moveq   #INTB_VERTB,d0
        lea     vb_node,a1
        jsr     AddIntServer(a6)
    endif
        st      running
; <<< END EXAMPLE

; --- CONTEXT: draw pictures until the main loop has seen RUN_FRAMES wraps
.picture:
    ifd COST
        bsr     read_line               ; for the measurement only
        move.w  d0,snap_start
    endif
        bsr     snapshot
    ifd COST
        bsr     read_line               ; for the measurement only
        sub.w   snap_start,d0
        bmi.s   .timed                  ; the copy crossed the frame wrap
        cmp.w   snap_max,d0
        bls.s   .timed
        move.w  d0,snap_max
.timed:
    endif
        bsr     check_snapshot          ; for the check only
        move.w  #RENDER_ITER-1,d7       ; the slow render: beam reads
.render:
        bsr     tick                    ; for the check only: count wraps
        cmpi.w  #RUN_FRAMES,wraps
        bcc.s   .end
        dbra    d7,.render
        addq.l  #1,pictures             ; for the measurement only
    ifd MAIN_STEP
        addq.b  #1,phase                ; failure control: one step for
        cmpi.b  #STEP_FRAMES,phase      ; each 5 pictures
        bcs.s   .picture
        clr.b   phase
        bsr     sim_step
    endif
        bra.s   .picture
.end:   bsr     wait_mid                ; for the check only: stop at line 100

; >>> EXAMPLE 6 of 6: stop the clock, then remove the server
; Stop the steps before the checkpoint, so memory does not change after
; it. RemIntServer takes the same number and node as AddIntServer.
        clr.b   running
    ifnd NO_SERVER
        move.l  4.w,a6
        moveq   #INTB_VERTB,d0
        lea     vb_node,a1
        jsr     RemIntServer(a6)
    endif
; <<< END EXAMPLE

; --- CONTEXT: report checkpoint 1 with the result block, then hold (for the check only)
        lea     results,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

; >>> EXAMPLE 3 of 6: the vertical blank server
; Exec calls it once each frame, at line 0, in supervisor mode. It can use
; D0, D1, A0, A1 (is_Data), A5 (its own address) and A6. It must keep all
; other registers. It must return with Z set, so the next server runs. It
; must not clear the interrupt: Exec does that. It counts the frame and,
; every STEP_FRAMES frames, Causes the software interrupt (or runs the
; step itself with STEP_IN_SERVER). Priority 0 is below 10, so A0 need
; not hold $DFF000 at the exit.
vb_server:
    ifd COST
        bsr     cost_entry              ; for the measurement only
    endif
        tst.b   running
        beq.s   .out
        addq.l  #1,frames
    ifnd MAIN_STEP
        addq.b  #1,phase
        cmpi.b  #STEP_FRAMES,phase
        bcs.s   .out
        clr.b   phase
    ifd STEP_IN_SERVER
        movem.l d2-d7/a2-a4,-(sp)
        bsr     sim_step
        movem.l (sp)+,d2-d7/a2-a4
    else
        lea     step_node,a1
        move.l  4.w,a6
        jsr     Cause(a6)
    endif
    endif
.out:
    ifd COST
        bsr     cost_exit               ; for the measurement only
    endif
        moveq   #0,d0                   ; Z set: call the next server
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 4 of 6: the software interrupt runs the step
; It runs after the last hardware interrupt ends, before the main loop
; continues, at a level below all hardware interrupts. It must keep A6.
; Its other register rules are not documented, so it keeps D2-D7/A2-A6.
step_soft:
        movem.l d2-d7/a2-a6,-(sp)
    ifd COST
        bsr     read_line_custom        ; for the measurement only
        move.w  d0,cost_start
    endif
        bsr     sim_step
    ifd COST
        bsr     read_line_custom        ; for the measurement only
        sub.w   cost_start,d0
        cmp.w   step_max,d0
        bls.s   .keep
        move.w  d0,step_max
.keep:
    endif
        movem.l (sp)+,d2-d7/a2-a6
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 5 of 6: copy a consistent snapshot of the state
; The main loop does not run while an interrupt runs, so each step is
; complete when the main loop sees it. A copy is torn only if a step comes
; between its first and last long. Default: read the frame counter, copy,
; and copy again if the counter changed. DISABLE: Disable/Enable around the
; copy. INTENA_HOLD: clear and set only the VERTB enable bit.
snapshot:
.again:
        move.l  frames,d2
    ifd DISABLE
        move.l  4.w,a6
        jsr     Disable(a6)
    endif
    ifd INTENA_HOLD
        move.w  #INTF_VERTB,INTENA(a5)              ; VERTB off
    endif
        lea     state,a0
        lea     snap,a1
        moveq   #STATE_LONGS-1,d1
.copy:  move.l  (a0)+,(a1)+
    ifd SLOW
        move.w  #SLOW_LOOPS,d0          ; for the check only: a long copy
.slow:  dbra    d0,.slow                ; makes a torn copy likely
    endif
        dbra    d1,.copy
    ifd INTENA_HOLD
        move.w  #INTF_SETCLR|INTF_VERTB,INTENA(a5)  ; VERTB on
    endif
    ifd DISABLE
        jsr     Enable(a6)
    endif
    ifnd DISABLE
    ifnd INTENA_HOLD
    ifnd UNPROTECTED
        cmp.l   frames,d2
        beq.s   .done
        addq.w  #1,retries              ; for the measurement only
        bra.s   .again
.done:
    endif
    endif
    endif
        rts
; <<< END EXAMPLE

; --- CONTEXT: one step of the toy line. The last item leaves and adds to
; the total, every item moves one cell on, item 7 x step + 3 enters cell 0.
sim_step:
        addq.l  #1,steps
        lea     belt+BELT,a0
        moveq   #0,d0
        move.b  -1(a0),d0
        add.l   d0,total
        moveq   #BELT-2,d1
.shift: move.b  -2(a0),-(a0)
        dbra    d1,.shift
        move.l  steps,d0
        mulu.w  #7,d0
        addq.w  #3,d0
        move.b  d0,belt
        rts

; --- CONTEXT: count a torn snapshot (for the check only). In a complete
; step, cell 0 holds 7 x steps + 3 and each cell is 7 more than the next.
check_snapshot:
        move.l  snap,d0
        beq.s   .ok
        mulu.w  #7,d0
        addq.w  #3,d0
        lea     snap+4,a0
        cmp.b   (a0),d0
        bne.s   .torn
        moveq   #BELT-2,d1
.cell:  move.b  1(a0),d0
        beq.s   .next
        neg.b   d0
        add.b   (a0),d0
        cmpi.b  #7,d0
        bne.s   .torn
.next:  addq.l  #1,a0
        dbra    d1,.cell
.ok:    rts
.torn:  addq.w  #1,torn
        rts

; --- CONTEXT: count a frame wrap when the beam line falls (for the check only)
tick:   bsr.s   read_line
        cmp.w   prev_line,d0
        bcc.s   .same
        addq.w  #1,wraps
.same:  move.w  d0,prev_line
        rts

; --- CONTEXT: the server's time in lines (for the measurement only)
    ifd COST
cost_entry:
        bsr.s   read_line_custom
        move.w  d0,cost_start
        cmp.w   entry_max,d0
        bls.s   .done
        move.w  d0,entry_max
.done:  rts
cost_exit:
        bsr.s   read_line_custom
        sub.w   cost_start,d0
        cmp.w   server_max,d0
        bls.s   .done
        move.w  d0,server_max
.done:  rts
read_line_custom:
        lea     CUSTOM,a5               ; A5 is scratch in a server
        bra.s   read_line
    endif

; --- CONTEXT: the beam line and the frame wrap (blitter-objects guide)
wait_mid:
        bsr.s   read_line
        cmpi.w  #MID_LINE,d0
        bcs.s   wait_mid
        rts

wait_wrap:
        bsr.s   read_line
        move.w  d0,d3
.rise:  bsr.s   read_line
        cmp.w   d3,d0
        bcs.s   .fell
        move.w  d0,d3
        bra.s   .rise
.fell:  rts

read_line:
        move.w  d1,-(sp)
.again: move.w  VPOSR(a5),d0
        move.w  VHPOSR(a5),d1
        cmp.w   VPOSR(a5),d0
        bne.s   .again
        andi.w  #1,d0
        lsl.w   #8,d0
        lsr.w   #8,d1
        or.w    d1,d0
        move.w  (sp)+,d1
        rts

        section tables,DATA
; >>> EXAMPLE 1 of 6: the two interrupt nodes
; struct Interrupt (exec/interrupts.i): a Node of 14 bytes (ln_Succ 0,
; ln_Pred 4, ln_Type 8, ln_Pri 9, ln_Name 10), then is_Data 14 and is_Code
; 18. ln_Type is NT_INTERRUPT for both. The server is at priority 0. The
; software interrupt is at priority 0 of -32, -16, 0, +16 and +32.
        cnop    0,4
vb_node:
        dc.l    0,0                     ; ln_Succ, ln_Pred
        dc.b    NT_INTERRUPT,0          ; ln_Type, ln_Pri
        dc.l    vb_name                 ; ln_Name
        dc.l    0                       ; is_Data (A1 in the server)
        dc.l    vb_server               ; is_Code
        cnop    0,4
step_node:
        dc.l    0,0
        dc.b    NT_INTERRUPT,0
        dc.l    vb_name
        dc.l    0
        dc.l    step_soft
vb_name:
        dc.b    "real-time-simulation",0
        even
; <<< END EXAMPLE

prev_line:  dc.w    0
cost_start: dc.w    0
snap_start: dc.w    0
; The snapshot: the state that one picture draws.
snap:       dcb.l   STATE_LONGS,0

; --- CONTEXT: the result block that the check reads, then the state
        section results,DATA_C
results:
frames:     dc.l    0           ; +0 frames counted while running
wraps:      dc.w    0           ; +4 frame wraps the main loop saw
torn:       dc.w    0           ; +6 torn snapshots
phase:      dc.b    0           ; +8 frames since the last step
running:    dc.b    0           ; +9
retries:    dc.w    0           ; +10 copies done again
pictures:   dc.l    0           ; +12
entry_max:  dc.w    0           ; +16 latest line at the server's entry
server_max: dc.w    0           ; +18 lines in one server call
step_max:   dc.w    0           ; +20 lines in one software interrupt
snap_max:   dc.w    0           ; +22 lines for one snapshot
state:                          ; +24 the live state, STATE_LONGS longs
steps:      dc.l    0           ; +24
belt:       dcb.b   BELT,0      ; +28
total:      dc.l    0           ; +44
