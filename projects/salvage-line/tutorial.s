; Tutorial rules. The pad positions and the flow graph use row-major indices.
; Chapter 8 of the Hardware Reference Manual covers JOY0DAT and CIAAPRA.
JOY0DAT     equ $00a
CIAAPRA     equ $bfe001
CELL_COUNT  equ 24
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
WORLD_TOOLS equ 7                       ; the world adds the workshop
YARD_TOOLS  equ 4
YARD_CELLS  equ 40
MESSAGE_BYTES equ PLANES*14*32
TILE_COUNT  equ TOOL_COUNT*2
MESSAGE_COUNT equ 1+TOOL_COUNT*2+YARD_TOOLS
DIGIT_COUNT equ 7
CURSOR_X    equ YARD_X+32
CURSOR_Y    equ TOOL_Y-6
; The building list (see the state block below).
LIST_SIZE   equ 64                      ; the most buildings in the list
LIST_FIELDS equ 12                      ; byte fields, before b_cell
LIST_BYTES  equ (LIST_FIELDS+2)*LIST_SIZE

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
        bsr     update_hover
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
        cmpi.w  #WORLD_TOOLS*TOOL_WIDTH,d2
        bcc.s   .outside
        divu.w  #TOOL_WIDTH,d2
        tst.b   world_mode
        bne.s   .tool
        cmpi.w  #TOOL_COUNT,d2
        bcc.s   .outside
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
        tst.b   world_mode
        bne     click_world
        tst.b   yard_mode
        bne     click_free_yard
        bsr     try_next_yard
        tst.b   yard_mode
        bne     .done
        andi.l  #$ffff,d0
        andi.l  #$ffff,d1
        bsr     tool_at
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
        mulu.w  map_width,d1
        add.w   d1,d0
        bra.s   place_piece
.done:
        rts

; d0 is a yard cell. A pad accepts its matching tool once. The part
; becomes a building in the list.
place_piece:
        lea     blueprint,a0
        movea.l map_occupancy,a1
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
        cmpi.w  #LIST_SIZE,building_count
        bcc.s   .done
        subq.b  #1,(a0,d1.w)
        moveq   #0,d2                   ; every tutorial part faces east
        bsr     add_building
        clr.b   placement_error
        st      redraw
.done:
        rts
.wrong_tool:
        move.b  d1,placement_error
        st      redraw
        rts

; Draw the yard, the recommended pad, the palette selection and the status.
paint_yard:
        movea.l map_occupancy,a3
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
        lea     b_type-1,a0             ; the map holds the number plus one
        move.b  (a0,d0.w),d0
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
        screen  141*ROW_BYTES+4,a1
        tst.b   yard_mode
        beq.s   .copy_message
        screen  184*ROW_BYTES+4,a1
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
        screen  142*ROW_BYTES+34,a1
        tst.b   yard_mode
        beq.s   .stock_digit
        screen  185*ROW_BYTES+34,a1
.stock_digit:
        bsr     draw_digit
.goals:
        moveq   #0,d0
        move.b  plastic_total,d0
        screen  21*ROW_BYTES+10,a1
        bsr     draw_digit
        moveq   #0,d0
        move.b  steel_total,d0
        screen  21*ROW_BYTES+34,a1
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
        mulu.w  #TILE_SIZE*ROW_BYTES,d0
        add.w   d1,d0
        screen  YARD_Y*ROW_BYTES+YARD_X/8,a1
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
        lea     ROW_BYTES(a2),a2
        dbra    d3,.row
        lea     SCREEN_PLANE(a1),a1
        dbra    d4,.plane
        rts

draw_edge:
        moveq   #PLANES-1,d1
.plane:
        move.b  (a0)+,d0
        move.b  d0,(a1)
        move.b  d0,1(a1)
        move.b  d0,2(a1)
        move.b  d0,(TILE_SIZE-1)*ROW_BYTES(a1)
        move.b  d0,(TILE_SIZE-1)*ROW_BYTES+1(a1)
        move.b  d0,(TILE_SIZE-1)*ROW_BYTES+2(a1)
        lea     SCREEN_PLANE(a1),a1
        dbra    d1,.plane
        rts

; Mark the selected icon. In the world, an icon that costs more than the
; resources has an amber frame.
paint_palette:
        screen  TOOL_Y*ROW_BYTES+TOOL_X/8,a4
        moveq   #2,d7
.tool:
        tst.b   yard_mode
        beq.s   .colour
        cmpi.w  #YARD_TOOLS+2,d7
        beq.s   .done
.colour:
        cmp.b   active_tool,d7
        beq.s   .selected
        lea     idle_colour,a0
        tst.b   world_mode
        beq.s   .rules
        move.w  d7,d1
        bsr     tool_cost
        lea     idle_colour,a0
        cmp.w   resources,d3
        bhi.s   .short
        cmp.w   resources+2,d4
        bls.s   .rules
.short:
        lea     short_colour,a0
        bra.s   .rules
