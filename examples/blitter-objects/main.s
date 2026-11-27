; blitter-objects: move 20 masked objects over a background with the blitter.
;
; There are five example parts: the blitter wait (part 1), the object data
; (part 2), the save of the background under each object (part 3), the
; cookie-cut draw (part 4) and the restore (part 5). The context sets up a
; four-plane 320 x 200 display, fills a background, moves the objects for
; FRAMES frames, times one frame and reports the checkpoint.
;
; Commodore-Amiga, Amiga Hardware Reference Manual, 3rd ed. (1991),
; chapter 6, read 2026-11-26 at amigadev.elowar.com, ADCD 2.1, Wayback copies
; under web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/
; Hardware_Manual_guide/: Memory Layout node011A, DMA Channels node011B,
; Function Generator node011C, Shifts and Masks node011F, Copying Arbitrary
; Regions node0121, Blitter Done Flag node0123 and node0124, Key Points
; node012D. Register bits: appendix A node001A (BLTCON0/1), node0045
; (VPOSR). Addresses: appendix B node0060. DMACON bits: chapter 7 node0170.

CUSTOM   equ $dff000
DMACONR  equ $002
VPOSR    equ $004
BLTCON0  equ $040
BLTCON1  equ $042
BLTAFWM  equ $044            ; BLTALWM follows at $046
BLTCPT   equ $048
BLTBPT   equ $04c
BLTAPT   equ $050
BLTDPT   equ $054
BLTSIZE  equ $058
BLTCMOD  equ $060
BLTBMOD  equ $062
BLTAMOD  equ $064
BLTDMOD  equ $066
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
Forbid   equ -132
CHECK    equ $100

OBJ_H      equ 6
OBJ_COUNT  equ 20
FRAMES     equ 120
WRAP       equ 288
START_LINE equ 16
    ifd SEPARATE
ROW_BYTES  equ 40               ; plane p is a block of 8000 bytes
PLANE_STEP equ 8000
BLITS      equ 4                ; one blit for each plane
BLIT_ROWS  equ OBJ_H
    else
ROW_BYTES  equ 160              ; row r holds plane 0 to plane 3, 40 bytes each
PLANE_STEP equ 40
BLITS      equ 1                ; one blit covers the four plane rows
BLIT_ROWS  equ OBJ_H*4
    endif
SCREEN_MOD equ 40-4             ; the next blit row starts 40 bytes on
BLIT_SIZE  equ BLIT_ROWS<<6|2   ; height in bits 15-6, width in words
BLIT_BYTES equ BLIT_ROWS*4      ; bytes that one save blit writes
SOURCE_STEP equ OBJ_H*4         ; next plane of a separate-planes image
SAVE_BYTES equ BLITS*BLIT_BYTES
    ifd WRONG_MINTERM
COOKIE     equ $0fc0            ; failure control: D = AB loses the background
    else
COOKIE     equ $0fca            ; USEA|USEB|USEC|USED, LF $CA = AB + /AC
    endif

        section code,CODE
start:
; --- CONTEXT: take the display and fill the background
        move.l  4.w,a6
        jsr     Forbid(a6)              ; no other task can start a blit
        lea     CUSTOM,a5
        bsr     fill_background
        lea     bitmap,a1
        lea     copper_planes,a2
        move.w  #BPL1PTH,d1
        moveq   #3,d2
.pointer:
        move.l  a1,d0
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        lea     PLANE_STEP(a1),a1
        dbra    d2,.pointer
        move.w  #$0020,DMACON(a5)       ; clear SPREN: no mouse pointer
        lea     copper,a0
        move.l  a0,COP1LC(a5)
        move.w  #$83c0,DMACON(a5)       ; set DMAEN, BPLEN, COPEN and BLTEN
    ifd BLITTER_PRIORITY
        move.w  #$8400,DMACON(a5)       ; measurement only: set BLTPRI
    endif
        move.w  d0,COPJMP1(a5)

; --- CONTEXT: draw, then restore, move and draw again in each frame
        bsr     save_all
        bsr     draw_all
        move.w  #FRAMES,frames_left
.frame:
        move.w  #START_LINE,d1
        bsr     wait_line
    ifnd NO_RESTORE
        bsr     restore_all
    endif
        bsr     move_objects
        bsr     save_all
        bsr     draw_all
        bsr     wait_blit
        bsr     read_line
        subi.w  #START_LINE,d0          ; for the measurement only
        move.w  d0,frame_lines
        subq.w  #1,frames_left
        bne.s   .frame

