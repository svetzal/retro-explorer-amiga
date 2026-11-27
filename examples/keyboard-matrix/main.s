; keyboard-matrix: read held keys and new key presses with keyboard.device
; KBD_READMATRIX, polled from the main loop, while the program holds Forbid
; and a vertical blank server and a software interrupt run.
;
; There are five example parts: the reply port and I/O request (part 1),
; open the device (part 2), the poll (part 3), the decoder: a held-key
; bitmap and a press queue (part 4), and close the device (part 5).
; The context owns the blitter and calls Forbid (as a game does), runs the
; VERTB server and software interrupt of the real-time-simulation example,
; feeds synthetic matrices through the decoder, polls for RUN_FRAMES frames,
; measures, and reports the checkpoint. The `bands` variant shows the keys
; as colour bands for a person. The `input-handler` variant installs an
; input.device handler instead, for comparison.
;
; Sources, read 2026-11-26 from the ADCD 2.1 pages, Wayback copies under
; web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/:
; Includes_and_Autodocs_2._guide: exec_lib.fd node0586, graphics_lib.fd
; node058C, exec/io.i node0098, exec/ports.i node009D, exec/nodes.i node0095,
; exec/lists.i node0081, exec/execbase.i node007C, exec/errors.i node0093,
; devices/keyboard.i node005D, devices/input.i node004D, KBD_READMATRIX
; node050F, DoIO node034B, Forbid node0353, CreateMsgPort node0345.
; Devices_Manual_guide: quick I/O node0006, matrix node0101, key codes
; node019D (figure 7-1), input handlers node00D2 and node00D3.
; Hardware_Manual_guide: key matrix table node017A.

CUSTOM       equ $dff000
VPOSR        equ $004
VHPOSR       equ $006
DMACON       equ $096
COP1LC       equ $080
COPJMP1      equ $088
BPLCON0      equ $100
COLOR00      equ $180
CHECK        equ $100

; Library vector offsets: -(30 + 6 x n) for the n-th function line of the FD
; file (exec_lib.fd node0586, graphics_lib.fd node058C), bias 30.
Forbid       equ -132
Permit       equ -138
AddIntServer equ -168
RemIntServer equ -174
Cause        equ -180
FindTask     equ -294
AllocSignal  equ -330
FreeSignal   equ -336
OpenDevice   equ -444
CloseDevice  equ -450
DoIO         equ -456
OpenLibrary  equ -552
OwnBlitter   equ -456               ; graphics.library
WaitBlit     equ -228               ; graphics.library

; Structure offsets from exec/nodes.i, exec/ports.i and exec/io.i.
LN_TYPE      equ 8
NT_INTERRUPT equ 2
NT_MSGPORT   equ 4
MP_FLAGS     equ 14
MP_SIGBIT    equ 15
MP_SIGTASK   equ 16
MP_MSGLIST   equ 20
MP_SIZE      equ 34
MN_REPLYPORT equ 14
MN_LENGTH    equ 18
IO_COMMAND   equ 28
IO_FLAGS     equ 30
IO_ACTUAL    equ 32
IO_LENGTH    equ 36
IO_DATA      equ 40
IOSTD_SIZE   equ 48
IOB_QUICK    equ 0
KBD_READMATRIX equ 10               ; CMD_NONSTD (9) + 1, devices/keyboard.i
IND_ADDHANDLER equ 9                ; devices/input.i
IND_REMHANDLER equ 10
INTB_VERTB   equ 5
DispCount    equ 284                ; ExecBase, execbase.i (for the check only)

MATRIX       equ 13                 ; V33/V34: io_Length must be exactly 13
QCAP         equ 8
NSYNTH       equ 12
RUN_FRAMES   equ 300
    ifd BADLEN
MATLEN       equ 16                 ; failure control: not 13
    else
MATLEN       equ MATRIX
    endif

        section code,CODE
start:
; --- CONTEXT: own the blitter and keep other tasks off the CPU, as a game does
        move.l  4.w,a6
        lea     gfx_name,a1
        moveq   #0,d0
        jsr     OpenLibrary(a6)
        move.l  d0,a6
        jsr     OwnBlitter(a6)
        jsr     WaitBlit(a6)
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5

