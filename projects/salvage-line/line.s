; One production step for the tutorial or the free yard.
; Each cell has three slots along its path: back (entry), middle and front
; (exit). The slots array holds all back slots, then all middle slots, then
; all front slots. Bit 7 of a slot marks an item that moved in this step.
; A cell is done when its slots are final for this step. A cell waits until
; the cell it feeds is done, so a full belt moves up one slot as a train.
SLOT_MIDDLE equ YARD_CELLS
SLOT_FRONT  equ 2*YARD_CELLS

        section code,CODE

; The line's clock. Call it once each frame. Every STEP_FRAMES frames it
; runs one step. The drawing reads step_phase, the frames since the last
; step, to place the items that moved in that step.
line_frame:
        addq.b  #1,step_phase
        cmpi.b  #STEP_FRAMES,step_phase
        bcs.s   .done
        clr.b   step_phase
        bsr     advance_line
        st      redraw
.done:
        rts

advance_line:
        cmpi.b  #GOAL,plastic_total
        bne.s   .run
        cmpi.b  #GOAL,steel_total
        bne.s   .run
    ifd MOTION_DEMO
        tst.b   yard_mode
        bne.s   .run
    endif
    ifd BACKLOG
        tst.b   yard_mode
        bne.s   .run
    endif
        bra     clear_moved             ; a stopped line has no item in motion
.run:
        bsr     tick_rates
        bsr     clear_moved
        move.l  a5,-(sp)
        movea.l line_buildings,a0
        movea.l line_facing,a1
        lea     slots,a2
        lea     yard_blocked,a4
        lea     yard_done,a5
        move.w  grid_cells,d7
        subq.w  #1,d7
.prepare:
        clr.b   (a4,d7.w)
        move.b  (a0,d7.w),d0
        subq.b  #2,d0
        cmpi.b  #6,d0
        scc     (a5,d7.w)               ; only types 2 to 7 hold items
        dbra    d7,.prepare
        clr.b   force_hold
.pass:
        moveq   #0,d3                   ; step_cell sets it for each done cell
        move.w  grid_cells,d7
        subq.w  #1,d7
.cell:
        tst.b   (a5,d7.w)
        bne.s   .next
        bsr     step_cell
.next:
        dbra    d7,.cell
        tst.b   d3
        bne.s   .pass
        tst.b   force_hold
        bne.s   .done
        st      force_hold              ; a closed loop of cells holds its items
        bra.s   .pass
.done:
        move.l  (sp)+,a5
        rts

clear_moved:
        lea     slots,a6
        move.w  #3*YARD_CELLS-1,d0
.slot:
        andi.b  #$7f,(a6)+
        dbra    d0,.slot
        rts

; d0 = cell. Return its number of items in d2.
slot_count:
        moveq   #0,d2
        tst.b   (a2,d0.w)
        beq.s   .middle
        addq.w  #1,d2
.middle:
        tst.b   SLOT_MIDDLE(a2,d0.w)
        beq.s   .front
        addq.w  #1,d2
.front:
        tst.b   SLOT_FRONT(a2,d0.w)
        beq.s   .done
        addq.w  #1,d2
.done:
        rts

; d7 = cell. Send the front item, close up the queue, then let a gatherer
; pull new scrap. Return without a change when the next cell is not done.
step_cell:
        moveq   #0,d6
        move.b  (a0,d7.w),d6
        cmpi.b  #6,d6
        bcc     .bin
        moveq   #0,d5
        move.b  SLOT_FRONT(a2,d7.w),d5
        beq     .shift
        moveq   #0,d4
        move.b  (a1,d7.w),d4
        cmpi.b  #4,d6
        bne.s   .output
        cmpi.b  #STEEL,d5
        bne.s   .output
        addq.w  #1,d4                   ; the sorter sends steel to its right
.output:
        andi.w  #3,d4
        move.w  d7,d0
        move.w  d4,d1
        bsr     yard_neighbour
        tst.w   d0
        bmi     .stalled
        move.b  (a0,d0.w),d2
        cmpi.b  #6,d2
        bne.s   .steel_bin
        cmpi.b  #PLASTIC,d5
        bne     .stalled
        bra.s   .ready
