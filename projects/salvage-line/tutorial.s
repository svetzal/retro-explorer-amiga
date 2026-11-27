; Tutorial rules. The pad positions and the flow graph use row-major indices.
; Chapter 8 of the Hardware Reference Manual covers JOY0DAT and CIAAPRA.
JOY0DAT     equ $00a
CIAAPRA     equ $bfe001
CELL_COUNT  equ 24
GATHER_CELL equ 9
SORTER_CELL equ 12
BEND_CELL   equ 20
GOAL        equ 3
SCRAP       equ 1
PLASTIC     equ 2
STEEL       equ 3
TILE_SIZE   equ 24
TILE_BYTES  equ PLANES*TILE_SIZE*(TILE_SIZE/8)
YARD_X      equ 64
YARD_Y      equ 62
TOOL_X      equ 16
TOOL_Y      equ 161
TOOL_HEIGHT equ 16
TOOL_WIDTH  equ 24
TOOL_COUNT  equ 6
YARD_TOOLS  equ 4
YARD_CELLS  equ 40
MESSAGE_BYTES equ PLANES*14*32
TILE_COUNT  equ TOOL_COUNT*2
MESSAGE_COUNT equ 1+TOOL_COUNT*2+YARD_TOOLS
DIGIT_COUNT equ 7
CURSOR_X    equ YARD_X+32
CURSOR_Y    equ TOOL_Y-6

init_tutorial:
        move.w  JOY0DAT(a5),old_mouse
        rts

; Mouse counters wrap as bytes. Accumulate each count as half a screen pixel.
read_mouse:
        move.w  JOY0DAT(a5),d0
        move.w  old_mouse,d1
        move.w  d0,old_mouse
        move.w  d0,d2
        sub.b   d1,d2
        ext.w   d2
        add.w   mouse_x_half,d2
        move.w  #317*2,d3
        bsr.s   clamp_mouse
        move.w  d2,mouse_x_half
        lsr.w   #1,d2
        move.w  d2,mouse_x
        lsr.w   #8,d0
        lsr.w   #8,d1
        move.w  d0,d2
        sub.b   d1,d2
        ext.w   d2
        add.w   mouse_y_half,d2
        move.w  #197*2,d3
        bsr.s   clamp_mouse
        move.w  d2,mouse_y_half
        lsr.w   #1,d2
        move.w  d2,mouse_y
        bsr.s   update_hover
        btst    #6,CIAAPRA
        beq.s   .pressed
        clr.b   button_down
        rts
.pressed:
        tst.b   button_down
        bne     .done
        st      button_down
        move.w  mouse_x,d0
        move.w  mouse_y,d1
        bsr     click_screen
.done:
        rts

clamp_mouse:
        cmpi.w  #2*2,d2
        bge.s   .upper
        moveq   #2*2,d2
.upper:
        cmp.w   d3,d2
        ble.s   .ok
        move.w  d3,d2
.ok:
        rts

; d0/d1 are screen coordinates. Return the tool ID in d2, or zero.
tool_at:
        moveq   #0,d2
        move.w  d1,d3
        subi.w  #TOOL_Y,d3
        cmpi.w  #TOOL_HEIGHT,d3
        bcc.s   .done
        move.w  d0,d2
        subi.w  #TOOL_X,d2
        cmpi.w  #TOOL_COUNT*TOOL_WIDTH,d2
        bcc.s   .outside
        divu.w  #TOOL_WIDTH,d2
        tst.b   yard_mode
        beq.s   .tool
        cmpi.w  #YARD_TOOLS,d2
        bcc.s   .outside
.tool:
        addq.b  #2,d2
        rts
.outside:
        moveq   #0,d2
.done:
        rts

update_hover:
        move.w  mouse_x,d0
        move.w  mouse_y,d1
        bsr.s   tool_at
        cmp.b   hover_tool,d2
        beq.s   .done
        move.b  d2,hover_tool
        st      redraw
