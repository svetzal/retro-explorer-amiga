; The free yard shares the toolbar and counters with the tutorial.
FREE_YARD_Y  equ 38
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
    ifd WORLD_VIEW
        bra     enter_world             ; the world, behind a build switch
    else
        bra.s   enter_yard
    endif
.done:
        rts

enter_yard:
        st      yard_mode
        ; Copy the background into both buffers. Their cargo saves and
        ; tile caches belong to the old picture, so drop them.
        lea     buf0,a2
        bsr     .background
        lea     buf1,a2
        bsr     .background
        ; The second yard is an 8 x 5 map. Its layout is the terrain.
        move.w  #8,map_width
        move.w  #YARD_CELLS/8,map_height
        move.l  #terrain,map_terrain
        move.l  #occupancy,map_occupancy
        lea     yard_layout,a0
        lea     terrain,a1
        lea     occupancy,a3
        moveq   #YARD_CELLS-1,d0
.layout:
        move.b  (a0)+,(a1)+
        clr.b   (a3)+
        dbra    d0,.layout
        bsr     clear_list
        ; The fixed bins hold items, so they are buildings in the list.
        moveq   #0,d0
        lea     terrain,a0
.bins:
        moveq   #0,d1
        move.b  (a0,d0.w),d1
        cmpi.b  #6,d1
        bcs.s   .ground
        cmpi.b  #7,d1
        bhi.s   .ground
        moveq   #0,d2
        bsr     add_building
.ground:
        addq.w  #1,d0
        cmpi.w  #YARD_CELLS,d0
        bcs.s   .bins
        move.w  #FREE_YARD_Y,line_y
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
; a2 = buffer.
.background:
        lea     yard_background,a0
        movea.l BUF_BITMAP(a2),a1
        move.w  #SCREEN_BYTES/4-1,d0
.copy:
        move.l  (a0)+,(a1)+
        dbra    d0,.copy
        clr.w   BUF_COUNT(a2)
        movea.l BUF_DRAWN(a2),a1
        moveq   #YARD_CELLS-1,d0
.forget:
        move.w  #-1,(a1)+
        dbra    d0,.forget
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
        mulu.w  map_width,d1
        add.w   d1,d0
        moveq   #0,d1
        move.b  active_tool,d1
        bmi.s   .lift
        beq     .done
        movea.l map_terrain,a1
        tst.b   (a1,d0.w)
        bne     .done                   ; junk, rock or a fixed bin
        movea.l map_occupancy,a1
        tst.b   (a1,d0.w)
        bne     .done
        lea     inventory-2,a0
        tst.b   (a0,d1.w)
        beq     .done
        cmpi.w  #LIST_SIZE,building_count
        bcc     .done
        subq.b  #1,(a0,d1.w)
        moveq   #0,d2
        move.b  yard_turn,d2
        bsr     add_building
        bra     .refresh
.lift:
        movea.l map_occupancy,a1
        moveq   #0,d1
        move.b  (a1,d0.w),d1
        beq     .done
        subq.w  #1,d1
        lea     b_type,a0
        moveq   #0,d2
        move.b  (a0,d1.w),d2
        subq.b  #2,d2
        cmpi.b  #4,d2
        bcc     .done                   ; the fixed bins stay
        lea     inventory,a0
        addq.b  #1,(a0,d2.w)
        move.w  d1,d0
        bsr     remove_building
        bra     .refresh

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

; d0 = building type, d1 = orientation. Return tile index in d0.
free_tile_index:
        subq.w  #2,d0
        lsl.w   #2,d0
        add.w   d1,d0
        rts

; Paint each cell of the view. A cell shows its building from the list,
; or else its terrain. Each buffer caches the tile of each cell.
paint_free_yard:
        moveq   #YARD_CELLS-1,d7
.cell:
        movea.l map_occupancy,a0
        moveq   #0,d0
        move.b  (a0,d7.w),d0
        bne.s   .building
        movea.l map_terrain,a0
        tst.b   (a0,d7.w)
        bne.s   .next                   ; junk and rocks are in the background
        moveq   #GROUND_TILE,d0
        bra.s   .cache
