; hardware-sprites: show hardware sprites over a four-plane playfield.
;
; There are six example parts: the control words (part 1), the sprite data
; lists with reuse, an attached pair and a null sprite (part 2), the code that
; puts the eight sprite pointers in the Copper list (part 3), the Copper
; instructions that load the pointers, colours and priority in each frame
; (part 4), the start of sprite DMA (part 5) and a priority change on chosen
; lines (part 6). The context sets up a 320 x 200 NTSC display, fills a test
; playfield, changes colours in test bands for the check, and reports the
; checkpoint. Variants dma-* measure what sprite DMA costs (context only).
;
; Commodore-Amiga, Amiga Hardware Reference Manual, 3rd ed. (1991), read
; 2026-11-26 at amigadev.elowar.com, ADCD 2.1, Wayback copies under
; web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/
; Hardware_Manual_guide/: data structure node00B9-node00BD, pointers
; node00BF and node00C0, null sprites node00C2, reuse node00C4, attached
; sprites node00C6, disarm node00C8, colours node00D0, BPLCON2 node0159,
; DMACON node0170, addresses node0060.

CUSTOM   equ $dff000
DMACONR  equ $002
VPOSR    equ $004
BLTCON0  equ $040
BLTCON1  equ $042
BLTAFWM  equ $044
BLTDPT   equ $054
BLTSIZE  equ $058
BLTDMOD  equ $066
COP1LC   equ $080
COPJMP1  equ $088
DIWSTRT  equ $08e
DIWSTOP  equ $090
DDFSTRT  equ $092
DDFSTOP  equ $094
DMACON   equ $096
BPL1PTH  equ $0e0
BPLCON0  equ $100
BPLCON1  equ $102
BPLCON2  equ $104
BPL1MOD  equ $108
BPL2MOD  equ $10a
SPR0PTH  equ $120
SPR0CTL  equ $142
COLOR00  equ $180
Forbid   equ -132
CHECK    equ $100
PLANE    equ 8000

; Copper MOVE and WAIT. Do not name a macro MOVE: vasm then reads the
; instruction "move" as the macro.
CMOVE   macro
        dc.w    \1,\2
        endm
CWAIT   macro                   ; wait for display line \1 (below 256)
        dc.w    ((\1)&$ff)<<8|$07,$fffe
        endm

; >>> EXAMPLE 1 of 6: the two control words of one sprite use
; SPRxPOS: VSTART bits 7-0 in bits 15-8, HSTART bits 8-1 in bits 7-0.
; SPRxCTL: VSTOP bits 7-0 in bits 15-8, ATTACH in bit 7, VSTART bit 8 in
; bit 2, VSTOP bit 8 in bit 1, HSTART bit 0 in bit 0 (node00BA, node00BB).
; VSTOP is the line after the last line. With DIWSTRT $2c81, playfield
; pixel (x, y) is HSTART $80 + x and VSTART 44 + y. The $80 is measured:
; the shift-left and shift-right controls fail.
HBASE    equ $80
VBASE    equ 44
SPRITE  macro                   ; \1 = y, \2 = height, \3 = x, \4 = attach
.v0     set     VBASE+(\1)
.v1     set     .v0+(\2)
.h      set     HBASE+(\3)
        dc.w    (.v0&$ff)<<8|(.h>>1)&$ff
        dc.w    (.v1&$ff)<<8|(\4)<<7|((.v0>>8)&1)<<2|((.v1>>8)&1)<<1|(.h&1)
        endm
; <<< END EXAMPLE

; --- CONTEXT: failure controls move the sprites or change their data
    ifd SHIFT_LEFT
HSHIFT   equ -1
    else
    ifd SHIFT_RIGHT
HSHIFT   equ 1
    else
HSHIFT   equ 0
    endif
    endif
; amiga.py passes each define as NAME=1, so a define cannot carry a value.
; Each priority control selects its BPLCON2 value with a plain name.
    ifd BPRI_00
BPRI     equ $00                ; every sprite behind both playfields
    endif
    ifd BPRI_24
BPRI     equ $24                ; every sprite in front of both playfields
    endif
    ifd BPRI_02
BPRI     equ $02                ; PF1P = 2 only
    endif
    ifd BPRI_10
BPRI     equ $10                ; PF2P = 2 only
    endif
    ifnd BPRI