.done:
        rts

click_screen:
        tst.b   yard_mode
        bne     click_free_yard
        bsr     try_next_yard
        tst.b   yard_mode
        bne     .done
        andi.l  #$ffff,d0
        andi.l  #$ffff,d1
        bsr.s   tool_at
        tst.b   d2
        beq.s   .yard
        move.b  d2,active_tool
        clr.b   placement_error
        st      redraw
        rts
.yard:
        subi.w  #YARD_X,d0
        cmpi.w  #8*TILE_SIZE,d0
        bcc.s   .done
        subi.w  #YARD_Y,d1
        cmpi.w  #3*TILE_SIZE,d1
        bcc.s   .done
        divu.w  #TILE_SIZE,d0
        divu.w  #TILE_SIZE,d1
        lsl.w   #3,d1
        add.w   d1,d0
        bra.s   place_piece
.done:
        rts

; d0 is a yard cell. A pad accepts its matching tool once.
place_piece:
        lea     blueprint,a0
        lea     buildings,a1
        move.b  (a0,d0.w),d1
        cmpi.b  #2,d1
        bcs.s   .done
        tst.b   (a1,d0.w)
        bne     .done
        cmp.b   active_tool,d1
        bne.s   .wrong_tool
        andi.w  #$ff,d1
        lea     inventory-2,a0
        tst.b   (a0,d1.w)
        beq.s   .done
        subq.b  #1,(a0,d1.w)
        move.b  d1,(a1,d0.w)
        clr.b   placement_error
        st      redraw
.done:
        rts
.wrong_tool:
        move.b  d1,placement_error
        st      redraw
        rts

; Process destinations before sources. Each new packet moves once per tick.
advance_line:
        tst.b   yard_mode
        bne     advance_yard
        cmpi.b  #GOAL,plastic_total
        bne.s   .run
        cmpi.b  #GOAL,steel_total
        beq     .done
.run:
        bsr     tick_rates
        lea     buildings,a0
        lea     items,a1
        lea     exits,a2
        moveq   #CELL_COUNT-1,d7
.cell:
        move.b  (a1,d7.w),d1
        beq   .next
        move.b  (a0,d7.w),d2
        cmpi.b  #6,d2
        beq.s   .plastic_bin
        cmpi.b  #7,d2
        beq     .steel_bin
        moveq   #0,d0
        move.b  (a2,d7.w),d0
        cmpi.b  #$ff,d0
        beq     .next
        cmpi.w  #SORTER_CELL,d7
        bne.s   .transfer
        move.b  sorter_output,d1
        cmpi.b  #STEEL,d1
        bne.s   .transfer
        moveq   #BEND_CELL,d0
.transfer:
        tst.b   (a0,d0.w)
        beq.s   .next
        tst.b   (a1,d0.w)
        bne.s   .next
        bsr     transfer_ready
        bne.s   .next
        move.b  d1,(a1,d0.w)
        clr.b   (a1,d7.w)
        moveq   #2,d3                  ; west input
        move.w  d0,d4
        sub.w   d7,d4
        cmpi.w  #1,d4
        beq.s   .arrival
        moveq   #3,d3                  ; north input on the steel bend
.arrival:
        lea     cargo_entry,a3
        move.b  d3,(a3,d0.w)
        lea     cargo_age,a3
        clr.b   (a3,d0.w)
        cmpi.w  #SORTER_CELL,d7
        bne.s   .next
        eori.b  #1,sorter_output
        bra.s   .next
.plastic_bin:
        cmpi.b  #PLASTIC,d1
        bne.s   .next
        clr.b   (a1,d7.w)
        cmpi.b  #GOAL,plastic_total
        bcc.s   .next
        addq.b  #1,plastic_total
        bra.s   .next