; >>> EXAMPLE 1 of 5: the reply port and the I/O request, built by hand
; Kickstart 1.3 has no CreateMsgPort (V36), and CreatePort is in amiga.lib.
; A port: a Node of type NT_MSGPORT, PA_SIGNAL (0), a signal bit of this
; task, and an empty message list (the NEWLIST steps of exec/lists.i).
        moveq   #-1,d0                  ; any free signal
        jsr     AllocSignal(a6)
        move.b  d0,port+MP_SIGBIT
        sub.l   a1,a1                   ; FindTask(0): this task
        jsr     FindTask(a6)
        move.l  d0,port+MP_SIGTASK
        move.b  #NT_MSGPORT,port+LN_TYPE
        clr.b   port+MP_FLAGS           ; PA_SIGNAL
        lea     port+MP_MSGLIST,a0
        move.l  a0,8(a0)                ; lh_TailPred = the list
        addq.l  #4,a0
        clr.l   (a0)                    ; lh_Tail = 0
        move.l  a0,-(a0)                ; lh_Head = &lh_Tail
        move.l  #port,ioreq+MN_REPLYPORT
        move.w  #IOSTD_SIZE,ioreq+MN_LENGTH
; <<< END EXAMPLE

    ifd INPUT_HANDLER
        bra     handler_run             ; the comparison variant
    endif

; >>> EXAMPLE 2 of 5: open keyboard.device, unit 0, flags 0
        move.l  DispCount(a6),d7        ; for the check only
        lea     kbd_name,a0
        moveq   #0,d0
        lea     ioreq,a1
        moveq   #0,d1
        jsr     OpenDevice(a6)
        move.b  d0,open_error           ; 0: open. Else run with no keys
; <<< END EXAMPLE
        bsr     disp_delta              ; for the check only
        move.l  d0,disp_open

; --- CONTEXT: synthetic matrices through the decoder (for the check only)
        lea     synth,a4
        lea     held_log,a3
        moveq   #NSYNTH-1,d6
.syn:   move.l  a4,a0
        bsr     decode
        move.b  held,(a3)+
        tst.b   MATRIX(a4)              ; drain flag
        beq.s   .keep
        bsr     drain_log
.keep:  lea     MATRIX+1(a4),a4
        dbra    d6,.syn
        lea     prev,a0                 ; start again from no keys
        moveq   #MATRIX-1,d0
.clr:   clr.b   (a0)+
        dbra    d0,.clr
        clr.b   qcount

; --- CONTEXT: the VERTB server and software interrupt, then the frames
        bsr     add_server
    ifd BANDS
        bsr     start_bands
    endif
        move.l  DispCount(a6),d7        ; for the check only
frame:
    ifd PERMIT_CTL
        jsr     Permit(a6)              ; failure control: let other tasks run
    endif
        move.l  frames,d0
.wait:  cmp.l   frames,d0
        beq.s   .wait
    ifd PERMIT_CTL
        jsr     Forbid(a6)
    endif
        tst.b   open_error
        bne.s   .nokeys
        bsr     poll
        bsr     consume
.nokeys:
    ifd BANDS
        bsr     show_bands
    endif
        tst.b   reported                ; bands: run on after the checkpoint
        bne.s   frame
        addq.w  #1,polls                ; for the check only
        cmpi.w  #RUN_FRAMES,polls
        bcs.s   frame
        bsr     disp_delta              ; for the check only
        move.l  d0,disp_loop
    ifd BANDS
        st      reported
        bsr     report
        bra.s   frame
    endif
        bsr     remove_server

; >>> EXAMPLE 5 of 5: close the device and free the signal
; A game that never exits need not do this. Close before the program ends.
        tst.b   open_error
        bne.s   .closed
        lea     ioreq,a1
        jsr     CloseDevice(a6)
.closed:
        moveq   #0,d0
        move.b  port+MP_SIGBIT,d0
        jsr     FreeSignal(a6)
; <<< END EXAMPLE
        bsr     disp_delta              ; for the check only
        move.l  d0,disp_close
        bsr     report
hold:   bra.s   hold

; >>> EXAMPLE 3 of 5: the poll, once a frame, from the main loop
; Never from an interrupt: DoIO can wait (RKM node0308). The request
; completes at once, so DoIO does not wait and Forbid holds.
poll:
        bsr     read_line               ; for the measurement only
        move.w  d0,-(sp)
        lea     ioreq,a1
        move.w  #KBD_READMATRIX,IO_COMMAND(a1)
        move.l  #matrix,IO_DATA(a1)
        move.l  #MATLEN,IO_LENGTH(a1)   ; exactly 13 on Kickstart 1.3
        jsr     DoIO(a6)
        move.b  d0,last_error           ; 0, or -4 IOERR_BADLENGTH
        beq.s   .ok
        addq.w  #1,errors               ; for the check only
.ok:    lea     ioreq,a1                ; for the check only: IOF_QUICK
        btst    #IOB_QUICK,IO_FLAGS(a1) ; still set means no reply, no wait
        bne.s   .quick
        addq.w  #1,not_quick
