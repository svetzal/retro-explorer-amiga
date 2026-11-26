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

init_tutorial:
        move.w  JOY0DAT(a5),old_mouse
        rts

; Mouse counters wrap as bytes. Each signed delta is added to a yard coordinate.
read_mouse:
        move.w  JOY0DAT(a5),d0
        move.w  old_mouse,d1
        move.w  d0,old_mouse
        move.w  d0,d2
        sub.b   d1,d2
        ext.w   d2
        add.w   mouse_x,d2
        move.w  #255,d3
        bsr.s   clamp_mouse
        move.w  d2,mouse_x
        lsr.w   #5,d2
        move.w  d2,d4
        lsr.w   #8,d0
        lsr.w   #8,d1
        move.w  d0,d2
        sub.b   d1,d2
        ext.w   d2
        add.w   mouse_y,d2
        moveq   #95,d3
        bsr.s   clamp_mouse
        move.w  d2,mouse_y
        lsr.w   #5,d2
        lsl.w   #3,d2
        add.w   d2,d4
        cmp.b   cursor,d4
        beq.s   .button
        move.b  d4,cursor
        st      redraw
.button:
        btst    #6,CIAAPRA
        beq.s   .pressed
        clr.b   button_down
        rts
.pressed:
        tst.b   button_down
        bne.s   .done
        st      button_down
        move.w  d4,d0
        bsr.s   place_piece
.done:
        rts

clamp_mouse:
        tst.w   d2
        bpl.s   .upper
        moveq   #0,d2
.upper:
        cmp.w   d3,d2
        ble.s   .ok
        move.w  d3,d2
.ok:
        rts

; d0 is the cursor cell. An open pad supplies the building type.
place_piece:
        lea     blueprint,a0
        lea     buildings,a1
        move.b  (a0,d0.w),d1
        cmpi.b  #2,d1
        bcs.s   .done
        tst.b   (a1,d0.w)
        bne.s   .done
        move.b  d1,(a1,d0.w)
        st      redraw
.done:
        rts

; Process destinations before sources. Each new packet moves once per tick.
advance_line:
        cmpi.b  #GOAL,plastic_total
        bne.s   .run
        cmpi.b  #GOAL,steel_total
        beq     .done
.run:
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
        beq.s   .steel_bin
        moveq   #0,d0
        move.b  (a2,d7.w),d0
        cmpi.b  #$ff,d0
        beq.s   .next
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
        move.b  d1,(a1,d0.w)
        clr.b   (a1,d7.w)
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
        bne.s   .done
        move.b  #SCRAP,GATHER_CELL(a1)
.done:
        rts

; Draw tile images, the target, the cursor and the live status fields.
paint_yard:
        lea     buildings,a3
        lea     items,a4
        lea     blueprint,a6
        moveq   #0,d7
.cell:
        moveq   #0,d0
        move.b  (a3,d7.w),d0
        bne.s   .style
        move.b  (a6,d7.w),d0
        beq.s   .style
        addq.w  #8,d0
.style:
        lsl.w   #2,d0
        add.b   (a4,d7.w),d0
        lsl.l   #8,d0
        add.l   d0,d0
        lea     tiles,a0
        adda.l  d0,a0
        move.w  d7,d0
        bsr     cell_address
        moveq   #1,d0
        moveq   #32,d1
        bsr     copy_block
        addq.w  #1,d7
        cmpi.w  #CELL_COUNT,d7
        bcs.s   .cell

        lea     pad_order,a2
.next_target:
        moveq   #0,d0
        move.b  (a2)+,d0
        bmi.s   .all_placed
        tst.b   (a3,d0.w)
        bne.s   .next_target
        moveq   #0,d6
        move.b  (a6,d0.w),d6
        subq.w  #2,d6
        bsr     cell_address
        lea     target_colour,a0
        bsr     draw_edge
        bra.s   .cursor
.all_placed:
        moveq   #6,d6
        cmpi.b  #GOAL,plastic_total
        bne.s   .cursor
        cmpi.b  #GOAL,steel_total
        bne.s   .cursor
        addq.w  #1,d6
.cursor:
        moveq   #0,d0
        move.b  cursor,d0
        bsr     cell_address
        lea     cursor_colour,a0
        bsr     draw_edge

        lsl.l   #8,d6
        lsl.l   #3,d6
        lea     messages,a0
        adda.l  d6,a0
        lea     planes+169*40+4,a1
        moveq   #8,d0
        moveq   #16,d1
        bsr     copy_block

        moveq   #0,d0
        move.b  plastic_total,d0
        lea     planes+24*40+27,a1
        bsr.s   draw_digit
        moveq   #0,d0
        move.b  steel_total,d0
        lea     planes+24*40+35,a1
        bra.s   draw_digit

; Locate the top left longword of cell d0 in plane 0.
cell_address:
        move.w  d0,d1
        andi.w  #7,d1
        lsl.w   #2,d1
        lsr.w   #3,d0
        mulu.w  #32*40,d0
        add.w   d1,d0
        lea     planes+48*40,a1
        adda.w  d0,a1
        rts

; Draw thin top and bottom edges using one longword per plane.
draw_edge:
        moveq   #PLANES-1,d1
.plane:
        move.l  (a0)+,d0
        move.l  d0,(a1)
        move.l  d0,31*40(a1)
        lea     PLANE_BYTES(a1),a1
        dbra    d1,.plane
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
; Check only. Exercise placement and production with deterministic ticks.
test_line:
        moveq   #0,d0                    ; clicking an empty cell does nothing
        bsr     place_piece
        lea     pad_order,a2
.place:
        moveq   #0,d0
        move.b  (a2)+,d0
        bmi.s   .placed
    ifd MISSING_BEND
        cmpi.w  #BEND_CELL,d0
        beq.s   .place
    endif
        bsr     place_piece
        bra.s   .place
.placed:
        moveq   #31,d6
.tick:
        bsr     advance_line
        dbra    d6,.tick
        rts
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
        dc.l    -1,-1,0,-1                ; palette index 11 (teal)
cursor_colour:
        dc.l    -1,-1,-1,-1               ; palette index 15 (white)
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
cursor:
        dc.b    GATHER_CELL
items:
        dcb.b   CELL_COUNT,0
mouse_x:
        dc.w    48
mouse_y:
        dc.w    48
old_mouse:
        dc.w    0
button_down:
        dc.b    1
timer:
        dc.b    0
redraw:
        dc.b    0
