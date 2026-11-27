; Building in the world: the HUD, clicks on the view and on the HUD, and
; placing and lifting buildings on world cells. The building list, the
; line step and the maps are the same as in the yards (line.s, tutorial.s).
;
; The HUD is screen rows 144-199 (view.s). The palette of six tools is on
; the tool row (TOOL_Y), as in the tutorial. Right of it, the preview shows
; the selected tool and its facing: a click on it, or R, turns the tool.
; Turn and Lift are buttons right of the preview. Above the palette are the
; resources available: the plastic and the steel that the bins received.
; Right of them are the parts that the workshops made (workshop.s).

WORLD_PREVIEW_X equ 192
WORLD_PREVIEW_Y equ 157
WORLD_TURN_X    equ 224
WORLD_TURN_Y    equ 161
WORLD_LIFT_X    equ 224
WORLD_LIFT_Y    equ 180
PLASTIC_DIGITS_X equ 64                 ; after the PLASTIC label of the HUD art
STEEL_DIGITS_X  equ 152                 ; after the STEEL label
PARTS_DIGITS_X  equ 200                 ; after the F label; C and M follow
PARTS_SPACING   equ 32

        section code,CODE

; d0/d1 are screen coordinates.
click_world:
        andi.l  #$ffff,d0
        andi.l  #$ffff,d1
        cmpi.w  #VIEW_HEIGHT,d1
        bcs     .view
        bsr     tool_at
        tst.b   d2
        beq.s   .buttons
        move.b  d2,active_tool
        clr.b   yard_turn
        bra     .refresh
.buttons:
        lea     .turn_box,a0
        bsr     .inside
        beq.s   .turn
        lea     .preview_box,a0
        bsr     .inside
        beq.s   .turn
        lea     .lift_box,a0
        bsr     .inside
        bne     .done
        cmpi.b  #-1,active_tool
        beq.s   .cancel
        st      active_tool             ; lift mode
        bra     .refresh
.cancel:
        clr.b   active_tool
        bra     .refresh
.turn:
        tst.b   active_tool
        ble     .done
        addq.b  #1,yard_turn
        moveq   #3,d0
        cmpi.b  #5,active_tool
        bne.s   .limit
        moveq   #7,d0                   ; a bend has four mirrored facings too
.limit:
        and.b   d0,yard_turn
        cmpi.b  #WORKSHOP,active_tool
        bne     .refresh
        cmpi.b  #3,yard_turn
        bcs     .refresh
        clr.b   yard_turn               ; a workshop has three parts
        bra     .refresh
.view:
        add.w   view_x,d0
        add.w   view_y,d1
        divu.w  #TILE_SIZE,d0
        divu.w  #TILE_SIZE,d1
        lsl.w   #7,d1                   ; WORLD_SIZE = 128
        add.w   d1,d0                   ; d0 = cell
        moveq   #0,d1
        move.b  active_tool,d1
        bmi.s   .lift
        beq     .done
        movea.l map_terrain,a1
        tst.b   (a1,d0.w)
        bne     .done                   ; a pile or a rock
        movea.l map_occupancy,a1
        tst.b   (a1,d0.w)
        bne     .done
        bsr     tool_cost
    ifnd NO_AFFORD
        cmp.w   resources,d3
        bhi     .done                   ; not enough plastic
        cmp.w   resources+2,d4
        bhi     .done                   ; not enough steel
    endif
        cmpi.w  #LIST_SIZE,building_count
        bcc     .done
    ifnd NO_COST
        sub.w   d3,resources
        sub.w   d4,resources+2
    endif
        moveq   #0,d2
        move.b  yard_turn,d2
        bsr     add_building
        bsr     queue_cell
        bra.s   .refresh
.lift:
        movea.l map_occupancy,a1
        moveq   #0,d1
        move.b  (a1,d0.w),d1
        beq.s   .done
        bsr     queue_cell
        subq.w  #1,d1
        lea     b_type,a0
        move.w  d1,-(sp)                ; the building number
        moveq   #0,d2
        move.b  (a0,d1.w),d2
        move.w  d2,d1                   ; the building's tool
        bsr     tool_cost
        lea     resources,a0            ; return the full cost
        bsr     .refund
        move.w  d4,d3
        lea     resources+2,a0
        bsr     .refund
        move.w  (sp)+,d1
        move.w  d1,d0
        bsr     remove_building