.quick: move.l  IO_ACTUAL(a1),actual    ; for the check only
        bsr     read_line               ; for the measurement only
        sub.w   (sp)+,d0
        bmi.s   .cost
        cmp.w   max_lines,d0
        bls.s   .cost
        move.w  d0,max_lines
.cost:  lea     matrix,a0               ; for the check only: any key down?
        lea     matrix_or,a1
        moveq   #MATRIX-1,d0
.or:    move.b  (a0)+,d1
        or.b    d1,(a1)+
        dbra    d0,.or
        lea     matrix,a0
        bra     decode
; <<< END EXAMPLE

; >>> EXAMPLE 4 of 5: decode a matrix (a0): held bits and new presses
; Key n is bit (n MOD 8) of byte (n DIV 8), 1 = down (node050F). held gets
; one bit for each key of held_keys. A key of press_keys that is down now
; and was up in prev goes into the queue (QCAP bytes; more are counted in
; drops). The matrix is then kept in prev.
decode:
        movem.l d2-d4/a2,-(sp)
        moveq   #0,d3
        lea     held_keys,a2
        moveq   #0,d4
.held:  move.b  (a2)+,d1
        bsr     key_down
        beq.s   .up
        bset    d4,d3
.up:    addq.w  #1,d4
        cmpi.w  #HELD_KEYS,d4
        bcs.s   .held
        move.b  d3,held
        lea     press_keys,a2
        moveq   #PRESS_KEYS-1,d4
.press: move.b  (a2)+,d1
        bsr     key_down
        beq.s   .next                   ; up now
        move.l  a0,-(sp)
        lea     prev,a0
        bsr     key_down
        move.l  (sp)+,a0
        bne.s   .next                   ; down before: no new press
        moveq   #0,d2
        move.b  qcount,d2
        cmpi.b  #QCAP,d2
        bcs.s   .room
        addq.w  #1,drops
        bra.s   .next
.room:  lea     queue,a1
        move.b  d1,(a1,d2.w)
        addq.b  #1,qcount
.next:  dbra    d4,.press
        lea     prev,a1
        moveq   #MATRIX-1,d0
.copy:  move.b  (a0)+,(a1)+
        dbra    d0,.copy
        movem.l (sp)+,d2-d4/a2
        rts

; Z clear when key d1 is down in the matrix at a0.
key_down:
        movem.l d1-d2,-(sp)
        moveq   #0,d2
        move.b  d1,d2
        lsr.w   #3,d2                   ; byte n DIV 8
        andi.w  #7,d1                   ; bit n MOD 8
    ifd WRONGBIT
        eori.w  #7,d1                   ; failure control: bit 7 - n MOD 8
    endif
        btst    d1,(a0,d2.w)
        movem.l (sp)+,d1-d2
        rts
; <<< END EXAMPLE

; --- CONTEXT: the game reads the queue in the same frame. Here only the
; bands variant uses it: R flips the toggle band.
consume:
        moveq   #0,d0
        move.b  qcount,d0
        beq.s   .done
        lea     queue,a0
        subq.w  #1,d0
.c:     cmpi.b  #$13,(a0)+
        bne.s   .n
        not.b   toggle
.n:     dbra    d0,.c
        clr.b   qcount
.done:  rts

; --- CONTEXT: move the queue to press_log (for the check only)
drain_log:
        moveq   #0,d0
        move.b  qcount,d0
        beq.s   .done
        lea     queue,a0
        lea     press_log,a1
        move.w  nlog,d1
        adda.w  d1,a1
        add.w   d0,nlog
        subq.w  #1,d0
.c:     move.b  (a0)+,(a1)+
        dbra    d0,.c
        clr.b   qcount
.done:  rts

; --- CONTEXT: VERTB server and software interrupt (real-time-simulation)
add_server:
        moveq   #INTB_VERTB,d0
        lea     vb_node,a1
        jmp     AddIntServer(a6)
remove_server:
        moveq   #INTB_VERTB,d0
        lea     vb_node,a1
        jmp     RemIntServer(a6)
vb_server:
        addq.l  #1,frames
        lea     soft_node,a1
        move.l  4.w,a6
        jsr     Cause(a6)
        moveq   #0,d0                   ; Z set: call the next server
        rts
soft_code:
        addq.l  #1,soft_frames          ; stands for the simulation step
        rts

; --- CONTEXT: tasks dispatched since the last call (for the check only)
disp_delta:
        move.l  DispCount(a6),d0
        sub.l   d7,d0
        move.l  DispCount(a6),d7
        rts

