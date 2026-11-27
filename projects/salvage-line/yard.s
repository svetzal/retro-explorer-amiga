; The free yard shares the toolbar and counters with the tutorial.
FREE_YARD_Y  equ 38
PILE_CELL    equ 16
NEXT_X       equ 160
TURN_X       equ 112
LIFT_X       equ 176
PREVIEW_X    equ 240
BUTTON_BYTES equ PLANES*16*8
GROUND_TILE  equ 20
YARD_TILE_COUNT equ GROUND_TILE+2

        section code,CODE

; d0/d1 are the screen coordinates. Only a completed tutorial can advance.
try_next_yard:
        cmpi.b  #GOAL,plastic_total
        bne     .done
        cmpi.b  #GOAL,steel_total
        bne     .done
        cmpi.w  #NEXT_X,d0
        bcs     .done
        cmpi.w  #NEXT_X+64,d0
        bcc     .done
        cmpi.w  #TOOL_Y,d1
        bcs     .done
        cmpi.w  #TOOL_Y+TOOL_HEIGHT,d1
        bcc     .done
        bra.s   enter_yard
.done:
        rts

enter_yard:
        st      yard_mode
        lea     yard_background,a0
        lea     planes,a1
        move.w  #PLANES*PLANE_BYTES/4-1,d0
.copy:
        move.l  (a0)+,(a1)+
        dbra    d0,.copy
        lea     yard_layout,a0
        lea     yard_buildings,a1
        moveq   #YARD_CELLS-1,d0
.layout:
        move.b  (a0)+,(a1)+
        dbra    d0,.layout
        lea     entry_wait,a0
        moveq   #2*YARD_CELLS-1,d0
.rates:
        clr.b   (a0)+
        dbra    d0,.rates
        lea     yard_stock,a0
        lea     inventory,a1
        moveq   #TOOL_COUNT-1,d0
.stock:
        move.b  (a0)+,(a1)+
        dbra    d0,.stock
        clr.b   plastic_total
        clr.b   steel_total
        clr.b   active_tool
        clr.b   placement_error
        clr.b   hover_tool
        move.b  #PLASTIC,sorter_output
        st      redraw
        rts

click_free_yard:
        bsr     tool_at
        tst.b   d2
        beq.s   .controls
        move.b  d2,active_tool
        clr.b   yard_turn
        st      redraw
.done:
        rts
.controls:
        cmpi.w  #TOOL_Y,d1
        bcs.s   .field
        cmpi.w  #TOOL_Y+TOOL_HEIGHT,d1
        bcc     .done
        cmpi.w  #TURN_X,d0
        bcs     .done
        cmpi.w  #LIFT_X,d0
        bcs.s   .rotate
        cmpi.w  #PREVIEW_X,d0
        bcc     .done
        cmpi.b  #-1,active_tool
        beq.s   .cancel
        st      active_tool
        bra     .refresh
.cancel:
        clr.b   active_tool
        bra     .refresh
.rotate:
        tst.b   active_tool
        ble.s   .done
        addq.b  #1,yard_turn
        moveq   #3,d0
        cmpi.b  #5,active_tool
        bne.s   .limit
        moveq   #7,d0                  ; then cycle the four mirrored bends
.limit:
        and.b   d0,yard_turn
.refresh:
        st      redraw
        rts
.field:
        andi.l  #$ffff,d0
        andi.l  #$ffff,d1
        subi.w  #YARD_X,d0
        cmpi.w  #8*TILE_SIZE,d0
        bcc     .done
        subi.w  #FREE_YARD_Y,d1
        cmpi.w  #5*TILE_SIZE,d1
        bcc     .done
        divu.w  #TILE_SIZE,d0
        divu.w  #TILE_SIZE,d1
        lsl.w   #3,d1
        add.w   d1,d0
        lea     yard_buildings,a1
        moveq   #0,d1
        move.b  active_tool,d1
        bmi.s   .lift
        beq     .done
        tst.b   (a1,d0.w)
        bne     .done
        lea     inventory-2,a0
        tst.b   (a0,d1.w)
        beq     .done
        subq.b  #1,(a0,d1.w)
        move.b  d1,(a1,d0.w)
        lea     yard_facing,a0
        move.b  yard_turn,(a0,d0.w)
        bra     .refresh
