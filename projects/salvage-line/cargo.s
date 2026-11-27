; Draw material over the building art and restore the pixels before repainting the yard.
CARGO_ROWS   equ 6
CARGO_BYTES  equ PLANES*CARGO_ROWS*2
CARGO_RECORD equ 4+CARGO_BYTES
CARGO_CENTRE equ 4
CARGO_HALF_TICK equ PRODUCTION_FRAMES/2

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
        lea     items,a6
        moveq   #CELL_COUNT-1,d7
        tst.b   yard_mode
        beq.s   .start
        lea     yard_items,a6
        moveq   #YARD_CELLS-1,d7
.start:
        lea     cargo_saved,a4
.cell:
        moveq   #0,d5
        move.b  (a6,d7.w),d5
        beq     .next
        bsr     cargo_position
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
        dbra    d7,.cell
        move.l  a4,cargo_saved_end
        rts

; During a tick a packet travels input -> centre -> output. At a stall it
; stays at the output until a transfer starts it at the next cell's input.
; d7 is the cell. Return screen coordinates in d0/d1, preserving d5.
cargo_position:
        move.w  d7,d0
        andi.w  #7,d0
        mulu.w  #TILE_SIZE,d0
        addi.w  #YARD_X+TILE_SIZE/2,d0
        move.w  d7,d1
        lsr.w   #3,d1
        mulu.w  #TILE_SIZE,d1
        addi.w  #YARD_Y+TILE_SIZE/2,d1
        tst.b   yard_mode
        beq.s   .phase
        addi.w  #FREE_YARD_Y-YARD_Y,d1
.phase:
        lea     cargo_age,a0
        moveq   #0,d2
        move.b  (a0,d7.w),d2
        cmpi.w  #PRODUCTION_FRAMES,d2
        bcc.s   .half
        addq.b  #1,(a0,d7.w)
.half:
        cmpi.w  #CARGO_HALF_TICK,d2
        bcc.s   .outgoing
        lea     cargo_entry,a0
        moveq   #0,d3
        move.b  (a0,d7.w),d3
        neg.w   d2
        addq.w  #CARGO_HALF_TICK,d2
        bra.s   .offset
.outgoing:
        subq.w  #CARGO_HALF_TICK,d2
        bsr.s   cargo_output
.offset:
        ; 12 pixels in 8 frames using alternating one- and two-pixel steps.
        move.w  d2,d4
        lsr.w   #1,d4
        add.w   d4,d2
        add.w   d3,d3
        lea     cargo_vectors,a0
        move.b  (a0,d3.w),d4
        ext.w   d4
        muls.w  d2,d4
        add.w   d4,d0
        move.b  1(a0,d3.w),d4
        ext.w   d4
        muls.w  d2,d4
        add.w   d4,d1
        rts

; Return the outward port in d3. Bins stop packets at their centre.
cargo_output:
        moveq   #0,d3
        lea     buildings,a0
        tst.b   yard_mode
        beq.s   .building
        lea     yard_facing,a0
        move.b  (a0,d7.w),d3
        lea     yard_buildings,a0
.building:
        move.b  (a0,d7.w),d4
        cmpi.b  #6,d4
        bcc.s   .centre
        cmpi.b  #4,d4
        bne.s   .wrap
        cmpi.b  #STEEL,sorter_output
        bne.s   .wrap
        addq.b  #1,d3
.wrap:
        andi.w  #3,d3
        rts
.centre:
        moveq   #CARGO_CENTRE,d3
        rts

cargo_vectors:
        dc.b    1,0,0,1,-1,0,0,-1,0,0

        section cargo_state,BSS
cargo_saved_end:
        ds.l    1
cargo_saved:
        ds.b    CARGO_RECORD*YARD_CELLS
cargo_entry:
        ds.b    YARD_CELLS
cargo_age:
        ds.b    YARD_CELLS
