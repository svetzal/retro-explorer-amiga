; Run the simulation in real time. A vertical blank interrupt server
; counts frames and causes a software interrupt. The software interrupt
; runs one line step every STEP_FRAMES frames. The main loop holds the
; state (sim_hold) while it reads input and draws one picture. A step that
; falls due while the state is held waits for the next vertical blank.
; Each picture ends with a wait for the frame wrap outside the hold, so a
; step waits for at most one picture.
;
; Sources (ADCD 2.1, read 2026-11-26): Libraries_Manual_guide node030B and
; node030C (servers: Z set on return, scratch registers, A1 = is_Data, the
; system clears the interrupt), node030D (software interrupts keep A6, run
; after the last hardware interrupt). Includes_and_Autodocs_2 node0090,
; node0095, node009A (the Interrupt and Node structures), node00D1
; (INTB_VERTB), node0586 (exec_lib.fd: LVO = -(30 + 6 n)).
AddIntServer equ -168
RemIntServer equ -174
Cause        equ -180
INTB_VERTB   equ 5
NT_INTERRUPT equ 2
RT_FRAMES    equ 300

        section code,CODE

add_server:
        move.l  4.w,a6
        moveq   #INTB_VERTB,d0
        lea     sim_server,a1
        jmp     AddIntServer(a6)

remove_server:
        move.l  4.w,a6
        moveq   #INTB_VERTB,d0
        lea     sim_server,a1
        jmp     RemIntServer(a6)

; The server runs at priority 0, so it need not leave A0 = $dff000. It
; uses only scratch registers and returns with Z set.
vb_server:
        lea     sim_soft,a1
        move.l  4.w,a6
        jsr     Cause(a6)
        moveq   #0,d0
        rts

; The software interrupt. It keeps every register, A6 among them.
sim_tick:
        movem.l d0-d7/a0-a6,-(sp)
    ifd REAL_TIME
        cmpi.w  #RT_FRAMES,sim_frames   ; for the check only: stop the clock
        bcc.s   .due
    endif
        addq.w  #1,sim_frames
    ifd MAIN_STEP
        bra.s   .out                    ; failure control: the picture steps
    endif
        addq.b  #1,step_phase
.due:
        cmpi.b  #STEP_FRAMES,step_phase
        bcs.s   .out
        tst.b   sim_hold
        bne.s   .out                    ; the step waits for the picture
        subq.b  #STEP_FRAMES,step_phase
    ifd REAL_TIME
        lea     CUSTOM,a5               ; for the measurement only: the
        bsr     read_line               ; raster lines of the longest step
        move.w  d0,-(sp)
    endif
        bsr     advance_line
    ifd REAL_TIME
        lea     CUSTOM,a5
        bsr     read_line
        sub.w   (sp)+,d0
        cmp.w   step_lines,d0
        bls.s   .shorter
        move.w  d0,step_lines
.shorter:
    endif
        addq.w  #1,step_count
        st      redraw
.out:
        movem.l (sp)+,d0-d7/a0-a6
        rts

        section sim_data,DATA
        cnop    0,4
sim_server:                             ; an Interrupt: a Node, is_Data, is_Code
        dc.l    0,0
        dc.b    NT_INTERRUPT,0
        dc.l    sim_name
        dc.l    0
        dc.l    vb_server
        cnop    0,4
sim_soft:
        dc.l    0,0
        dc.b    NT_INTERRUPT,0          ; software interrupt priority 0
        dc.l    sim_name
        dc.l    0
        dc.l    sim_tick
sim_name:
        dc.b    "salvage-line",0
sim_hold:
        dc.b    0
view_phase:                             ; step_phase for the current picture
        dc.b    0
        even
