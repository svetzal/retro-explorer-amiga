; Draw cargo with the blitter over the interleaved screen, and restore the
; background before the yard is painted again. The method and its sources
; are in guidance/techniques/blitter-objects.md: save every rectangle, then
; draw every item with the cookie-cut function, then restore all saves in
; the next frame. Hardware Reference Manual ch. 6, nodes 011A-012D.
DMACONR      equ $002
BLTCON0      equ $040
BLTCON1      equ $042
BLTAFWM      equ $044            ; BLTALWM follows at $046
BLTCPT       equ $048
BLTBPT       equ $04c
BLTAPT       equ $050
BLTDPT       equ $054
BLTSIZE      equ $058
BLTCMOD      equ $060
BLTBMOD      equ $062
BLTAMOD      equ $064
BLTDMOD      equ $066
CARGO_ROWS   equ 6
CARGO_SLOTS  equ 3*LIST_SIZE
CARGO_BLIT_ROWS equ CARGO_ROWS*PLANES
CARGO_SIZE   equ CARGO_BLIT_ROWS<<6|2    ; two words wide, for the shift
CARGO_BYTES  equ CARGO_BLIT_ROWS*4       ; one save, or one image or mask
CARGO_SCREEN_MOD equ 40-4
CARGO_DRAW   equ 12                      ; address, BLTCON1 shift, image, size
CARGO_ROW_BYTES equ PLANES*4                ; one item row: 4 planes x 2 words
    ifne LIST_SIZE-64
        fail    "cargo_position divides by LIST_SIZE with a shift of 6"
    endif

        section code,CODE

; Read DMACONR once, then wait while BBUSY (bit 14) is set (node0123).
wait_blit:
        btst    #14-8,DMACONR(a5)
.busy:
        btst    #14-8,DMACONR(a5)
        bne.s   .busy
        rts

; Each display buffer has its own saves and draw list (main.s BUF_*), so a
; restore uses only what was saved in that buffer.

; Copy each save in the hidden buffer back to the address it came from.
erase_cargo:
        movea.l hidden,a0
        move.w  BUF_COUNT(a0),d7
        beq.s   .done
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)      ; USEA|USED, D = A
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        move.w  #0,BLTAMOD(a5)
        move.w  cargo_mod,BLTDMOD(a5)
        movea.l BUF_SAVES(a0),a3
        movea.l BUF_DRAWS(a0),a4
        clr.w   BUF_COUNT(a0)
        subq.w  #1,d7
.stamp:
        movea.l (a4),a1
        move.w  10(a4),d3               ; the blit size of the part
        lea     CARGO_DRAW(a4),a4
        bsr     wait_blit
        move.l  a3,BLTAPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  d3,BLTSIZE(a5)
        lea     CARGO_BYTES(a3),a3
        dbra    d7,.stamp
        bsr     wait_blit               ; the CPU paints after this
.done:
        rts

; Save the background under every item first, so each save is clean. Then
; draw each item: A = mask, B = image, C = D = screen, LF $CA.
draw_cargo:
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        move.w  cargo_mod,BLTAMOD(a5)
        move.w  #0,BLTDMOD(a5)
        movea.l hidden,a0
        movea.l BUF_SAVES(a0),a3
        movea.l BUF_DRAWS(a0),a4
        ; Walk the slots of the listed buildings only: the front slots,
        ; then the middle, then the back. a2 is the index of the first
        ; slot of the kind, and d7 = a2 + building.
        lea     b_back,a6
        moveq   #0,d6
        movea.w #b_front-b_back,a2
.kind:
        move.w  building_count,d7
        add.w   a2,d7
.slot:
        subq.w  #1,d7
        cmp.w   a2,d7
        blt     .kind_done
        moveq   #0,d5
        move.b  (a6,d7.w),d5
        beq.s   .slot
        bsr     cargo_position
        andi.w  #$7f,d5
        ; d0/d1 are the centre of the item. Find its top-left word and shift.
        subq.w  #4,d0
        subq.w  #3,d1
        move.w  d0,d2
        andi.w  #15,d2
        ror.w   #4,d2
        subq.w  #1,d5
        mulu.w  #2*CARGO_BYTES,d5
        lea     cargo_art,a0
        adda.w  d5,a0                   ; the item's image; its mask follows
        tst.b   world_mode
        bne.s   .world
        lsr.w   #4,d0
        add.w   d0,d0
        mulu.w  #ROW_BYTES,d1
        add.w   d0,d1
        movea.l hidden,a1
        movea.l BUF_BITMAP(a1),a1
        adda.w  d1,a1
        move.w  #CARGO_SIZE,d3
        bsr     cargo_part
        bra     .slot