.building:
        subq.w  #1,d0
        move.w  d0,d6                   ; d6 = building
        lea     b_type,a0
        move.b  (a0,d6.w),d0
        cmpi.b  #5,d0
        bhi.s   .next                   ; the fixed bins are also in the background
        moveq   #0,d1
        move.b  b_facing-b_type(a0,d6.w),d1
        bsr     free_tile_index
        lea     b_stall,a0
        tst.b   (a0,d6.w)
        beq.s   .cache
        bset    #8,d0
.cache:
        movea.l hidden,a0               ; each buffer has its own tile cache
        movea.l BUF_DRAWN(a0),a0
        move.w  d7,d2
        add.w   d2,d2
        cmp.w   (a0,d2.w),d0
        beq.s   .next
        move.w  d0,(a0,d2.w)
        move.w  d0,d5
        andi.w  #$ff,d0
        bsr     free_tile_source
        move.w  d7,d0
        bsr     cell_address
        lea     (FREE_YARD_Y-YARD_Y)*ROW_BYTES(a1),a1
        bsr     copy_tile
        btst    #8,d5
        beq.s   .next
        move.w  d7,d0
        bsr     cell_address
        lea     (FREE_YARD_Y-YARD_Y)*ROW_BYTES(a1),a1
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
        screen  TOOL_Y*ROW_BYTES+NEXT_X/8,a1
        bra.s   copy_yard_button
.done:
        rts

paint_yard_controls:
        lea     yard_buttons+BUTTON_BYTES,a0
        screen  TOOL_Y*ROW_BYTES+TURN_X/8,a1
        bsr.s   copy_yard_button
        lea     yard_buttons+BUTTON_BYTES*2,a0
        cmpi.b  #-1,active_tool
        bne.s   .lift
        lea     BUTTON_BYTES(a0),a0
.lift:
        screen  TOOL_Y*ROW_BYTES+LIFT_X/8,a1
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
        screen  160*ROW_BYTES+PREVIEW_X/8,a1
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
    ifd LIFT_MIDDLE
        lea     spare_belts,a6          ; two spare belts, then lift the first:
        bsr.s   test_route              ; the last building fills its number
        move.w  #LIFT_X+8,d0
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
        move.w  #27,d7
        bsr.s   test_click_cell
    endif
    endif
        lea     test_layout,a6
    ifnd MOTION_DEMO
        bsr.s   test_route
    ifd LIFT_MIDDLE
        move.w  #LIFT_X+8,d0            ; lift the other spare belt, which is
        move.w  #TOOL_Y+8,d1            ; not the last building either
        bsr     click_screen
        move.w  #28,d7
        bsr     test_click_cell
    endif
        move.w  #299,d0
.tick:
        move.w  d0,-(sp)
        bsr     advance_line
        move.w  (sp)+,d0
        dbra    d0,.tick
        bra     clear_moved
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

    ifd CARGO_COST
; Time one erase and redraw of every item in raster lines, with the display
; on. Start at line 32 so that a short run cannot pass line 255.
measure_cargo:
        lea     b_back,a0
        move.w  #3*LIST_SIZE-1,d0
        moveq   #0,d1
.count:
        tst.b   (a0)+
        beq.s   .empty
        addq.w  #1,d1
.empty:
        dbra    d0,.count
        move.w  d1,cost_stamps
        bsr     draw_cargo              ; the hidden buffer gets items to restore
.line:
        cmpi.b  #32,VHPOSR(a5)
        bne.s   .line
        bsr     erase_cargo
        bsr     draw_cargo
        moveq   #0,d0
        move.b  VHPOSR(a5),d0
        subi.w  #32,d0
        move.w  d0,cost_lines
        rts
    endif

    ifd SOUTH_ROUTE
    ifnd MOTION_DEMO
misplaced_belt:
        dc.b    18,3,2,-1
    endif
    endif
    ifd LIFT_MIDDLE
spare_belts:
        dc.b    27,3,0,28,3,0,-1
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