.steel_bin:
        cmpi.b  #STEEL,d1
        bne.s   .next
        clr.b   (a1,d7.w)
        cmpi.b  #GOAL,steel_total
        bcc.s   .next
        addq.b  #1,steel_total
.next:
        dbra    d7,.cell
        tst.b   GATHER_CELL(a0)
        beq.s   .done
        tst.b   GATHER_CELL(a1)
        bne     .done
        move.b  #SCRAP,GATHER_CELL(a1)
        move.b  #CARGO_CENTRE,cargo_entry+GATHER_CELL
        clr.b   cargo_age+GATHER_CELL
.done:
        rts

; Draw the yard, the recommended pad, the palette selection and the status.
paint_yard:
        lea     buildings,a3
        lea     blueprint,a6
        lea     pad_order,a2
        move.l  a2,-(sp)
.cell:
        move.l  (sp),a2
        moveq   #0,d7
        move.b  (a2)+,d7
        bmi.s   .field_done
        move.l  a2,(sp)
        moveq   #0,d0
        move.b  (a3,d7.w),d0
        beq.s   .blueprint
        subq.w  #2,d0
        bra.s   .tile
.blueprint:
        move.b  (a6,d7.w),d0
        addi.w  #TOOL_COUNT-2,d0
.tile:
        mulu.w  #TILE_BYTES,d0
        lea     tiles,a0
        adda.l  d0,a0
        move.w  d7,d0
        bsr     cell_address
        bsr     copy_tile
        bra.s   .cell
.field_done:
        addq.l  #4,sp

        lea     pad_order,a2
.next_target:
        moveq   #0,d0
        move.b  (a2)+,d0
        bmi.s   paint_status
        tst.b   (a3,d0.w)
        bne.s   .next_target
        bsr     cell_address
        lea     target_colour,a0
        bsr     draw_edge
        ; Fall through to the shared HUD.
paint_status:
        moveq   #0,d0
        move.b  hover_tool,d0
        beq.s   .placement
        move.w  d0,d6
        addq.w  #5,d6
        tst.b   yard_mode
        beq.s   .message
        addq.w  #TOOL_COUNT,d6
        bra.s   .message
.placement:
        moveq   #0,d6
        move.b  placement_error,d0
        beq.s   .message
        move.w  d0,d6
        subq.w  #1,d6
.message:
        bsr     paint_palette
        mulu.w  #MESSAGE_BYTES,d6
        lea     messages,a0
        adda.l  d6,a0
        lea     planes+141*40+4,a1
        tst.b   yard_mode
        beq.s   .copy_message
        lea     planes+184*40+4,a1
        tst.w   d6
        bne.s   .copy_message
        lea     blank_message,a0
.copy_message:
        moveq   #8,d0
        moveq   #14,d1
        bsr     copy_block
        moveq   #0,d0
        move.b  hover_tool,d0
        beq.s   .goals
        lea     inventory-2,a0
        move.b  (a0,d0.w),d0
        lea     planes+142*40+34,a1
        tst.b   yard_mode
        beq.s   .stock_digit
        lea     planes+185*40+34,a1
.stock_digit:
        bsr     draw_digit
.goals:
        moveq   #0,d0
        move.b  plastic_total,d0
        lea     planes+21*40+10,a1
        bsr     draw_digit
        moveq   #0,d0
        move.b  steel_total,d0
        lea     planes+21*40+34,a1
        bsr     draw_digit
        tst.b   yard_mode
        bne     paint_yard_controls
        bra     paint_next_yard

; Locate the top left byte of cell d0 in plane 0.
cell_address:
        move.w  d0,d1
        andi.w  #7,d1
        mulu.w  #TILE_SIZE/8,d1
        lsr.w   #3,d0
        mulu.w  #TILE_SIZE*40,d0
        add.w   d1,d0
        lea     planes+YARD_Y*40+YARD_X/8,a1
        adda.w  d0,a1
        rts

; Odd tile columns start on odd byte addresses.
copy_tile:
        moveq   #PLANES-1,d4