; --- CONTEXT: report checkpoint 1 with the result block (for the check only)
report:
        lea     results,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
        rts

; --- CONTEXT: the beam line (blitter-objects guide), for the measurement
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

    ifd BANDS
; --- CONTEXT: the bands variant, for a person. A Copper list (as in
; examples/first-screen) with 13 bands: W A S D R 1 2 3 4 5 6 (bright while
; down, dark grey while up), the R toggle, and a frame band that pulses.
FIRST    equ 44
BAND     equ 10
STRIDE   equ 14
NBANDS   equ 13
DARK     equ $222
start_bands:
        lea     copper,a0
        lea     band_words,a1
        move.l  #(BPLCON0<<16)|$0200,(a0)+      ; no bitplanes
        move.l  #(COLOR00<<16)|0,(a0)+
        moveq   #FIRST,d1
        moveq   #NBANDS-1,d0
.band:  move.w  d1,d2
        lsl.w   #8,d2
        or.w    #7,d2
        move.w  d2,(a0)+                ; WAIT for line d1
        move.w  #$fffe,(a0)+
        move.w  #COLOR00,(a0)+
        move.l  a0,(a1)+                ; the colour word of this band
        move.w  #DARK,(a0)+
        move.w  d1,d2
        addi.w  #BAND,d2
        lsl.w   #8,d2
        or.w    #7,d2
        move.w  d2,(a0)+
        move.w  #$fffe,(a0)+
        move.l  #(COLOR00<<16)|0,(a0)+  ; black gap
        addi.w  #STRIDE,d1
        dbra    d0,.band
        move.l  #$fffffffe,(a0)
        bsr     show_bands
        move.w  #$0120,DMACON(a5)       ; bitplane and sprite DMA off
        move.l  #copper,COP1LC(a5)
        move.w  d0,COPJMP1(a5)
        move.w  #$8280,DMACON(a5)       ; master and Copper DMA on
        rts
show_bands:
        lea     band_words,a2
        lea     band_keys,a3
        lea     band_colours,a4
        lea     matrix,a0
        moveq   #10,d3
.k:     move.l  (a2)+,a1
        move.w  (a4)+,d2
        move.b  (a3)+,d1
        bsr     key_down
        bne.s   .lit
        move.w  #DARK,d2
.lit:   move.w  d2,(a1)
        dbra    d3,.k
        move.l  (a2)+,a1
        move.w  #$00f,d2
        tst.b   toggle
        beq.s   .t
        move.w  #$ff0,d2
.t:     move.w  d2,(a1)
        move.l  (a2)+,a1
        move.l  frames,d2
        lsr.w   #2,d2
        andi.w  #$f,d2
        lsl.w   #4,d2
        move.w  d2,(a1)
        rts
    endif

    ifd INPUT_HANDLER
; --- CONTEXT: the comparison variant. An input.device handler (node00D2):
; IND_ADDHANDLER with an Interrupt in io_Data, A0 = events, A1 = is_Data,
; D0 = the events for the next handler (node00D3). It counts its calls.
handler_run:
        lea     inp_name,a0
        moveq   #0,d0
        lea     ioreq,a1
        moveq   #0,d1
        jsr     OpenDevice(a6)
        move.b  d0,open_error
        lea     ioreq,a1
        move.w  #IND_ADDHANDLER,IO_COMMAND(a1)
        move.l  #hnode,IO_DATA(a1)
        jsr     DoIO(a6)                ; this DoIO waits: Forbid breaks
        or.b    d0,hand_error
        bsr     add_server
        move.l  calls,d6
        move.l  DispCount(a6),d7
    ifd PERMIT_CTL
        jsr     Permit(a6)              ; failure control: let tasks run
    endif
.frame: move.l  frames,d0
.wait:  cmp.l   frames,d0
        beq.s   .wait
        addq.w  #1,polls
        cmpi.w  #RUN_FRAMES,polls
        bcs.s   .frame
    ifd PERMIT_CTL
        jsr     Forbid(a6)
    endif
        bsr     disp_delta
        move.l  d0,disp_loop
        move.l  calls,d0
        sub.l   d6,d0
        move.l  d0,handler_calls        ; calls in the frames only
        bsr     remove_server
        lea     ioreq,a1
        move.w  #IND_REMHANDLER,IO_COMMAND(a1)
        move.l  #hnode,IO_DATA(a1)
        jsr     DoIO(a6)
        or.b    d0,hand_error
        lea     ioreq,a1
        jsr     CloseDevice(a6)
        moveq   #0,d0
        move.b  port+MP_SIGBIT,d0
        jsr     FreeSignal(a6)
        bsr     report
        bra     hold
