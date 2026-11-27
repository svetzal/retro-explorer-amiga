; Salvage Line: display setup and tutorial loop.
; Amiga Hardware Reference Manual, 3rd ed., ch. 2, ch. 3, ch. 7 and app. B.
; Ch. 3 basic NTSC playfield: 320 pixels / 8 = 40 bytes per row per plane.
; 200 rows * 40 bytes = 8000 bytes per plane. Four planes give 16 colours.

CUSTOM   equ $dff000
VHPOSR   equ $006
COP1LC   equ $080
COPJMP1  equ $088
DIWSTRT  equ $08e
DIWSTOP  equ $090
DDFSTRT  equ $092
DDFSTOP  equ $094
DMACON   equ $096
BPLCON0  equ $100
BPLCON1  equ $102
BPLCON2  equ $104
BPL1MOD  equ $108
BPL2MOD  equ $10a
BPL1PTH  equ $0e0
SPR0CTL  equ $142
SPRCTL_STRIDE equ 8
COLOR00  equ $180
STEP_FRAMES equ 5
PLANES   equ 4
PLANE_BYTES equ 8000            ; size of one plane's data
; The screen is an interleaved bitmap: row r holds plane 0 to plane 3, 40
; bytes each. One blit can then cover all four planes of an item.
ROW_BYTES equ PLANES*40
SCREEN_PLANE equ 40

Forbid   equ -132
CHECK    equ $100

        section code,CODE
start:
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        bsr     wait_blit           ; HRM node0124: test BBUSY before the first blit
        move.w  #$8240,DMACON(a5)   ; set master and blitter DMA for the first draw
        bsr     init_tutorial
    ifd TEST_LINE
        bsr     test_line
    endif
    ifd TEST_YARD
        bsr     test_free_yard
    endif
        bsr     paint_frame
        bsr     draw_cargo
        bsr     draw_pointer

        lea     planes,a1
        lea     copper_ptrs,a2
        move.w  #BPL1PTH,d1
        moveq   #PLANES-1,d2
.plane:
        move.l  a1,d0
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        lea     SCREEN_PLANE(a1),a1
        dbra    d2,.plane

        lea     palette,a1
        lea     copper_colours,a2
        move.w  #COLOR00,d1
        moveq   #15,d2
.colour:
        move.w  d1,(a2)+
        move.w  (a1)+,(a2)+
        addq.w  #2,d1
        dbra    d2,.colour

        bsr     wait_blit           ; no blit may run when DMA stops
        move.w  #$07ff,DMACON(a5)   ; clear the old DMA channel enables
        ; DMA off can leave an armed sprite repeating one row.
        ; Hardware Reference Manual ch. 4 (Displaying a Sprite), app. A/B.
        lea     SPR0CTL(a5),a0
        moveq   #7,d1
        moveq   #0,d0
.sprite:
        move.w  d0,(a0)
        addq.l  #SPRCTL_STRIDE,a0
        dbra    d1,.sprite
        lea     copper,a0
        move.l  a0,COP1LC(a5)
    ifnd PLANES_OFF
        move.w  #$83c0,DMACON(a5)   ; set master, bitplane, Copper and blitter DMA
    else
        move.w  #$82c0,DMACON(a5)   ; failure control: Copper runs without bitplanes
    endif
        move.w  d0,COPJMP1(a5)

        ; Let one full frame display before publishing the checkpoint.
        bsr     next_frame
        bsr     next_frame
    ifd CARGO_COST
        bsr     measure_cargo
    endif
        lea     game_state,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
    ifd TEST_LINE
        bra.s   hold
    endif
    ifd TEST_YARD
    ifnd MOTION_DEMO
        bra.s   hold
    endif
    endif
.frame:
        bsr     next_frame
        bsr     draw_pointer
        bsr     erase_cargo
        bsr     read_mouse
        addq.b  #1,timer
        cmpi.b  #STEP_FRAMES,timer
        bcs.s   .draw
        clr.b   timer
        bsr     advance_line
        st      redraw
.draw:
        tst.b   redraw
        beq.s   .pointer
        clr.b   redraw
        bsr     paint_frame
.pointer:
        bsr     draw_cargo
        bsr     draw_pointer
        bra.s   .frame
hold:
        bra.s   hold

; VHPOSR bits 15–8 hold the low eight bits of the vertical position.
next_frame:
        cmpi.w  #$f400,VHPOSR(a5)
        bcc.s   next_frame
.wait_end:
        cmpi.w  #$f400,VHPOSR(a5)
        bcs.s   .wait_end
        rts

paint_frame:
        tst.b   yard_mode
        bne     paint_free_yard
        bra     paint_yard

        include "tutorial.s"
        include "yard.s"
        include "cargo.s"
        include "rates.s"
        include "line.s"

        section display,DATA_C
copper:
        dc.w    DIWSTRT,$2c81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0038,DDFSTOP,$00d0
        dc.w    BPLCON0,$4200,BPLCON1,0,BPLCON2,0
        dc.w    BPL1MOD,ROW_BYTES-40,BPL2MOD,ROW_BYTES-40
copper_ptrs:
        dcb.w   PLANES*4,0
copper_colours:
        dcb.w   16*2,0
        dc.w    $ffff,$fffe

palette:
        incbin  "art/tutorial.bin",0,16*2
planes:
        incbin  "art/tutorial.bin",32,PLANES*PLANE_BYTES

        section tile_data,DATA
TILE_OFFSET equ 16*2+PLANES*PLANE_BYTES
MESSAGE_OFFSET equ TILE_OFFSET+TILE_COUNT*TILE_BYTES
DIGIT_OFFSET equ MESSAGE_OFFSET+MESSAGE_COUNT*MESSAGE_BYTES
tiles:
        incbin  "art/tutorial.bin",TILE_OFFSET,TILE_COUNT*TILE_BYTES
messages:
        incbin  "art/tutorial.bin",MESSAGE_OFFSET,MESSAGE_COUNT*MESSAGE_BYTES
digits:
        incbin  "art/tutorial.bin",DIGIT_OFFSET,DIGIT_COUNT*PLANES*12

yard_background:
        incbin "art/yard.bin",0,PLANES*PLANE_BYTES
yard_tiles:
        incbin "art/yard.bin",PLANES*PLANE_BYTES,YARD_TILE_COUNT*TILE_BYTES
yard_buttons:
        incbin "art/yard.bin",PLANES*PLANE_BYTES+YARD_TILE_COUNT*TILE_BYTES,4*BUTTON_BYTES
yard_layout:
        incbin "art/yard.bin",PLANES*PLANE_BYTES+YARD_TILE_COUNT*TILE_BYTES+4*BUTTON_BYTES,YARD_CELLS
        section yard_blanks,BSS
blank_message:
        ds.b    MESSAGE_BYTES