.lift:
        move.b  (a1,d0.w),d1
        subq.b  #2,d1
        cmpi.b  #4,d1
        bcc     .done
        lea     inventory,a0
        addq.b  #1,(a0,d1.w)
        clr.b   (a1,d0.w)
        lea     yard_items,a0
        clr.b   (a0,d0.w)
        lea     yard_blocked,a0
        clr.b   (a0,d0.w)
        lea     entry_wait,a0
        clr.b   (a0,d0.w)
        clr.b   YARD_CELLS(a0,d0.w)     ; exit_wait follows entry_wait
        bra     .refresh

; d0 = cell, d1 = outward direction (east, south, west, north).
; Return neighbour or -1. A port at an edge cannot wrap into the next row.
yard_neighbour:
        andi.w  #3,d1
        beq.s   .east
        cmpi.w  #2,d1
        beq.s   .west
        cmpi.w  #1,d1
        beq.s   .south
        subq.w  #8,d0
        bpl.s   .done
        bra.s   .edge
.south:
        addq.w  #8,d0
        cmpi.w  #YARD_CELLS,d0
        bcs     .done
        bra.s   .edge
.east:
        move.w  d0,d2
        andi.w  #7,d2
        cmpi.w  #7,d2
        beq.s   .edge
        addq.w  #1,d0
        rts
.west:
        move.w  d0,d2
        andi.w  #7,d2
        beq.s   .edge
        subq.w  #1,d0
.done:
        rts
.edge:
        moveq   #-1,d0
        rts

; The input of a straight belt or sorter is opposite its primary output.
; A bend accepts from the previous direction, or the next when mirrored.
; d1 = output orientation, d2 = building type; return the input in d2.
yard_input:
        cmpi.b  #5,d2
        beq.s   .bend
        move.w  d1,d2
        addq.w  #2,d2
        bra.s   .mask
.bend:
        move.w  d1,d2
        btst    #2,d1
        bne.s   .mirror
        subq.w  #1,d2
        bra.s   .mask
.mirror:
        addq.w  #1,d2
.mask:
        andi.w  #3,d2
        rts

; Each tick resolves every packet once. A packet can move into a cell that
; another packet left in the same tick, so a full belt moves as one train.
; yard_done marks a cell whose contents are final for this tick.
advance_yard:
    ifnd MOTION_DEMO
    ifnd BACKLOG
        cmpi.b  #GOAL,plastic_total
        bne.s   .tick
        cmpi.b  #GOAL,steel_total
        bne.s   .tick
        rts
.tick:
    endif
    endif
        bsr     tick_rates
        move.l  a5,-(sp)
        lea     yard_buildings,a0
        lea     yard_facing,a1
        lea     yard_items,a2
        lea     yard_pending,a3
        lea     yard_blocked,a4
        lea     yard_done,a5
        moveq   #YARD_CELLS-1,d7
.prepare:
        clr.b   (a4,d7.w)
        move.b  (a2,d7.w),(a3,d7.w)
        seq     (a5,d7.w)               ; an empty cell has nothing to move
        bne.s   .prepared
        cmpi.b  #2,(a0,d7.w)
        bne.s   .prepared
        move.w  d7,d0                   ; an empty gatherer pulls from behind
        moveq   #0,d1
        move.b  (a1,d7.w),d1
        addq.w  #2,d1
        bsr     yard_neighbour
        cmpi.w  #PILE_CELL,d0
        beq.s   .gather
        st      (a4,d7.w)
        bra.s   .prepared
.gather:
        move.b  #SCRAP,(a3,d7.w)
        lea     cargo_entry,a6
        move.b  #CARGO_CENTRE,(a6,d7.w)
        lea     cargo_age,a6
        clr.b   (a6,d7.w)
.prepared:
        dbra    d7,.prepare
.pass:
        moveq   #0,d3                   ; set when a pass resolves a cell
        moveq   #YARD_CELLS-1,d7
.cell:
        tst.b   (a5,d7.w)
        bne     .next
        moveq   #0,d6
        move.b  (a0,d7.w),d6
        moveq   #0,d5
        move.b  (a2,d7.w),d5
        moveq   #0,d4
        move.b  (a1,d7.w),d4
        cmpi.b  #4,d6
        bne.s   .output
        move.b  sorter_output,d5
        cmpi.b  #STEEL,d5
        bne.s   .output
        addq.w  #1,d4
