; One production step for the tutorial or the free yard.
; The step walks the building list (tutorial.s, b_type), not the cells of
; the map, so its cost follows the number of buildings, not the map size.
; Each building has three slots along its path: back (entry), middle and
; front (exit). Bit 7 of a slot marks an item that moved in this step.
; A building is done when its slots are final for this step. A building
; waits until the building it feeds is done, so a full belt moves up one
; slot as a train.
;
; In advance_line and the routines that it calls, these registers hold
; field bases. A field of building Dn is then one (d8,An,Dn) access:
;   a0 = b_type      a1 = b_facing     a2 = b_middle (SLOT_* offsets)
;   a3 = the occupancy map             a4 = b_exit_wait (B_* offsets)
;   a5 = b_done
MAX_RESOURCE equ 9999                   ; four digits in the world HUD
SLOT_BACK   equ b_back-b_middle
SLOT_MIDDLE equ 0
SLOT_FRONT  equ b_front-b_middle
B_ENTRY_DIR equ b_entry_dir-b_exit_wait
B_ENTRY_WAIT equ b_entry_wait-b_exit_wait
B_EXIT_WAIT equ 0
B_STALL     equ b_stall-b_exit_wait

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
        tst.b   world_mode
        bne.s   .run                    ; the world has no goal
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
        move.w  building_count,d7
        beq.s   .empty
        movem.l a3/a5,-(sp)
        lea     b_type,a0
        lea     b_facing,a1
        lea     b_middle,a2
        movea.l map_occupancy,a3
        lea     b_exit_wait,a4
        lea     b_done,a5
        subq.w  #1,d7
.prepare:
        clr.b   B_STALL(a4,d7.w)
        clr.b   (a5,d7.w)               ; every building in the list holds items
        dbra    d7,.prepare
        clr.b   force_hold
.pass:
        moveq   #0,d3                   ; step_building sets it for each done one
        move.w  building_count,d7
        subq.w  #1,d7
.building:
        tst.b   (a5,d7.w)
        bne.s   .next
        bsr     step_building
.next:
        dbra    d7,.building
        tst.b   d3
        bne.s   .pass
        tst.b   force_hold
        bne.s   .done
        st      force_hold              ; a closed loop of buildings holds its items
        bra.s   .pass
.done:
        movem.l (sp)+,a3/a5
        tst.b   world_mode
        bne     run_workshops
.empty:
        rts

; Clear the moved mark of every slot in the list.
clear_moved:
        move.w  building_count,d0
        beq.s   .done
        subq.w  #1,d0
        lea     b_back,a6
.building:
        andi.b  #$7f,(a6)
        andi.b  #$7f,b_middle-b_back(a6)
        andi.b  #$7f,b_front-b_back(a6)
        addq.l  #1,a6
        dbra    d0,.building
.done:
        rts

; d0 = building. Return its number of items in d2.
slot_count:
        moveq   #0,d2
        tst.b   SLOT_BACK(a2,d0.w)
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

; d7 = building. Send the front item, close up the queue, then let a
; gatherer pull new scrap. Return without a change when the next building
; is not done.
step_building:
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
        move.w  d4,d1
        bsr     building_neighbour
        tst.w   d0
        bmi     .stalled
        moveq   #0,d2
        move.b  (a3,d0.w),d2            ; the building on that cell, plus one
        subq.w  #1,d2
        bmi     .stalled                ; ground, junk or rock
        move.w  d2,d0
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
        rts                             ; decide after the next building moves
.settled:
        tst.b   SLOT_BACK(a2,d0.w)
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
        move.b  d5,SLOT_BACK(a2,d0.w)
        clr.b   SLOT_FRONT(a2,d7.w)
        eori.w  #2,d4
        move.b  d4,B_ENTRY_DIR(a4,d0.w)
        bra.s   .shift
.stalled:
        st      B_STALL(a4,d7.w)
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
        move.b  SLOT_BACK(a2,d7.w),d5
        beq.s   .gather
        bset    #7,d5
        move.b  d5,SLOT_MIDDLE(a2,d7.w)
        clr.b   SLOT_BACK(a2,d7.w)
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
        bsr     building_neighbour
        tst.w   d0
        bmi.s   .no_pile
        movea.l map_terrain,a6
        cmpi.b  #1,(a6,d0.w)
        bne.s   .no_pile
        move.b  #SCRAP|$80,SLOT_BACK(a2,d7.w)
        moveq   #0,d1
        move.b  (a1,d7.w),d1
        addq.w  #2,d1
        andi.w  #3,d1
        move.b  d1,B_ENTRY_DIR(a4,d7.w)
        bra.s   .resolved
.no_pile:
        st      B_STALL(a4,d7.w)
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
    ifnd BIN_TOTALS
        tst.b   world_mode
        bne.s   .world_count
    endif
        cmpi.b  #GOAL,(a6)
        bcc     .back
        addq.b  #1,(a6)
        bra     .back