.plane:
        move.l  a1,a2
        moveq   #TILE_SIZE-1,d3
.row:
        move.b  (a0)+,(a2)
        move.b  (a0)+,1(a2)
        move.b  (a0)+,2(a2)
        lea     40(a2),a2
        dbra    d3,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d4,.plane
        rts

draw_edge:
        moveq   #PLANES-1,d1
.plane:
        move.b  (a0)+,d0
        move.b  d0,(a1)
        move.b  d0,1(a1)
        move.b  d0,2(a1)
        move.b  d0,(TILE_SIZE-1)*40(a1)
        move.b  d0,(TILE_SIZE-1)*40+1(a1)
        move.b  d0,(TILE_SIZE-1)*40+2(a1)
        lea     PLANE_BYTES(a1),a1
        dbra    d1,.plane
        rts

; Mark the selected icon.
paint_palette:
        lea     planes+TOOL_Y*40+TOOL_X/8,a4
        moveq   #2,d7
.tool:
        tst.b   yard_mode
        beq.s   .colour
        cmpi.w  #YARD_TOOLS+2,d7
        beq.s   .done
.colour:
        lea     idle_colour,a0
        cmp.b   active_tool,d7
        bne.s   .rules
        lea     target_colour,a0
.rules:
        move.l  a4,a2
        moveq   #PLANES-1,d1
.plane:
        move.b  (a0)+,d0
        moveq   #TOOL_WIDTH/8-1,d2
        move.l  a2,a3
.byte:
        move.b  d0,(a3)
        move.b  d0,(TOOL_HEIGHT-1)*40(a3)
        addq.l  #1,a3
        dbra    d2,.byte
        lea     PLANE_BYTES(a2),a2
        dbra    d1,.plane
        lea     TOOL_WIDTH/8(a4),a4
        addq.w  #1,d7
        cmpi.w  #TOOL_COUNT+2,d7
        bcs.s   .tool
.done:
        rts

; Toggle a five-pixel crosshair at the mouse position. Call again to erase it.
draw_pointer:
        move.w  mouse_x,d0
        subq.w  #2,d0
        move.w  d0,d1
        andi.w  #7,d1
        lsr.w   #3,d0
        move.w  mouse_y,d2
        subq.w  #2,d2
        mulu.w  #40,d2
        add.w   d0,d2
        lea     planes,a1
        adda.w  d2,a1
        moveq   #PLANES-1,d4
.plane:
        move.l  a1,a2
        lea     pointer_rows,a0
        moveq   #4,d3
.row:
        move.w  (a0)+,d2
        lsr.w   d1,d2
        tst.b   d2
        beq.s   .first_byte
        eor.b   d2,1(a2)
.first_byte:
        lsr.w   #8,d2
        eor.b   d2,(a2)
        lea     40(a2),a2
        dbra    d3,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d4,.plane
        rts

draw_digit:
        mulu.w  #48,d0
        lea     digits,a0
        adda.w  d0,a0
        moveq   #PLANES-1,d0
.plane:
        moveq   #11,d1
        move.l  a1,a2
.row:
        move.b  (a0)+,(a2)
        lea     40(a2),a2
        dbra    d1,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d0,.plane
        rts

; Copy d0 longwords by d1 rows in each plane. The source has no row padding.
copy_block:
        moveq   #PLANES-1,d4
.plane:
        move.l  a1,a2
        move.w  d1,d3
        subq.w  #1,d3
.row:
        move.l  a2,d5
        move.w  d0,d2
        subq.w  #1,d2
.word:
        move.l  (a0)+,(a2)+
        dbra    d2,.word
        move.l  d5,a2
        lea     40(a2),a2
        dbra    d3,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d4,.plane
        rts

    ifd TEST_LINE