BPRI     equ $12                ; PF2P = 2, PF1P = 2: SP01 SP23 PF SP45 SP67
    endif

; --- CONTEXT: colours. In a test band, COLOR00, COLOR01 and the sprite's
; colour are the same, so a line is one colour only if the sprite fills
; its hole.
GREY     equ $444
HOLE     equ $f0f
CA       equ $0a5
CC       equ $5a0
CB       equ $a50
CD       equ $55a

        section code,CODE
start:
; --- CONTEXT: take the machine and fill the test playfield
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        bsr     fill_playfield
        lea     planes,a1
        lea     copper_planes,a2
        move.w  #BPL1PTH,d1
        moveq   #3,d2
.plane: move.l  a1,d0
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        lea     PLANE(a1),a1
        dbra    d2,.plane

; >>> EXAMPLE 3 of 6: put the eight sprite pointers in the Copper list
; Each channel needs a pointer, to a real sprite or to a null sprite
; (node00C2). The Copper writes them again in each frame, because the DMA
; moves them down the list (node00C0).
        lea     sprite_lists,a0
        lea     copper_sprites,a2
        move.w  #SPR0PTH,d1
        moveq   #7,d2
.sprite:
        move.l  (a0)+,d0
        swap    d0
        move.w  d1,(a2)+                ; SPRxPTH
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+                ; SPRxPTL
        move.w  d0,(a2)+
        addq.w  #2,d1
        dbra    d2,.sprite
; <<< END EXAMPLE

; >>> EXAMPLE 5 of 6: start sprite DMA with the Copper list in place
; Stop DMA, then write each SPRxCTL: a write to SPRxCTL disarms a sprite, so
; no row that the firmware left armed repeats as a bar (node00C8, node00BE).
; Then start the Copper and set SPREN, DMACON bit 5 (node0170).
        move.w  #$07ff,DMACON(a5)
        lea     SPR0CTL(a5),a0
        moveq   #7,d1
.disarm:
        clr.w   (a0)
        addq.l  #8,a0
        dbra    d1,.disarm
        lea     copper,a0
        move.l  a0,COP1LC(a5)
        move.w  d0,COPJMP1(a5)
    ifd DMA_OFF
        move.w  #$83c0,DMACON(a5)       ; measurement only: no SPREN
    else
        move.w  #$83e0,DMACON(a5)       ; DMAEN, BPLEN, COPEN, BLTEN, SPREN
    endif
; <<< END EXAMPLE

; --- CONTEXT: let whole frames show, measure if asked, report checkpoint 1
        bsr     next_frame
        bsr     next_frame
    ifd COST
        bsr     measure_cost
    endif
        lea     results,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

; --- CONTEXT: wait for line d1 (9 bits)
wait_line:
        move.l  VPOSR(a5),d0
        lsr.l   #8,d0
        andi.w  #$1ff,d0
        cmp.w   d1,d0
        bne.s   wait_line
        rts
next_frame:
        move.w  #255,d1
        bsr.s   wait_line
        moveq   #10,d1
        bra.s   wait_line

    ifd COST
; --- CONTEXT: measurement only. Time one D-only blit of 256 x 32 words
; and 2000 CPU reads of chip RAM, from line 60. Store VPOSR+VHPOSR before
; and after each in results.
measure_cost:
        lea     results,a3
        bsr.s   next_frame
        moveq   #60,d1
        bsr.s   wait_line
        move.w  #$0100,BLTCON0(a5)      ; USED, LF 0
        clr.w   BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        clr.w   BLTDMOD(a5)
        move.l  #scratch,BLTDPT(a5)
        move.l  VPOSR(a5),(a3)+
        move.w  #256<<6|32,BLTSIZE(a5)
        btst    #14-8,DMACONR(a5)
.blit:  btst    #14-8,DMACONR(a5)
        bne.s   .blit
        move.l  VPOSR(a5),(a3)+
        bsr.s   next_frame
        moveq   #60,d1
        bsr.s   wait_line
        lea     scratch,a0
        move.w  #1999,d2
        move.l  VPOSR(a5),(a3)+
.read:  move.w  (a0),d3
        dbra    d2,.read
        move.l  VPOSR(a5),(a3)+
        rts
    endif

; --- CONTEXT: plane 0 all ones (colour 1), then the holes of hole_table
fill_playfield:
        lea     planes,a0
        move.w  #PLANE/2-1,d0