; --- CONTEXT: report checkpoint 1 with the result block, then hold (for the check only)
        lea     results,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

; >>> EXAMPLE 1 of 5: wait until the blitter is free
; Write no blitter register while a blit runs. Read DMACONR once first: the
; first read can miss a blit that has not had its first DMA cycle yet.
wait_blit:
        btst    #14-8,DMACONR(a5)       ; BBUSY is bit 14
.busy:
        btst    #14-8,DMACONR(a5)
        bne.s   .busy
        rts
; <<< END EXAMPLE

; --- CONTEXT: d7 = object. Return its screen address in a1, shift in d6.
object_place:
        move.w  d7,d0
        add.w   d0,d0
        lea     obj_x,a0
        move.w  (a0,d0.w),d6
        lea     obj_y,a0
        move.w  (a0,d0.w),d1
        mulu.w  #ROW_BYTES,d1
        move.w  d6,d0
        lsr.w   #4,d0
        add.w   d0,d0
        add.w   d0,d1
        lea     bitmap,a1
        adda.l  d1,a1
        andi.w  #15,d6
        ror.w   #4,d6                   ; shift into bits 15-12
        rts

; >>> EXAMPLE 3 of 5: save the background under every object
; Copy a 2-word rectangle for each object: A reads the screen, D writes the
; save buffer, LF $F0 (D = A). Save all objects before any draw, so that
; every save holds clean background. Record the address for the restore.
save_all:
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)      ; USEA|USED, LF $F0
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)         ; both word masks $FFFF
        move.w  #SCREEN_MOD,BLTAMOD(a5)
        move.w  #0,BLTDMOD(a5)
        lea     saves,a3
        lea     save_address,a4
        moveq   #0,d7
.object:
        bsr     object_place
        move.l  a1,(a4)+
        moveq   #BLITS-1,d5
.plane:
        bsr     wait_blit
        move.l  a1,BLTAPT(a5)
        move.l  a3,BLTDPT(a5)
        move.w  #BLIT_SIZE,BLTSIZE(a5)  ; written last: this starts the blit
        lea     PLANE_STEP(a1),a1
        lea     BLIT_BYTES(a3),a3
        dbra    d5,.plane
        addq.w  #1,d7
        cmpi.w  #OBJ_COUNT,d7
        bcs.s   .object
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 4 of 5: draw every object with the cookie-cut function
; A = mask, B = image, C = D = screen. Where the mask is 1 the image goes to
; the screen, and elsewhere the screen stays (LF $CA). A and B shift right
; by the same amount. The blit is one word wider than the object, so the
; shifted bits have room.
draw_all:
        bsr     wait_blit
        move.l  #-1,BLTAFWM(a5)
        move.w  #0,BLTAMOD(a5)
        move.w  #0,BLTBMOD(a5)
        move.w  #SCREEN_MOD,BLTCMOD(a5)
        move.w  #SCREEN_MOD,BLTDMOD(a5)
        moveq   #0,d7
.object:
        bsr     object_place
        lea     object_image,a2
        lea     object_mask,a4
        move.w  d6,d0
        ori.w   #COOKIE,d0              ; shift, channels and LF in BLTCON0
        moveq   #BLITS-1,d5
.plane:
        bsr     wait_blit
        move.w  d0,BLTCON0(a5)
        move.w  d6,BLTCON1(a5)          ; the same shift for B
        move.l  a4,BLTAPT(a5)
        move.l  a2,BLTBPT(a5)
        move.l  a1,BLTCPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  #BLIT_SIZE,BLTSIZE(a5)
        lea     PLANE_STEP(a1),a1
        lea     SOURCE_STEP(a2),a2      ; separate planes only: next plane
        dbra    d5,.plane
        addq.w  #1,d7
        cmpi.w  #OBJ_COUNT,d7
        bcs.s   .object
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 5 of 5: put the background back
; Copy each save buffer to the address that the save recorded. Each save
; holds clean background, so the order does not matter.
restore_all:
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        move.w  #0,BLTAMOD(a5)
        move.w  #SCREEN_MOD,BLTDMOD(a5)
        lea     saves,a3
        lea     save_address,a4
        moveq   #OBJ_COUNT-1,d7