.world:
    ifd CARGO_LOW
        addq.w  #1,d1                   ; failure control: one row low
    endif
        bsr     world_cargo
        bra     .slot
.kind_done:
        suba.w  #LIST_SIZE,a2
        move.w  a2,d0
        bpl.s   .kind
        movea.l hidden,a0
        move.w  d6,BUF_COUNT(a0)
        beq.s   .done
        bsr     wait_blit
        move.w  #0,BLTAMOD(a5)
        move.w  #0,BLTBMOD(a5)
        move.w  cargo_mod,BLTCMOD(a5)
        move.w  cargo_mod,BLTDMOD(a5)
        movea.l BUF_DRAWS(a0),a4
        subq.w  #1,d6
.draw:
        movea.l (a4)+,a1
        move.w  (a4)+,d2
        movea.l (a4)+,a0
        move.w  (a4)+,d3
        move.w  d2,d0
        ori.w   #$0fca,d0               ; USEA|USEB|USEC|USED, AB + /AC
        bsr     wait_blit
        move.w  d0,BLTCON0(a5)
        move.w  d2,BLTCON1(a5)
        move.l  a0,BLTBPT(a5)
        lea     CARGO_BYTES(a0),a0
        move.l  a0,BLTAPT(a5)
        move.l  a1,BLTCPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  d3,BLTSIZE(a5)
        dbra    d6,.draw
        bsr     wait_blit
.done:
        rts

; Save the background under one part of an item and add the part to the
; draw list. a1 = its screen or ring address, d2 = BLTCON1 shift, a0 = its
; image (the mask is CARGO_BYTES on), d3 = blit size. d6 counts the parts;
; a full list drops the part.
cargo_part:
        cmpi.w  #CARGO_SLOTS,d6
        bcc.s   .full
        bsr     wait_blit
        move.l  a1,BLTAPT(a5)
        move.l  a3,BLTDPT(a5)
        move.w  d3,BLTSIZE(a5)
        lea     CARGO_BYTES(a3),a3
        move.l  a1,(a4)+
        move.w  d2,(a4)+
        move.l  a0,(a4)+
        move.w  d3,(a4)+
        addq.w  #1,d6
.full:
        rts

; d0/d1 = the item's top-left world pixel, d2 = shift, a0 = image. Draw
; nothing for an item outside the view. Else save and list it at its ring
; address in the hidden buffer. An item that crosses ring row 167 is two
; parts: the rows after the wrap go to ring row 0, where the display reads
; them (smooth-scrolling guide, double buffering and blitter objects).
world_cargo:
        tst.w   d0
        bmi.s   .out
        tst.w   d1
        bmi.s   .out
        move.w  d0,d3
        addq.w  #8,d3
        cmp.w   view_x,d3
        bls.s   .out                    ; left of the view
        move.w  view_x,d3
        addi.w  #VIEW_WIDTH,d3
        cmp.w   d3,d0
        bcc.s   .out                    ; right of the view
        move.w  d1,d3
        addq.w  #CARGO_ROWS,d3
        cmp.w   view_y,d3
        bls.s   .out                    ; above the view
        move.w  view_y,d3
        addi.w  #VIEW_HEIGHT,d3
        cmp.w   d3,d1
        bcc.s   .out                    ; below the view
        lsr.w   #4,d0
        add.w   d0,d0                   ; the byte of the item's first word
        andi.l  #$ffff,d1
        divu.w  #RING_ROWS,d1
        swap    d1                      ; ring row
        movea.l hidden,a1
        movea.l BUF_RING(a1),a1
        adda.w  d0,a1
        move.w  d1,d4
        mulu.w  #RING_ROW,d4
        move.l  a1,-(sp)                ; ring row 0 at the item's x
        adda.l  d4,a1
        move.w  #RING_ROWS,d4
        sub.w   d1,d4                   ; rows before the wrap
        cmpi.w  #CARGO_ROWS,d4
        bcs.s   .split
        move.w  #CARGO_SIZE,d3
        bsr     cargo_part
        addq.l  #4,sp
