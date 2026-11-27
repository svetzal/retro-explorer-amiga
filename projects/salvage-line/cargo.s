; Draw material over the building art and restore the pixels before repainting the yard.
CARGO_ROWS   equ 6
CARGO_BYTES  equ PLANES*CARGO_ROWS*2
CARGO_RECORD equ 4+CARGO_BYTES
CARGO_SLOTS  equ 3*YARD_CELLS

        section code,CODE

; FIFO order matters for drawing, but overlapping stamps must be erased in reverse.
erase_cargo:
        lea     cargo_saved,a4
        movea.l cargo_saved_end,a0
.stamp:
        cmpa.l  a4,a0
        beq.s   .done
        lea     -CARGO_RECORD(a0),a0
        move.l  (a0),a1
        lea     4(a0),a3
        moveq   #PLANES-1,d4
.plane:
        movea.l a1,a2
        moveq   #CARGO_ROWS-1,d3
.row:
        move.b  (a3)+,(a2)
        move.b  (a3)+,1(a2)
        lea     40(a2),a2
        dbra    d3,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d4,.plane
        bra.s   .stamp
.done:
        move.l  a4,cargo_saved_end
        rts

draw_cargo:
        lea     cargo_saved,a4
        lea     slots,a6
        move.w  #CARGO_SLOTS-1,d7
.slot:
        moveq   #0,d5
        move.b  (a6,d7.w),d5
        beq     .next
        bsr     cargo_position
        andi.w  #$7f,d5
        ; d0/d1 are the centre of the stamp. Find its top-left byte and bit.
        subq.w  #4,d0
        subq.w  #3,d1
        move.w  d0,d6
        andi.w  #7,d6
        lsr.w   #3,d0
        mulu.w  #40,d1
        add.w   d0,d1
        lea     planes,a1
        adda.w  d1,a1
        move.l  a1,(a4)+
        subq.w  #1,d5
        mulu.w  #CARGO_BYTES,d5
        lea     cargo_art,a0
        adda.w  d5,a0
        moveq   #PLANES-1,d4
.plane:
        movea.l a1,a2
        moveq   #CARGO_ROWS-1,d3
.row:
        moveq   #0,d0
        move.b  (a0)+,d0
        lsl.w   #8,d0
        lsr.w   d6,d0
        not.w   d0
        moveq   #0,d1
        move.b  (a0)+,d1
        lsl.w   #8,d1
        lsr.w   d6,d1
        moveq   #0,d2
        move.b  (a2),d2
        move.b  d2,(a4)+
        lsl.w   #8,d2
        move.b  1(a2),d2
        move.b  d2,(a4)+
        and.w   d0,d2
        or.w    d1,d2
        move.b  d2,1(a2)
        lsr.w   #8,d2
        move.b  d2,(a2)
        lea     40(a2),a2
        dbra    d3,.row
        lea     PLANE_BYTES(a1),a1
        dbra    d4,.plane
.next:
        dbra    d7,.slot
        move.l  a4,cargo_saved_end
        rts

; A cell's path runs from its entry edge to the centre, then to its exit
; edge. Slot centres sit 4, 12 and 20 pixels along it. A moved item lags
; behind its slot and catches up by the next step, so it can start in the
; previous cell. d7 = slot * YARD_CELLS + cell and d5 = slot contents.
; Return screen coordinates in d0/d1. Preserve d5, d7, a4 and a6.
cargo_position:
        moveq   #0,d2
        move.w  d7,d2
        divu.w  #YARD_CELLS,d2
        move.l  d2,d3
        swap    d3                      ; d3 = cell, d2 = slot
        lsl.w   #3,d2
        addq.w  #4,d2
        tst.b   d5
        bpl.s   .centre
        moveq   #0,d0
        move.b  timer,d0
        lea     cargo_lag,a0
        move.b  (a0,d0.w),d0
        sub.w   d0,d2
.centre:
        move.w  d3,d0
        andi.w  #7,d0
        mulu.w  #TILE_SIZE,d0
        addi.w  #YARD_X+TILE_SIZE/2,d0
        move.w  d3,d1
        lsr.w   #3,d1
        mulu.w  #TILE_SIZE,d1
        add.w   line_y,d1
        addi.w  #TILE_SIZE/2,d1
        cmpi.w  #TILE_SIZE/2,d2
        bge.s   .outgoing
        neg.w   d2
        addi.w  #TILE_SIZE/2,d2
        lea     cargo_entry,a0
        moveq   #0,d4
        move.b  (a0,d3.w),d4
        bra.s   .offset
.outgoing:
        subi.w  #TILE_SIZE/2,d2
        bsr.s   cargo_output
.offset:
        add.w   d4,d4
        lea     cargo_vectors,a0
        move.b  (a0,d4.w),d3
        ext.w   d3
        muls.w  d2,d3
        add.w   d3,d0
        move.b  1(a0,d4.w),d3
        ext.w   d3
        muls.w  d2,d3
        add.w   d3,d1
        rts

; d3 = cell, d5 = item. Return the exit direction in d4. Keep d0-d3.
cargo_output:
        movea.l line_facing,a0
        moveq   #0,d4
        move.b  (a0,d3.w),d4
        movea.l line_buildings,a0
        cmpi.b  #4,(a0,d3.w)
        bne.s   .wrap
        cmpi.b  #STEEL,d5
        beq.s   .right
        cmpi.b  #STEEL|$80,d5
        bne.s   .wrap
.right:
        addq.w  #1,d4
.wrap:
        andi.w  #3,d4
        rts

cargo_vectors:
        dc.b    1,0,0,1,-1,0,0,-1
; Pixels behind the slot for each frame of a step (STEP_FRAMES entries).
cargo_lag:
        dc.b    8,6,5,3,2
        even

        section cargo_state,BSS
cargo_saved_end:
        ds.l    1
cargo_saved:
        ds.b    CARGO_RECORD*CARGO_SLOTS
cargo_entry:
        ds.b    YARD_CELLS