.refresh:
        st      redraw
.done:
        rts
; a0 = a resource, d3 = an amount to add. Stop at MAX_RESOURCE.
.refund:
        add.w   (a0),d3
        cmpi.w  #MAX_RESOURCE,d3
        bls.s   .keep
        move.w  #MAX_RESOURCE,d3
.keep:
        move.w  d3,(a0)
        rts
; a0 = a box: left, top, right, bottom (exclusive). Z set when d0/d1 is
; inside.
.inside:
        cmp.w   (a0)+,d0
        bcs.s   .out
        cmp.w   (a0)+,d1
        bcs.s   .out
        cmp.w   (a0)+,d0
        bcc.s   .out
        cmp.w   (a0)+,d1
        bcc.s   .out
        moveq   #0,d2                   ; Z set
        rts
.out:
        moveq   #1,d2                   ; Z clear
        rts
.turn_box:
        dc.w    WORLD_TURN_X,WORLD_TURN_Y,WORLD_TURN_X+64,WORLD_TURN_Y+16
.preview_box:
        dc.w    WORLD_PREVIEW_X,WORLD_PREVIEW_Y,WORLD_PREVIEW_X+TILE_SIZE
        dc.w    WORLD_PREVIEW_Y+TILE_SIZE
.lift_box:
        dc.w    WORLD_LIFT_X,WORLD_LIFT_Y,WORLD_LIFT_X+64,WORLD_LIFT_Y+16

; d1 = a tool (2 to 7). Return its cost: d3 = plastic, d4 = steel.
tool_cost:
        lea     world_costs-4,a0
        move.w  d1,d3
        add.w   d3,d3
        adda.w  d3,a0
        moveq   #0,d3
        move.b  (a0)+,d3
        moveq   #0,d4
        move.b  (a0),d4
        rts

; d0 = an amount, a1 = the screen byte of its first digit. Draw four
; digits, the last digit first.
draw_resource:
        moveq   #4,d2
; d2 = the number of digits.
draw_number:
        andi.l  #$ffff,d0
        adda.w  d2,a1
        subq.w  #1,d2
.digit:
        divu.w  #10,d0
        swap    d0                      ; the remainder: this digit
        subq.l  #1,a1
        movem.l d0/d2/a1,-(sp)
        mulu.w  #PLANES*12,d0
        lea     world_digits,a0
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
        movem.l (sp)+,d0/d2/a1
        clr.w   d0
        swap    d0                      ; the quotient: the digits that remain
        dbra    d2,.digit
        rts

; R in the world: a click on Turn.
turn_world:
        move.w  #WORLD_TURN_X+8,d0
        move.w  #WORLD_TURN_Y+8,d1
        bra     click_world

; Paint the changing parts of the HUD into the hidden screen: the palette
; marks, the preview and the buttons.
paint_world_hud:
        move.w  resources,d0
        screen  HUD_FIRST*ROW_BYTES+PLASTIC_DIGITS_X/8,a1
        bsr     draw_resource
        move.w  resources+2,d0
        screen  HUD_FIRST*ROW_BYTES+STEEL_DIGITS_X/8,a1
        bsr     draw_resource
        moveq   #0,d5
.part:
        lea     parts,a0
        moveq   #0,d0
        move.b  (a0,d5.w),d0
        move.w  d5,d1
        mulu.w  #PARTS_SPACING/8,d1
        screen  HUD_FIRST*ROW_BYTES+PARTS_DIGITS_X/8,a1
        adda.w  d1,a1
        moveq   #2,d2
        bsr     draw_number
        addq.w  #1,d5
        cmpi.w  #3,d5
        bcs.s   .part
        bsr     paint_palette
        lea     yard_buttons+BUTTON_BYTES,a0
        screen  WORLD_TURN_Y*ROW_BYTES+WORLD_TURN_X/8,a1
        bsr     copy_yard_button
        lea     yard_buttons+BUTTON_BYTES*2,a0
        cmpi.b  #-1,active_tool
        bne.s   .lift
        lea     yard_buttons+BUTTON_BYTES*3,a0