.ones:  move.w  #$ffff,(a0)+
        dbra    d0,.ones
        move.w  #PLANE*3/2-1,d0
.zero:  clr.w   (a0)+
        dbra    d0,.zero
        lea     hole_table,a1
.hole:  move.w  (a1)+,d0                ; first row
        bmi.s   .done
        move.w  (a1)+,d1                ; rows
        move.w  (a1)+,d2                ; word column
        move.w  (a1)+,d3                ; colour 0 to 3
        mulu.w  #40,d0
        add.w   d2,d2
        add.w   d2,d0
        lea     planes,a0
        adda.w  d0,a0
        subq.w  #1,d1
.row:   moveq   #0,d4
        btst    #0,d3
        beq.s   .p0
        moveq   #-1,d4
.p0:    move.w  d4,(a0)
        moveq   #0,d4
        btst    #1,d3
        beq.s   .p1
        moveq   #-1,d4
.p1:    move.w  d4,PLANE(a0)
        lea     40(a0),a0
        dbra    d1,.row
        bra.s   .hole
.done:  rts

        section tables,DATA
; --- CONTEXT: holes (first row, rows, word column, colour), as in expected.py
hole_table:
        dc.w    20,10,6,2               ; band A
        dc.w    40,10,12,2              ; band C, first reuse
        dc.w    51,5,3,2                ; band C, second reuse
        dc.w    60,8,7,2                ; band B
        dc.w    70,8,9,0                ; band B2: colour 0 under sprite 2
        dc.w    90,8,15,2               ; band D
        dc.w    -1
sprite_lists:
    ifd COST_FULL
        dcb.l   8,tall                  ; measurement only
    else
    ifd COST_NULL
        dcb.l   8,null                  ; measurement only
    else
        dc.l    spr0,null,spr2,null,spr4,null,spr6,spr7
    endif
    endif
results:
        dcb.l   4,0                     ; measurement only: dma-* times

        section chip_data,DATA_C
; >>> EXAMPLE 2 of 6: the sprite data lists, in chip RAM
; Each use is two control words, then two words for each line: the first
; word is bit 0 of the pixel value, the second word is bit 1 (node00BC,
; node00C8; the word-order control fails). Two zero words end the list
; (node00BD). A null sprite is only the two zero words.
null:   dc.w    0,0

; Sprite 0, used three times down the screen. The next use follows the last
; line of data instead of the zero words. Leave one empty line between uses:
; the channel reads the next control words in it (node00C4).
spr0:
        SPRITE  20,10,96+HSHIFT,0
        rept    10
    ifd WORD_ORDER
        dc.w    $0000,$ffff             ; failure control: value 2
    else
        dc.w    $ffff,$0000             ; value 1: colour 17
    endif
        endr
    ifd NO_REUSE
        dc.w    0,0                     ; failure control: end after one use
    endif
        SPRITE  40,10,192,0             ; ends before line 50
        dcb.l   10,$ffff0000
    ifd GAP0
        SPRITE  50,6,48,0               ; measurement: starts on line 50
    ifd GAP0_MARK
        dc.w    $ffff,$ffff             ; failure control: row 0 is value 3
        dcb.l   5,$ffff0000
    else
        dcb.l   6,$ffff0000
    endif
    else
        SPRITE  51,5,48,0               ; line 50 is the empty line
        dcb.l   5,$ffff0000
    endif
        dc.w    0,0

; Sprite 2 (colours 21-23) in band B, then over a colour 0 hole in band B2.
spr2:
        SPRITE  60,8,112,0
        dcb.l   8,$ffff0000
        SPRITE  70,8,144,0
        dcb.l   8,$ffff0000
        dc.w    0,0

; Sprite 4 (colours 25-27) in band B, over playfield colour 1.
spr4:
        SPRITE  60,8,192,0
        dcb.l   8,$ffff0000
        dc.w    0,0

; Sprites 6 and 7 attached: ATTACH is in the control word of the odd
; sprite. Sprite 7 gives bits 3 and 2, sprite 6 bits 1 and 0. Here the
; value is 1001 = 9, colour 25 (node00C6, node00D0).
spr6:
        SPRITE  90,8,240,0
        dcb.l   8,$ffff0000             ; bit 0 = 1, bit 1 = 0
        dc.w    0,0
