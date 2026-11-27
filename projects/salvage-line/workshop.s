; Workshops: buildings that make parts from the resources. A workshop is
; building type WORKSHOP. Its facing is its part: 0 frame, 1 casing,
; 2 motor. Nothing enters or leaves a workshop on a belt.
;
; Two fields of the building list (tutorial.s) hold its work. b_entry_dir
; is the part in work plus one, or 0 when the workshop is idle. b_exit_wait
; counts the steps to the end of the part: tick_rates (rates.s) counts it
; down at the start of each step, as for every building.
;
; After the line moves in a step, each workshop, from the last building of
; the list to the first:
;   1. If its part is done, adds it to the parts, up to MAX_PARTS. A full
;      store keeps the part in the workshop.
;   2. If it is idle, starts its part when the resources pay for it. The
;      cost is taken at the start.

WORKSHOP    equ 8
WORK_STEPS  equ 60                      ; 300 frames: 5 seconds on NTSC
MAX_PARTS   equ 99                      ; two digits in the world HUD

        section code,CODE

run_workshops:
        move.w  building_count,d7
        beq     .done
        subq.w  #1,d7
        lea     b_type,a0
        lea     b_entry_dir,a1
        lea     b_exit_wait,a4
.building:
        cmpi.b  #WORKSHOP,(a0,d7.w)
        bne.s   .next
        moveq   #0,d0
        move.b  (a1,d7.w),d0
        beq.s   .start
        tst.b   (a4,d7.w)
        bne.s   .next                   ; the part is not done
        lea     parts-1,a2
        cmpi.b  #MAX_PARTS,(a2,d0.w)
        bcc.s   .next                   ; the store is full
        addq.b  #1,(a2,d0.w)
        clr.b   (a1,d7.w)
.start:
        moveq   #0,d0
        move.b  b_facing-b_type(a0,d7.w),d0
        lea     part_costs,a2
        moveq   #0,d3
        move.b  (a2,d0.w),d3
        moveq   #0,d4
        move.b  3(a2,d0.w),d4
        cmp.w   resources,d3
        bhi.s   .next                   ; not enough plastic: wait
        cmp.w   resources+2,d4
        bhi.s   .next                   ; not enough steel: wait
    ifnd FREE_PARTS
        sub.w   d3,resources
        sub.w   d4,resources+2
    endif
        addq.b  #1,d0
        move.b  d0,(a1,d7.w)
        move.b  #WORK_STEPS,(a4,d7.w)
.next:
        dbra    d7,.building
.done:
        rts

        section workshop_data,DATA
; The cost of each part: the plastic of frame, casing and motor, then
; their steel. expected.py has the same values in PART_COSTS.
part_costs:
        dc.b    0,3,1
        dc.b    3,0,2
        even
