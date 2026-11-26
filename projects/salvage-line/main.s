; Salvage Line: hold the first production yard screen.
; Amiga Hardware Reference Manual, 3rd ed., ch. 2, ch. 3, ch. 7 and app. B.
; Ch. 3 basic NTSC playfield: 320 pixels / 8 = 40 bytes per row per plane.
; 200 rows * 40 bytes = 8000 bytes per plane. Five planes give 32 colours.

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
COLOR00  equ $180
PLANES   equ 5
PLANE_BYTES equ 8000

Forbid   equ -132
CHECK    equ $100

        section code,CODE
start:
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5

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
        lea     PLANE_BYTES(a1),a1
        dbra    d2,.plane

        lea     palette,a1
        lea     copper_colours,a2
        move.w  #COLOR00,d1
        moveq   #31,d2
.colour:
        move.w  d1,(a2)+
        move.w  (a1)+,(a2)+
        addq.w  #2,d1
        dbra    d2,.colour

        move.w  #$07ff,DMACON(a5)   ; clear the old DMA channel enables
        lea     copper,a0
        move.l  a0,COP1LC(a5)
    ifnd PLANES_OFF
        move.w  #$8380,DMACON(a5)   ; set master, bitplane and Copper DMA
    else
        move.w  #$8280,DMACON(a5)   ; failure control: Copper runs without bitplanes
    endif
        move.w  d0,COPJMP1(a5)

        ; Wait for a full frame after the list starts. VHPOSR bits 15–8
        ; hold the low eight bits of the vertical beam position.
        bsr.s   wait_after_display
.wait_wrap:
        cmpi.w  #$f400,VHPOSR(a5)
        bcc.s   .wait_wrap
        bsr.s   wait_after_display

        ; Report checkpoint 1 after the frame. The check reads the bitmap.
        lea     planes,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:
        bra.s   .hold

wait_after_display:
        cmpi.w  #$f400,VHPOSR(a5)
        bcs.s   wait_after_display
        rts

        section display,DATA_C
copper:
        dc.w    DIWSTRT,$2c81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0038,DDFSTOP,$00d0
        dc.w    BPLCON0,$5200,BPLCON1,0,BPLCON2,0
        dc.w    BPL1MOD,0,BPL2MOD,0
copper_ptrs:
        dcb.w   PLANES*4,0
copper_colours:
        dcb.w   32*2,0
        dc.w    $ffff,$fffe

palette:
        incbin  "art/yard-ocs.bin",0,64
planes:
        incbin  "art/yard-ocs.bin",64,PLANES*PLANE_BYTES