.object:
        movea.l (a4)+,a1
        moveq   #BLITS-1,d5
.plane:
        bsr     wait_blit
        move.l  a3,BLTAPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  #BLIT_SIZE,BLTSIZE(a5)
        lea     PLANE_STEP(a1),a1
        lea     BLIT_BYTES(a3),a3
        dbra    d5,.plane
        dbra    d7,.object
        rts
; <<< END EXAMPLE

; --- CONTEXT: move object n right by 1 + n mod 3 pixels, wrapping at WRAP
move_objects:
        lea     obj_x,a0
        lea     obj_speed,a1
        moveq   #OBJ_COUNT-1,d7
.object:
        move.w  (a0),d0
        add.w   (a1)+,d0
        cmpi.w  #WRAP,d0
        bcs.s   .store
        subi.w  #WRAP,d0
.store:
        move.w  d0,(a0)+
        dbra    d7,.object
        rts

; --- CONTEXT: the 9-bit beam line in d0. VPOSR bit 0 is V8, and VHPOSR
; bits 15-8 are V7-V0.
read_line:
        move.l  VPOSR(a5),d0
        lsr.l   #8,d0
        andi.w  #$1ff,d0
        rts

wait_line:
        bsr.s   read_line
        cmp.w   d1,d0
        bne.s   wait_line
        rts

; --- CONTEXT: byte (row r, plane p, column c) = (3r + 5c + 67p) xor (r / 4)
fill_background:
        moveq   #0,d1
.row:
        moveq   #0,d2
.plane:
        move.w  d1,d0
        mulu.w  #ROW_BYTES,d0
        move.w  d2,d4
        mulu.w  #PLANE_STEP,d4
        add.l   d4,d0
        lea     bitmap,a0
        adda.l  d0,a0
        moveq   #0,d3
.column:
        move.w  d1,d0
        mulu.w  #3,d0
        move.w  d3,d4
        mulu.w  #5,d4
        add.w   d4,d0
        move.w  d2,d4
        mulu.w  #67,d4
        add.w   d4,d0
        move.w  d1,d4
        lsr.w   #2,d4
        eor.w   d4,d0
        move.b  d0,(a0)+
        addq.w  #1,d3
        cmpi.w  #40,d3
        bcs.s   .column
        addq.w  #1,d2
        cmpi.w  #4,d2
        bcs.s   .plane
        addq.w  #1,d1
        cmpi.w  #200,d1
        bcs.s   .row
        rts

        section tables,DATA
; --- CONTEXT: start positions and speeds (the same as START in expected.py)
obj_x:
.n      set     0
        rept    16
        dc.w    3+.n*19
.n      set     .n+1
        endr
.n      set     0
        rept    4
        dc.w    10+.n*19
.n      set     .n+1
        endr
obj_y:
.n      set     0
        rept    16
        dc.w    10+.n*11
.n      set     .n+1
        endr
.n      set     0
        rept    4
        dc.w    14+.n*11
.n      set     .n+1
        endr
obj_speed:
.n      set     0
        rept    OBJ_COUNT
        dc.w    1+.n-(.n/3)*3
.n      set     .n+1
        endr
frames_left:
        dc.w    0
save_address:
        dcb.l   OBJ_COUNT,0

; The blitter reads only chip RAM, so the image, the mask, the screen and
; the save buffers are in chip sections.
        section chip_data,DATA_C
; >>> EXAMPLE 2 of 5: the object image and its mask
        include "object.i"
; <<< END EXAMPLE

; --- CONTEXT: a 320 x 200 NTSC display of four lowres planes
copper:
        dc.w    DIWSTRT,$2c81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0038,DDFSTOP,$00d0
        dc.w    BPLCON0,$4200,BPLCON1,0,BPLCON2,0
        dc.w    BPL1MOD,ROW_BYTES-40,BPL2MOD,ROW_BYTES-40
copper_planes:
        dcb.w   16,0
.c      set     0
        rept    16
        dc.w    COLOR00+.c*2,.c*$111
.c      set     .c+1
        endr
        dc.w    $ffff,$fffe

        section screen,BSS_C
results:
frame_lines:
        ds.w    1                       ; lines for the last frame's blits
        ds.w    7
bitmap:
        ds.b    32000
saves:
        ds.b    OBJ_COUNT*SAVE_BYTES