.world_count:
        ; In the world a bin adds to the resources that are available,
        ; not to its own total. Plastic is the first word, steel the second.
        lea     resources,a6
        cmpi.b  #6,d6
        beq.s   .resource
        addq.l  #2,a6
.resource:
        cmpi.w  #MAX_RESOURCE,(a6)
        bcc     .back
        addq.w  #1,(a6)
        bra     .back

; d7 = building, d1 = outward direction (east, south, west, north).
; Return the neighbour cell in d0, or -1. A port at an edge of the map
; cannot wrap into the next row. Changes d1, d2 and a6.
building_neighbour:
        lea     b_cell,a6
        move.w  d7,d2
        add.w   d2,d2
        move.w  (a6,d2.w),d0
        lea     b_column,a6
        moveq   #0,d2
        andi.w  #3,d1
        beq.s   .east
        cmpi.w  #2,d1
        beq.s   .west
        move.b  b_row-b_column(a6,d7.w),d2
        cmpi.w  #1,d1
        beq.s   .south
        tst.w   d2                      ; north
        beq.s   .edge
        sub.w   map_width,d0
        rts
.south:
        addq.w  #1,d2
        cmp.w   map_height,d2
        bcc.s   .edge
        add.w   map_width,d0
        rts
.east:
        move.b  (a6,d7.w),d2
        addq.w  #1,d2
        cmp.w   map_width,d2
        bcc.s   .edge
        addq.w  #1,d0
        rts
.west:
        tst.b   (a6,d7.w)
        beq.s   .edge
        subq.w  #1,d0
        rts
.edge:
        moveq   #-1,d0
        rts

; d0 = cell, d1 = type, d2 = facing. Add a building on the cell, with empty
; slots and no wait: the entries after the list are always zero. Return
; Z clear when the list is full. Keep every register.
add_building:
        movem.l d3-d4/a6,-(sp)
        move.w  building_count,d3
        cmpi.w  #LIST_SIZE,d3
        bcc.s   .full
        addq.w  #1,building_count
        lea     b_type,a6
        move.b  d1,(a6,d3.w)
        move.b  d2,b_facing-b_type(a6,d3.w)
        movea.l map_occupancy,a6
        move.b  d3,(a6,d0.w)
        addq.b  #1,(a6,d0.w)            ; the map holds the number plus one
        lea     b_cell,a6
        move.w  d3,d4
        add.w   d4,d4
        move.w  d0,(a6,d4.w)
        moveq   #0,d4
        move.w  d0,d4
        divu.w  map_width,d4            ; the row, and the column as remainder
        lea     b_column,a6
        move.b  d4,b_row-b_column(a6,d3.w)
        swap    d4
        move.b  d4,(a6,d3.w)
        moveq   #0,d4                   ; Z set: added
        bra.s   .out
.full:
        moveq   #1,d4
.out:
        movem.l (sp)+,d3-d4/a6          ; movem does not change the flags
        rts

; d0 = building. Remove it, so its items drop out of the line. The last
; building moves into the free entry, so the list stays compact, and the
; entry after the list becomes zero. Keep every register.
remove_building:
        movem.l d0-d2/a6,-(sp)
        lea     b_cell,a6
        move.w  d0,d1
        add.w   d1,d1
        move.w  (a6,d1.w),d1
        movea.l map_occupancy,a6
        clr.b   (a6,d1.w)
        subq.w  #1,building_count
        move.w  building_count,d1       ; the last building
        cmp.w   d0,d1
        beq.s   .clear
        lea     b_type,a6
        moveq   #LIST_FIELDS-1,d2
.move:
        move.b  (a6,d1.w),(a6,d0.w)
        lea     LIST_SIZE(a6),a6
        dbra    d2,.move
        add.w   d0,d0                   ; a6 = b_cell, after the byte fields
        add.w   d1,d1
        move.w  (a6,d1.w),d2
        move.w  d2,(a6,d0.w)
        lsr.w   #1,d0
        lsr.w   #1,d1
        movea.l map_occupancy,a6
        move.b  d0,(a6,d2.w)
        addq.b  #1,(a6,d2.w)
.clear:
        lea     b_type,a6
        moveq   #LIST_FIELDS-1,d2
.zero:
        clr.b   (a6,d1.w)
        lea     LIST_SIZE(a6),a6
        dbra    d2,.zero
        add.w   d1,d1
        clr.w   (a6,d1.w)
        movem.l (sp)+,d0-d2/a6
        rts

; Empty the building list.
clear_list:
        clr.w   building_count
        lea     b_type,a6
        move.w  #LIST_BYTES/4-1,d0
.clear:
        clr.l   (a6)+
        dbra    d0,.clear
        rts

        section line_state,DATA
line_y:
        dc.w    YARD_Y
force_hold:
        dc.b    0
        even