.output:
        andi.w  #3,d4
        move.w  d7,d0
        move.w  d4,d1
        bsr     yard_neighbour
        tst.w   d0
        bmi     .stalled
        move.b  (a0,d0.w),d2
        cmpi.b  #6,d2
        beq.s   .plastic
        cmpi.b  #7,d2
        beq.s   .steel
        cmpi.b  #3,d2
        bcs     .stalled
        cmpi.b  #5,d2
        bhi     .stalled
        cmpi.b  #4,d2
        bne.s   .check_port
        cmpi.b  #SCRAP,d5
        bne     .stalled
.check_port:
        moveq   #0,d1
        move.b  (a1,d0.w),d1
        bsr     yard_input
        eori.w  #2,d4
        cmp.w   d4,d2
        bne     .stalled
        tst.b   (a3,d0.w)
        beq.s   .free
        tst.b   (a5,d0.w)
        bne.s   .hold                   ; the next cell stays full: queue here
        bra.s   .next                   ; decide after the next cell moves
.free:
        bsr     transfer_ready
        bne.s   .hold
        move.b  d5,(a3,d0.w)
        lea     cargo_entry,a6
        move.b  d4,(a6,d0.w)
        lea     cargo_age,a6
        clr.b   (a6,d0.w)
        bra.s   .sent
.plastic:
        cmpi.b  #PLASTIC,d5
        bne.s   .stalled
        bsr     transfer_ready
        bne.s   .hold
        cmpi.b  #GOAL,plastic_total
        bcc.s   .sent
        addq.b  #1,plastic_total
        bra.s   .sent
.steel:
        cmpi.b  #STEEL,d5
        bne.s   .stalled
        bsr     transfer_ready
        bne.s   .hold
        cmpi.b  #GOAL,steel_total
        bcc.s   .sent
        addq.b  #1,steel_total
.sent:
        clr.b   (a3,d7.w)
        cmpi.b  #4,d6
        bne.s   .hold
        eori.b  #1,sorter_output
        bra.s   .hold
.stalled:
        st      (a4,d7.w)
.hold:
        st      (a5,d7.w)
        moveq   #1,d3
.next:
        dbra    d7,.cell
        tst.b   d3
        bne     .pass
        moveq   #YARD_CELLS-1,d7
.commit:
        move.b  (a3,d7.w),(a2,d7.w)
        dbra    d7,.commit
        move.l  (sp)+,a5
        rts

; d0 = building type, d1 = orientation. Return tile index in d0.
free_tile_index:
        subq.w  #2,d0
        lsl.w   #2,d0
        add.w   d1,d0
        rts

paint_free_yard:
        lea     yard_buildings,a6
        moveq   #YARD_CELLS-1,d7
.cell:
        moveq   #0,d0
        move.b  (a6,d7.w),d0
        beq.s   .ground
        cmpi.b  #2,d0
        bcs.s   .next                   ; junk is in the background
        cmpi.b  #5,d0
        bhi.s   .next                   ; bins and rocks are also fixed
        lea     yard_facing,a0
        moveq   #0,d1
        move.b  (a0,d7.w),d1
        bsr     free_tile_index
        bra.s   .compare
.ground:
        moveq   #GROUND_TILE,d0
.compare:
        lea     yard_blocked,a0
        tst.b   (a0,d7.w)
        beq.s   .cache
        bset    #8,d0
.cache:
        lea     yard_drawn,a0
        move.w  d7,d2
        add.w   d2,d2
        cmp.w   (a0,d2.w),d0
        beq.s   .next
        move.w  d0,(a0,d2.w)
        andi.w  #$ff,d0
        bsr     free_tile_source
        move.w  d7,d0
        bsr     cell_address
        lea     (FREE_YARD_Y-YARD_Y)*40(a1),a1
        bsr     copy_tile
        lea     yard_blocked,a0
        tst.b   (a0,d7.w)
        beq.s   .next
        move.w  d7,d0
        bsr     cell_address
        lea     (FREE_YARD_Y-YARD_Y)*40(a1),a1
        lea     warning_colour,a0
        bsr     draw_edge