.out:
        rts
.split:
        move.w  d4,d3
        lsl.w   #2+6,d3                 ; rows x 4 planes, in BLTSIZE bits 15-6
        addq.w  #2,d3
        bsr     cargo_part
        movea.l (sp)+,a1
        move.w  d4,d3
        mulu.w  #CARGO_ROW_BYTES,d3
        adda.w  d3,a0                   ; the image rows after the wrap
        moveq   #CARGO_ROWS,d3
        sub.w   d4,d3
        lsl.w   #2+6,d3
        addq.w  #2,d3
        bra     cargo_part

; A building's path runs from its entry edge to the centre, then to its
; exit edge. Slot centres sit 4, 12 and 20 pixels along it. A moved item
; lags behind its slot and catches up by the next step, so it can start in
; the previous cell. d7 = slot * LIST_SIZE + building and d5 = slot
; contents. Return screen coordinates in d0/d1. Preserve d5-d7, a2, a4 and
; a6.
cargo_position:
        move.w  d7,d3
        andi.w  #LIST_SIZE-1,d3         ; d3 = building
        move.w  d7,d2
        lsr.w   #6,d2                   ; d2 = slot (LIST_SIZE is 64)
        lsl.w   #3,d2
        addq.w  #4,d2
        tst.b   d5
        bpl.s   .centre
        moveq   #0,d0
        move.b  view_phase,d0           ; the phase when the picture began
        cmpi.b  #STEP_FRAMES,d0
        bcs.s   .phase
        moveq   #STEP_FRAMES-1,d0       ; a step waits for this picture
.phase:
        lea     cargo_lag,a0
        move.b  (a0,d0.w),d0
        sub.w   d0,d2
.centre:
        lea     b_column,a0             ; the screen position of its cell
        moveq   #0,d0
        move.b  (a0,d3.w),d0
        mulu.w  #TILE_SIZE,d0
        add.w   cargo_left,d0
        addi.w  #TILE_SIZE/2,d0
        moveq   #0,d1
        move.b  b_row-b_column(a0,d3.w),d1
        mulu.w  #TILE_SIZE,d1
        add.w   line_y,d1
        addi.w  #TILE_SIZE/2,d1
        cmpi.w  #TILE_SIZE/2,d2
        bge.s   .outgoing
        neg.w   d2
        addi.w  #TILE_SIZE/2,d2
        lea     b_entry_dir,a0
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

; d3 = building, d5 = item. Return the exit direction in d4. Keep d0-d3.
cargo_output:
        lea     b_type,a0
        moveq   #0,d4
        move.b  b_facing-b_type(a0,d3.w),d4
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

; The x of map column 0: the yards are at YARD_X, the world at 0. line_y
; is the y of map row 0 (line.s).
cargo_left:
        dc.w    YARD_X
; The modulo of the cargo blits: the screen, or the ring in the world.
cargo_mod:
        dc.w    CARGO_SCREEN_MOD
cargo_vectors:
        dc.b    1,0,0,1,-1,0,0,-1
; Pixels behind the slot for each frame of a step (STEP_FRAMES entries).
cargo_lag:
        dc.b    8,6,5,3,2
        even

; Each item: its image, then its mask, as 6 rows of plane 0 to plane 3.
; Each plane row is the item byte in the high half of a word, then a zero
; word for the shift. The blitter reads only chip RAM.
        section cargo_art,DATA_C
cargo_art:
        incbin  "art/cargo.bin"

        section cargo_state,BSS
cargo_draws0:
        ds.b    CARGO_DRAW*CARGO_SLOTS
cargo_draws1:
        ds.b    CARGO_DRAW*CARGO_SLOTS

        section cargo_saves,BSS_C
cargo_saved0:
        ds.b    CARGO_BYTES*CARGO_SLOTS
cargo_saved1:
        ds.b    CARGO_BYTES*CARGO_SLOTS