.lift:
        screen  WORLD_LIFT_Y*ROW_BYTES+WORLD_LIFT_X/8,a1
        bsr     copy_yard_button
        moveq   #0,d0
        move.b  active_tool,d0
        ble.s   .blank
        cmpi.b  #WORKSHOP,d0
        beq.s   .workshop
        cmpi.b  #6,d0
        bcc.s   .bin
        moveq   #0,d1
        move.b  yard_turn,d1
        bsr     free_tile_index
        bsr     free_tile_source
        bra.s   .preview
.workshop:
        moveq   #0,d0
        move.b  yard_turn,d0
        mulu.w  #TILE_BYTES,d0
        lea     workshop_previews,a0
        adda.l  d0,a0
        bra.s   .preview
.bin:
        subq.w  #2,d0                   ; the tutorial tiles: tool 2 is first
        mulu.w  #TILE_BYTES,d0
        lea     tiles,a0
        adda.l  d0,a0
        bra.s   .preview
.blank:
        moveq   #GROUND_TILE+1,d0
        bsr     free_tile_source
.preview:
        screen  WORLD_PREVIEW_Y*ROW_BYTES+WORLD_PREVIEW_X/8,a1
        bra     copy_tile

    ifd WORLD_BUILD
; For the check only: build the tutorial line beside the pile at world
; cell (89, 72) with clicks, as a player does. Each entry: column and row
; from the pile, palette slot (0: Lift), and turns. A spare belt is placed,
; then lifted.
BUILD_PILE_X equ 89
BUILD_PILE_Y equ 72
BUILD_VIEW_X equ BUILD_PILE_X*TILE_SIZE-36
BUILD_VIEW_Y equ BUILD_PILE_Y*TILE_SIZE-28

world_build_view:
        move.w  #BUILD_VIEW_X,view_x
        move.w  #BUILD_VIEW_Y,view_y
        rts

world_build:
        lea     build_script,a6
.entry:
        moveq   #0,d4
        move.b  (a6)+,d4                ; column from the pile
        bmi.s   .done
        moveq   #0,d5
        move.b  (a6)+,d5                ; row from the pile
        moveq   #0,d0
        move.b  (a6)+,d0                ; slot
        moveq   #0,d6
        move.b  (a6)+,d6                ; turns
        tst.w   d0
        bne.s   .slot
        move.w  #WORLD_LIFT_X+8,d0
        move.w  #WORLD_LIFT_Y+8,d1
        bra.s   .pick
.slot:
        subq.w  #1,d0
        mulu.w  #TOOL_WIDTH,d0
        addi.w  #TOOL_X+8,d0
        move.w  #TOOL_Y+8,d1
.pick:
        movem.l d4-d6/a6,-(sp)
        bsr     click_world
        movem.l (sp)+,d4-d6/a6
        bra.s   .turns
.turn:
        movem.l d4-d6/a6,-(sp)
        bsr     turn_world
        movem.l (sp)+,d4-d6/a6
.turns:
        dbra    d6,.turn
        move.w  d4,d0                   ; the cell's centre on the screen
        addi.w  #BUILD_PILE_X,d0
        mulu.w  #TILE_SIZE,d0
        addi.w  #TILE_SIZE/2,d0
        sub.w   view_x,d0
        move.w  d5,d1
        addi.w  #BUILD_PILE_Y,d1
        mulu.w  #TILE_SIZE,d1
        addi.w  #TILE_SIZE/2,d1
        sub.w   view_y,d1
        movem.l a6,-(sp)
        bsr     click_world
        movem.l (sp)+,a6
        bra.s   .entry
.done:
        rts

build_script:
        dc.b    1,0,1,0                 ; gatherer, its back to the pile
        dc.b    2,0,2,0                 ; belts east
        dc.b    3,0,2,0
        dc.b    4,0,3,0                 ; sorter: plastic east, steel south
        dc.b    5,0,2,0
        dc.b    6,0,2,0
        dc.b    7,0,5,0                 ; plastic bin
        dc.b    4,1,4,0                 ; bend: from the north, out east
        dc.b    5,1,2,0
        dc.b    6,1,2,0
        dc.b    7,1,6,0                 ; steel bin
        dc.b    2,1,2,2                 ; a spare belt, turned twice
        dc.b    2,1,0,0                 ; Lift, then the spare belt
    ifd WORLD_WORKSHOPS
        dc.b    1,1,7,0                 ; a workshop for frames
        dc.b    3,1,7,2                 ; a workshop for motors: two turns
    endif
        dc.b    -1
        even
    endif