spr7:
    ifd NO_ATTACH
        SPRITE  90,8,240,0              ; failure control: not attached
    else
        SPRITE  90,8,240,1
    endif
        dcb.l   8,$0000ffff             ; bit 2 = 0, bit 3 = 1
        dc.w    0,0
; <<< END EXAMPLE

    ifd COST_FULL
; --- CONTEXT: measurement only. One sprite on lines 30 to 249.
tall:   dc.w    30<<8|$60,(250&$ff)<<8|2
        dcb.l   220,$aaaa5555
        dc.w    0,0
    endif

copper:
; >>> EXAMPLE 4 of 6: load pointers, sprite colours and priority each frame
copper_sprites:
        dcb.w   32,0                    ; 8 x (SPRxPTH, SPRxPTL), from part 3
        CMOVE   COLOR00+17*2,$f00       ; sprites 0 and 1: colours 17-19
        CMOVE   COLOR00+18*2,$0f0
        CMOVE   COLOR00+19*2,$00f
        CMOVE   COLOR00+21*2,$ff0       ; sprites 2 and 3: colours 21-23
        CMOVE   COLOR00+25*2,$0ff       ; sprites 4 and 5: colours 25-27
        CMOVE   COLOR00+29*2,$f80       ; sprites 6 and 7: colours 29-31
        CMOVE   COLOR00+30*2,$08f
        CMOVE   BPLCON2,$24             ; PF2P = PF1P = 4: all sprites in front
; <<< END EXAMPLE
; --- CONTEXT: a 320 x 200 NTSC display of four lowres planes
        CMOVE   DIWSTRT,$2c81
        CMOVE   DIWSTOP,$f4c1
    ifd DDF30
        CMOVE   DDFSTRT,$0030           ; measurement: one word early
        CMOVE   BPL1MOD,-2
        CMOVE   BPL2MOD,-2
    else
        CMOVE   DDFSTRT,$0038
        CMOVE   BPL1MOD,0
        CMOVE   BPL2MOD,0
    endif
        CMOVE   DDFSTOP,$00d0
        CMOVE   BPLCON0,$4200
        CMOVE   BPLCON1,0
copper_planes:
        dcb.w   16,0
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+4,HOLE
; --- CONTEXT: test bands. The colour moves are only for the check.
        CWAIT   VBASE+20                ; band A
        CMOVE   COLOR00,CA
        CMOVE   COLOR00+2,CA
        CMOVE   COLOR00+17*2,CA
        CWAIT   VBASE+30
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+17*2,$f00
        CWAIT   VBASE+40                ; band C
        CMOVE   COLOR00,CC
        CMOVE   COLOR00+2,CC
        CMOVE   COLOR00+17*2,CC
        CWAIT   VBASE+50                ; the empty line
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+17*2,$f00
        CWAIT   VBASE+51
        CMOVE   COLOR00,CC
        CMOVE   COLOR00+2,CC
        CMOVE   COLOR00+17*2,CC
        CWAIT   VBASE+56
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+17*2,$f00
        CWAIT   VBASE+60                ; band B
        CMOVE   COLOR00,CB
        CMOVE   COLOR00+2,CB
        CMOVE   COLOR00+21*2,CB
; >>> EXAMPLE 6 of 6: change sprite priority on chosen lines
; PF2P sets the priority of a single playfield; PF1P has no effect on it
; (variant pf2-only passes, control pf1-only fails). $12: sprites 0-3 in
; front, 4-7 behind (node0159).
        CMOVE   BPLCON2,BPRI
        CWAIT   VBASE+68
        CMOVE   BPLCON2,$24
; <<< END EXAMPLE
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+21*2,$ff0
        CWAIT   VBASE+70                ; band B2: playfield in front
        CMOVE   BPLCON2,$00
        CWAIT   VBASE+78
        CMOVE   BPLCON2,$24
        CWAIT   VBASE+90                ; band D
        CMOVE   COLOR00,CD
        CMOVE   COLOR00+2,CD
        CMOVE   COLOR00+25*2,CD
        CWAIT   VBASE+98
        CMOVE   COLOR00,GREY
        CMOVE   COLOR00+2,GREY
        CMOVE   COLOR00+25*2,$0ff
        dc.w    $ffff,$fffe

        section screen,BSS_C
planes: ds.b    PLANE*4
    ifd COST
scratch: ds.b   256*64                  ; measurement only
    endif