.steel_bin:
        cmpi.b  #7,d2
        bne.s   .machine
        cmpi.b  #STEEL,d5
        bne     .stalled
        bra.s   .ready
.machine:
        cmpi.b  #3,d2
        bcs     .stalled
        cmpi.b  #5,d2
        bhi     .stalled
        cmpi.b  #4,d2
        bne.s   .port
        cmpi.b  #SCRAP,d5
        bne     .stalled
.port:
        moveq   #0,d1
        move.b  (a1,d0.w),d1
        bsr     yard_input
        move.w  d4,d1
        eori.w  #2,d1
        cmp.w   d1,d2
        bne     .stalled
.ready:
        tst.b   force_hold
        bne.s   .shift
        tst.b   (a5,d0.w)
        bne.s   .settled
        rts                             ; decide after the next cell moves
.settled:
        tst.b   (a2,d0.w)
        bne.s   .shift                  ; its entry slot is full
        bsr     slot_count
        moveq   #0,d1
        move.b  (a0,d0.w),d1
        lea     capacity,a6
        cmp.b   (a6,d1.w),d2
        bcc.s   .shift                  ; it holds as many items as it can
        bsr     transfer_ready
        bne.s   .shift
        bset    #7,d5
        move.b  d5,(a2,d0.w)
        clr.b   SLOT_FRONT(a2,d7.w)
        lea     cargo_entry,a6
        eori.w  #2,d4
        move.b  d4,(a6,d0.w)
        bra.s   .shift
.stalled:
        st      (a4,d7.w)
.shift:
        tst.b   SLOT_FRONT(a2,d7.w)
        bne.s   .back
        move.b  SLOT_MIDDLE(a2,d7.w),d5
        beq.s   .back
        cmpi.b  #4,d6
        bne.s   .forward
        move.b  sorter_output,d5        ; scrap leaves the centre sorted
        eori.b  #1,sorter_output
.forward:
        bset    #7,d5
        move.b  d5,SLOT_FRONT(a2,d7.w)
        clr.b   SLOT_MIDDLE(a2,d7.w)
.back:
        tst.b   SLOT_MIDDLE(a2,d7.w)
        bne.s   .gather
        move.b  (a2,d7.w),d5
        beq.s   .gather
        bset    #7,d5
        move.b  d5,SLOT_MIDDLE(a2,d7.w)
        clr.b   (a2,d7.w)
.gather:
        cmpi.b  #2,d6
        bne.s   .resolved
        move.w  d7,d0
        bsr     slot_count
        tst.w   d2
        bne.s   .resolved
        moveq   #0,d1
        move.b  (a1,d7.w),d1
        addq.w  #2,d1
        bsr     yard_neighbour
        tst.w   d0
        bmi.s   .no_pile
        cmpi.b  #1,(a0,d0.w)
        bne.s   .no_pile
        move.b  #SCRAP|$80,(a2,d7.w)
        moveq   #0,d1
        move.b  (a1,d7.w),d1
        addq.w  #2,d1
        andi.w  #3,d1
        lea     cargo_entry,a6
        move.b  d1,(a6,d7.w)
        bra.s   .resolved
.no_pile:
        st      (a4,d7.w)
.resolved:
        st      (a5,d7.w)
        moveq   #1,d3
        rts
; A bin counts the item at its centre, then moves up its entry slot.
.bin:
        tst.b   SLOT_MIDDLE(a2,d7.w)
        beq.s   .back
        clr.b   SLOT_MIDDLE(a2,d7.w)
        lea     plastic_total,a6
        cmpi.b  #6,d6
        beq.s   .count
        lea     steel_total,a6
.count:
        cmpi.b  #GOAL,(a6)
        bcc     .back
        addq.b  #1,(a6)
        bra     .back

        section line_state,DATA
line_buildings:
        dc.l    buildings
line_facing:
        dc.l    tutorial_facing
grid_cells:
        dc.w    CELL_COUNT
line_y:
        dc.w    YARD_Y
force_hold:
        dc.b    0
        even