handler:
        addq.l  #1,calls
        move.l  a0,d0                   ; pass every event on
        rts
    endif

        section tables,DATA
        cnop    0,4
vb_node:   dc.l 0,0
           dc.b NT_INTERRUPT,0
           dc.l node_name,0,vb_server
           cnop 0,4
soft_node: dc.l 0,0
           dc.b NT_INTERRUPT,0
           dc.l node_name,0,soft_code
    ifd INPUT_HANDLER
           cnop 0,4
hnode:     dc.l 0,0
           dc.b NT_INTERRUPT,51         ; above Intuition (50)
           dc.l node_name,0,handler
inp_name:  dc.b "input.device",0
    endif
        cnop    0,4
port:      dcb.b MP_SIZE,0
        cnop    0,4
ioreq:     dcb.b IOSTD_SIZE,0
gfx_name:  dc.b "graphics.library",0
kbd_name:  dc.b "keyboard.device",0
node_name: dc.b "keyboard-matrix",0
; Key codes: Devices_Manual_guide node019D and Hardware_Manual_guide node017A.
HELD_KEYS  equ 4
held_keys:  dc.b $11,$20,$21,$22                ; W A S D: bits 0 to 3
PRESS_KEYS equ 7
press_keys: dc.b $01,$02,$03,$04,$05,$06,$13    ; 1 to 6, R
    ifd BANDS
band_keys:  dc.b $11,$20,$21,$22,$13,$01,$02,$03,$04,$05,$06
        even
band_colours: dc.w $f00,$0f0,$00f,$ff0,$f0f,$0ff,$fff,$f80,$8f0,$08f,$f8f
band_words: dcb.l NBANDS,0
    endif
        even
; --- CONTEXT: synthetic matrices, 13 bytes then a drain flag (for the check
; only). Written from the key sets in expected.py, bit n MOD 8 of byte n DIV 8.
synth:
        dc.b    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; none
        dc.b    $00,$00,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; W
        dc.b    $02,$00,$02,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,1   ; W A 1
        dc.b    $02,$00,$08,$00,$01,$00,$00,$00,$00,$00,$00,$00,$00,1   ; A 1 R
        dc.b    $0c,$00,$01,$20,$06,$00,$00,$00,$00,$00,$00,$00,$00,1   ; S D 2 3 Q pad-1
        dc.b    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; none
        dc.b    $00,$00,$04,$20,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; E pad-1
        dc.b    $7e,$00,$08,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; 1-6 R
        dc.b    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,0   ; none
        dc.b    $7e,$00,$08,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,0   ; 1-6 R
        dc.b    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,0   ; none
        dc.b    $7e,$00,$08,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,1   ; 1-6 R
        even
prev:      dcb.b MATRIX,0
        even
matrix:    dcb.b 16,0
queue:     dcb.b QCAP,0
qcount:    dc.b 0
held:      dc.b 0
toggle:    dc.b 0
reported:  dc.b 0
        even
frames:    dc.l 0
soft_frames: dc.l 0
calls:     dc.l 0                       ; input-handler variant: all calls

    ifd BANDS
        section copper_list,DATA_C
copper:    dcb.l 2+NBANDS*4+1,0
    endif

; --- CONTEXT: the result block that the check reads
        section results,DATA_C
results:
polls:      dc.w 0          ; +0 frames polled
errors:     dc.w 0          ; +2 DoIO results that were not 0
not_quick:  dc.w 0          ; +4 polls where IOF_QUICK was cleared
last_error: dc.b 0          ; +6
open_error: dc.b 0          ; +7
actual:     dc.l 0          ; +8 io_Actual of the last poll
disp_open:  dc.l 0          ; +12 tasks dispatched in OpenDevice
disp_loop:  dc.l 0          ; +16 tasks dispatched in the frames
disp_close: dc.l 0          ; +20 tasks dispatched in CloseDevice
max_lines:  dc.w 0          ; +24 lines for the longest poll
drops:      dc.w 0          ; +26 presses that found the queue full
matrix_or:  dcb.b MATRIX,0  ; +28 every live matrix ORed
            dc.b 0          ; +41
held_log:   dcb.b NSYNTH,0  ; +42 held after each synthetic matrix
press_log:  dcb.b 32,0      ; +54 the presses, in queue order
nlog:       dc.w 0          ; +86
handler_calls: dc.l 0       ; +88 input-handler variant: calls in the frames
hand_error: dc.b 0          ; +92 input-handler variant: DoIO results ORed
            dc.b 0