; Check only. Select each tool and click its pad via the screen handler.
test_line:
    ifd HOVER_TOOL
        move.w  #TOOL_X+TOOL_WIDTH*2+8,mouse_x
        move.w  #TOOL_Y+8,mouse_y
        bra     update_hover
    else
        move.w  #TOOL_X+TOOL_WIDTH,d0    ; select the straight belt
        move.w  #TOOL_Y,d1
        bsr     click_screen
        move.w  #YARD_X+TILE_SIZE,d0
        moveq   #YARD_Y+TILE_SIZE,d1
        bsr     click_screen              ; reject the belt on the gatherer pad
    ifd WRONG_TOOL
        rts
    endif
        lea     pad_order,a4
.place:
        moveq   #0,d7
        move.b  (a4)+,d7
        bmi.s   .placed
    ifd MISSING_BEND
        cmpi.w  #BEND_CELL,d7
        beq.s   .place
    endif
        lea     blueprint,a0
        moveq   #0,d0
        move.b  (a0,d7.w),d0
        subq.w  #2,d0
        mulu.w  #TOOL_WIDTH,d0
        addi.w  #TOOL_X,d0
        move.w  #TOOL_Y,d1
        bsr     click_screen
        move.w  d7,d0
        andi.w  #7,d0
        mulu.w  #TILE_SIZE,d0
        addi.w  #YARD_X,d0
        move.w  d7,d1
        lsr.w   #3,d1
        mulu.w  #TILE_SIZE,d1
        addi.w  #YARD_Y,d1
        movem.w d0-d1,-(sp)
        bsr     click_screen
        movem.w (sp)+,d0-d1
        bsr     click_screen              ; an occupied pad uses no more stock
        bra.s   .place
.placed:
        moveq   #63,d6
.tick:
        bsr     advance_line
        dbra    d6,.tick
        rts
    endif
    endif

        section tutorial_data,DATA
blueprint:
        dc.b    0,0,0,0,0,0,0,0
        dc.b    1,2,3,3,4,3,3,6
        dc.b    0,0,0,0,5,3,3,7
exits:
        dc.b    $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff
        dc.b    $ff,10,11,12,13,14,15,$ff
        dc.b    $ff,$ff,$ff,$ff,21,22,23,$ff
pad_order:
        dc.b    9,10,11,12,13,14,15,20,21,22,23,-1
target_colour:
        dc.b    -1,-1,0,-1                ; palette index 11 (teal)
idle_colour:
        dc.b    0,-1,0,0                  ; palette index 2
pointer_rows:
        dc.w    $2000,$2000,$f800,$2000,$2000
game_state:
buildings:
        dc.b    0,0,0,0,0,0,0,0
        dc.b    1,0,0,0,0,0,0,0
        dc.b    0,0,0,0,0,0,0,0
plastic_total:
        dc.b    0
steel_total:
        dc.b    0
sorter_output:
        dc.b    PLASTIC
active_tool:
        dc.b    0
placement_error:
        dc.b    0
inventory:
        dc.b    1,6,1,1,1,1
hover_tool:
        dc.b    0
        even
items:
        dcb.b   CELL_COUNT,0
mouse_x:
        dc.w    CURSOR_X
mouse_y:
        dc.w    CURSOR_Y
old_mouse:
        dc.w    0
mouse_x_half:
        dc.w    CURSOR_X*2
mouse_y_half:
        dc.w    CURSOR_Y*2
button_down:
        dc.b    1
timer:
        dc.b    0
redraw:
        dc.b    0
        even
yard_mode:
        dc.b    0
        even
yard_buildings:
        dcb.b   YARD_CELLS,0
yard_facing:
        dcb.b   YARD_CELLS,0
yard_items:
        dcb.b   YARD_CELLS,0
yard_pending:
        dcb.b   YARD_CELLS,0
yard_blocked:
        dcb.b   YARD_CELLS,0
yard_drawn:
        dcb.w   YARD_CELLS,-1
yard_turn:
        dc.b    0