.selected:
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
        move.b  d0,(TOOL_HEIGHT-1)*ROW_BYTES(a3)
        addq.l  #1,a3
        dbra    d2,.byte
        lea     SCREEN_PLANE(a2),a2
        dbra    d1,.plane
        lea     TOOL_WIDTH/8(a4),a4
        addq.w  #1,d7
        moveq   #TOOL_COUNT+2,d0
        tst.b   world_mode
        beq.s   .last
        moveq   #WORLD_TOOLS+2,d0
.last:
        cmp.w   d0,d7
        bcs     .tool
.done:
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
        lea     ROW_BYTES(a2),a2
        dbra    d1,.row
        lea     SCREEN_PLANE(a1),a1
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
        lea     ROW_BYTES(a2),a2
        dbra    d3,.row
        lea     SCREEN_PLANE(a1),a1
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
        move.w  #199,d6
.tick:
        move.w  d6,-(sp)
        bsr     advance_line
        move.w  (sp)+,d6
        dbra    d6,.tick
        rts
    endif
    endif

        section tutorial_data,DATA
blueprint:
        dc.b    0,0,0,0,0,0,0,0
        dc.b    1,2,3,3,4,3,3,6
        dc.b    0,0,0,0,5,3,3,7
pad_order:
        dc.b    9,10,11,12,13,14,15,20,21,22,23,-1
target_colour:
        dc.b    -1,-1,0,-1                ; palette index 11 (teal)
idle_colour:
        dc.b    0,-1,0,0                  ; palette index 2
short_colour:
        dc.b    -1,0,0,-1                 ; palette index 9 (amber)
; The state block. The check reads it from game_state (amiga.toml).
game_state:
; The terrain of the current map, one byte for each cell, row by row:
; 0 ground, 1 junk pile, 8 rock, and 6 and 7 for the fixed bins of the
; second yard. The tutorial map is 8 x 3 cells, the second yard 8 x 5.
terrain:
        dc.b    0,0,0,0,0,0,0,0
        dc.b    1,0,0,0,0,0,0,0
        dc.b    0,0,0,0,0,0,0,0
        dcb.b   YARD_CELLS-CELL_COUNT,0
; The occupancy map: the building on each cell, plus one. Zero is none.
occupancy:
        dcb.b   YARD_CELLS,0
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
yard_mode:
        dc.b    0
yard_turn:
        dc.b    0
        even
building_count:
        dc.w    0
; The size of the current map in cells, and its two maps. The world will
; use the same code with a 128 x 128 map.
map_width:
        dc.w    8
map_height:
        dc.w    CELL_COUNT/8
map_terrain:
        dc.l    terrain
map_occupancy:
        dc.l    occupancy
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
step_phase:
        dc.b    0
redraw:
        dc.b    0
        even
; The cargo-cost build stores its measurement here.
cost_lines:
        dc.w    0
cost_stamps:
        dc.w    0
; For the check only: the shown pointer sprite's control words, then the
; frames run by the audit build and the frames in which the shown bitmap
; changed while the hidden one was drawn. The word after them is unused.
pointer_words:
        dc.l    0
audit_frames:
        dc.w    0
audit_bad:
        dc.w    0
unused_word:
        dc.w    0
; The simulation: steps run by the software interrupt, steps that ran
; while a picture held the state, frames it counted, pictures drawn.
step_count:
        dc.w    0
torn:
        dc.w    0
sim_frames:
        dc.w    0
pictures:
        dc.w    0
step_lines:                     ; the longest step, in raster lines
        dc.w    0
; The building list: the placed buildings and the fixed bins, numbered
; from 0 to building_count - 1. Lift moves the last building into the
; free entry, so the list has no gaps, and every entry after the list is
; zero. Each field is a byte array of LIST_SIZE entries, indexed by the
; building number, so (d8,An,Dn) reads a field in one instruction. The
; fields are LIST_SIZE bytes apart, so one base register reaches four of
; them with an 8-bit displacement. The three slot fields are adjacent, so
; the check reads every slot as one region.
b_type:                         ; 2 gatherer to 7 steel bin (rates.s)
        dcb.b   LIST_SIZE,0
b_facing:                       ; output direction, bit 2 = mirrored bend
        dcb.b   LIST_SIZE,0
b_back:                         ; the entry slot, bit 7 = moved this step
        dcb.b   LIST_SIZE,0
b_middle:
        dcb.b   LIST_SIZE,0
b_front:                        ; the exit slot
        dcb.b   LIST_SIZE,0
b_entry_dir:                    ; the side that the back item came from
        dcb.b   LIST_SIZE,0
b_entry_wait:                   ; steps until it accepts the next item
        dcb.b   LIST_SIZE,0
b_exit_wait:                    ; steps until it sends the next item
        dcb.b   LIST_SIZE,0
b_stall:                        ; -1 when its port has no valid connection
        dcb.b   LIST_SIZE,0
b_done:                         ; set when its slots are final for this step
        dcb.b   LIST_SIZE,0
b_column:
        dcb.b   LIST_SIZE,0
b_row:
        dcb.b   LIST_SIZE,0
b_cell:                         ; row x map_width + column, one word each
        dcb.w   LIST_SIZE,0
; The resources available in the world: plastic, then steel.
resources:
        dc.w    0,0
; The parts that the workshops made: frames, casings and motors.
parts:
        dc.b    0,0,0
        even