.next:
        dbra    d7,.cell
        bra     paint_status

free_tile_source:
        mulu.w  #TILE_BYTES,d0
        lea     yard_tiles,a0
        adda.l  d0,a0
        rts

paint_next_yard:
        cmpi.b  #GOAL,plastic_total
        bne     .done
        cmpi.b  #GOAL,steel_total
        bne     .done
        lea     yard_buttons,a0
        lea     planes+TOOL_Y*40+NEXT_X/8,a1
        bra.s   copy_yard_button
.done:
        rts

paint_yard_controls:
        lea     yard_buttons+BUTTON_BYTES,a0
        lea     planes+TOOL_Y*40+TURN_X/8,a1
        bsr.s   copy_yard_button
        lea     yard_buttons+BUTTON_BYTES*2,a0
        cmpi.b  #-1,active_tool
        bne.s   .lift
        lea     BUTTON_BYTES(a0),a0
.lift:
        lea     planes+TOOL_Y*40+LIFT_X/8,a1
        bsr.s   copy_yard_button
        moveq   #0,d0
        move.b  active_tool,d0
        ble.s   .blank
        moveq   #0,d1
        move.b  yard_turn,d1
        bsr     free_tile_index
        bra.s   .preview
.blank:
        moveq   #GROUND_TILE+1,d0
.preview:
        bsr     free_tile_source
        lea     planes+160*40+PREVIEW_X/8,a1
        bra     copy_tile

copy_yard_button:
        moveq   #2,d0
        moveq   #16,d1
        bra     copy_block

yard_stock:
        dc.b    1,6,1,5,0,0
warning_colour:
        dc.b    0,0,0,-1                ; palette index 8 (amber)
        even

    ifd TEST_YARD
test_free_yard:
    ifd MOTION_DEMO
        bsr     enter_yard
    else
        move.w  #NEXT_X+8,d0
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
    ifd SOUTH_ROUTE
        lea     misplaced_belt,a6
        bsr.s   test_route
        move.w  #LIFT_X+8,d0
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
        move.w  #18,d7
        bsr.s   test_click_cell
    endif
    endif
        lea     test_layout,a6
    ifnd MOTION_DEMO
        bsr.s   test_route
        moveq   #125,d0
.tick:
        move.w  d0,-(sp)
        bsr     advance_line
        move.w  (sp)+,d0
        dbra    d0,.tick
        rts
    endif

test_route:
.next:
        moveq   #0,d7
        move.b  (a6)+,d7
        bmi.s   .done
        moveq   #0,d0
        move.b  (a6)+,d0
        subq.w  #2,d0
        mulu.w  #TOOL_WIDTH,d0
        addi.w  #TOOL_X+8,d0
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
        moveq   #0,d6
        move.b  (a6)+,d6
        bra.s   .check_turn
.turn:
        move.w  #TURN_X+8,d0
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
.check_turn:
        dbra    d6,.turn
        bsr.s   test_click_cell
        bra.s   .next
.done:
        rts

test_click_cell:
        move.w  d7,d0
        andi.w  #7,d0
        mulu.w  #TILE_SIZE,d0
        addi.w  #YARD_X+12,d0
        move.w  d7,d1
        lsr.w   #3,d1
        mulu.w  #TILE_SIZE,d1
        addi.w  #FREE_YARD_Y+12,d1
        bra     click_screen

    ifd SOUTH_ROUTE
    ifnd MOTION_DEMO
misplaced_belt:
        dc.b    18,3,2,-1
    endif
    endif
test_layout:
    ifd STALLED_ROUTE
        dc.b    17,2,0,18,3,2,-1
    else
    ifd SOUTH_ROUTE
        dc.b    17,2,0,18,5,5,26,5,0,27,3,0,28,5,3,20,4,3
        dc.b    12,5,4,13,3,0,14,3,0,21,3,0,22,3,0,23,5,5,-1
    else
        dc.b    17,2,0,18,5,3,10,5,4,11,3,0,12,4,0,13,3,0
        dc.b    14,3,0,20,5,0,21,3,0,22,3,0,23,5,5,-1
    endif
    endif
        even
    endif
