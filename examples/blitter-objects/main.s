; blitter-objects: move 20 masked objects over a background with the blitter,
; with no visible flicker.
;
; There are nine example parts: take the blitter from the system (part 1),
; the blitter wait (part 2), the object data (part 3), the two display
; buffers (part 4), the save of the background under each object (part 5),
; the cookie-cut draw (part 6), the restore (part 7), the switch to the
; buffer that was drawn (part 8) and the return of the blitter (part 9).
; The context fills both backgrounds, builds both Copper lists, moves the
; objects for FRAMES frames, times one frame and reports the checkpoint.
;
; Sources, read 2026-11-26 from the ADCD 2.1 pages, Wayback copies under
; web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/:
; Hardware_Manual_guide (Commodore-Amiga, Amiga Hardware Reference Manual,
; 3rd ed., 1991): blitter node011A, node011B, node011C, node011F, node0121,
; node0123, node0124, node012D; Copper node0053, node0056; playfield
; node0075; VERTB node0169; registers node001A, node0045, node0060;
; DMACON node0170.
; Includes_and_Autodocs_3._guide: OwnBlitter node030C, DisownBlitter
; node02CA, WaitBlit node0339, Forbid node020C, OpenLibrary node0222,
; CloseLibrary node01F7. Includes_and_Autodocs_2._guide: exec_lib.fd
; node0586, graphics_lib.fd node058C, exec/libraries.i node009F.
; Libraries_Manual_guide (RKM Libraries): node0346, node0368, node0369.

CUSTOM   equ $dff000
DMACONR  equ $002
VPOSR    equ $004
VHPOSR   equ $006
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
CHECK    equ $100

; Library vector offsets: -(30 + 6 x n) for the n-th function line (from 0)
; of exec_lib.fd (node0586) and graphics_lib.fd (node058C), both ##bias 30.
Forbid        equ -132
CloseLibrary  equ -414
OpenLibrary   equ -552
WaitBlit      equ -228
OwnBlitter    equ -456
DisownBlitter equ -462
LIB_VERSION   equ 20          ; exec/libraries.i (node009F)

OBJ_H      equ 6
OBJ_COUNT  equ 20
FRAMES     equ 120
WRAP       equ 288
START_LINE equ 16             ; single-buffer variant: first line of a frame
FIRST_SHOWN equ $2c           ; DIWSTRT line: the first line of the display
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
BITMAP_BYTES equ 32000
    ifd WRONG_MINTERM
COOKIE     equ $0fc0            ; failure control: D = AB loses the background
    else
COOKIE     equ $0fca            ; USEA|USEB|USEC|USED, LF $CA = AB + /AC
    endif

; A buffer record (part 4)
BUF_BITMAP  equ 0
BUF_SAVES   equ 4
BUF_OFFSETS equ 8
BUF_COPPER  equ 12
BUF_COUNT   equ 16
BUF_OTHER   equ 18

        section code,CODE
start:
; >>> EXAMPLE 1 of 9: take the blitter from the system
; OpenLibrary returns the base in d0, or 0. OwnBlitter returns with the
; blitter locked for this task, or sleeps until it is free. The old owner's
; blit can still run, so WaitBlit before the first register write. Never
; call OwnBlitter twice, or a graphics function that owns the blitter, while
; you own it: that locks up (node030C).
        move.l  4.w,a6
        lea     gfx_name,a1
        moveq   #0,d0                   ; any version
        jsr     OpenLibrary(a6)
        move.l  d0,gfx_base
        beq     no_graphics
        movea.l d0,a6
        jsr     OwnBlitter(a6)
    ifd OWN_TWICE
        jsr     OwnBlitter(a6)          ; failure control: the lockup
    endif
        jsr     WaitBlit(a6)
; <<< END EXAMPLE

; --- CONTEXT: keep other tasks off the CPU, then build both buffers
        movea.l gfx_base,a0
        move.w  LIB_VERSION(a0),gfx_version ; for the measurement only
    ifd OWN_PER_FRAME
        movea.l gfx_base,a6
        jsr     DisownBlitter(a6)       ; measurement: own once per frame
    endif
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        lea     bitmap0,a0
        bsr     fill_background
        lea     bitmap1,a0
        bsr     fill_background
        lea     copper0,a1
        lea     bitmap0,a2
        bsr     build_copper
        lea     copper1,a1
        lea     bitmap1,a2
        bsr     build_copper
        move.w  #$0020,DMACON(a5)       ; clear SPREN: no mouse pointer
        lea     copper0,a0
        move.l  a0,COP1LC(a5)
        move.w  #$83c0,DMACON(a5)       ; set DMAEN, BPLEN, COPEN and BLTEN
    ifd BLITTER_PRIORITY
        move.w  #$8400,DMACON(a5)       ; measurement only: set BLTPRI
    endif
        move.w  d0,COPJMP1(a5)

; --- CONTEXT: draw the start positions into buffer 0, then one frame at a time
        lea     buf0,a0
        move.l  a0,hidden
    ifd OWN_PER_FRAME
        bsr     own
    endif
        bsr     draw_hidden
        bsr     wait_blit
    ifd OWN_PER_FRAME
        bsr     disown
    endif
    ifnd SINGLE
        bsr     show_hidden
    endif
        move.w  #FRAMES,frames_left
.frame:
    ifd SINGLE
        move.w  #START_LINE,d1          ; single buffer: start below line 0
        bsr     wait_line               ; and above the display window
    endif
    ifd AUDIT
        bsr     sum_shown               ; for the check only
        move.l  d0,sum_before
    endif
        bsr     read_line
        move.w  d0,start_line           ; for the measurement only
    ifd OWN_PER_FRAME
        bsr     own
    endif
        bsr     move_objects
        bsr     draw_hidden
        bsr     wait_blit
    ifd OWN_PER_FRAME
        bsr     disown
    endif
        bsr     read_line
        sub.w   start_line,d0           ; for the measurement only
        move.w  d0,frame_lines
    ifd AUDIT
        bsr     sum_shown               ; for the check only: the shown
        cmp.l   sum_before,d0           ; buffer must not change while the
        beq.s   .same                   ; hidden one is drawn
        addq.w  #1,audit_bad
.same:
    endif
    ifnd SINGLE
        bsr     show_hidden
    endif
        subq.w  #1,frames_left
        bne     .frame

; >>> EXAMPLE 9 of 9: give the blitter back
; Wait for the last blit, release the blitter, then close the library.
        bsr     wait_blit
        movea.l gfx_base,a6
    ifnd OWN_PER_FRAME
        jsr     DisownBlitter(a6)
    endif
        jsr     OwnBlitter(a6)          ; for the check only: a free blitter
        jsr     DisownBlitter(a6)       ; is owned again at once
        movea.l gfx_base,a1
        move.l  4.w,a6
        jsr     CloseLibrary(a6)
; <<< END EXAMPLE

; --- CONTEXT: report checkpoint 1 with the result block, then hold (for the check only)
        lea     results,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

; --- CONTEXT: no graphics.library: report checkpoint 2 (for the check only)
no_graphics:
        move.l  #2,CHECK+4.w
        move.l  #0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

    ifd OWN_PER_FRAME
own:
        movem.l d0-d1/a0-a1/a6,-(sp)
        movea.l gfx_base,a6
        jsr     OwnBlitter(a6)
        jsr     WaitBlit(a6)
        movem.l (sp)+,d0-d1/a0-a1/a6
        rts
disown:
        movem.l d0-d1/a0-a1/a6,-(sp)
        movea.l gfx_base,a6
        jsr     DisownBlitter(a6)
        movem.l (sp)+,d0-d1/a0-a1/a6
        rts
    endif

; >>> EXAMPLE 2 of 9: wait until the blitter is free
; Write no blitter register while a blit runs. Read DMACONR once first: the
; first read can miss a blit that has not had its first DMA cycle yet.
wait_blit:
        btst    #14-8,DMACONR(a5)       ; BBUSY is bit 14
.busy:
        btst    #14-8,DMACONR(a5)
        bne.s   .busy
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 8 of 9: show the hidden buffer at the next frame start
; Write the hidden buffer's Copper list to COP1LC. The Copper starts again
; at COP1LC at each vertical blank (node0056), and the list sets the plane
; pointers at its top (node0075). So the switch happens at the next frame
; start. Do not draw into the old buffer before that: wait until the beam
; line falls (the frame wrap). A write in line 0 or 1 can come after this
; frame's restart, so it waits for a second wrap. Do not wait for line 0 by
; equality: the system's vertical blank interrupt runs in that line, and the
; CPU does not see it.
show_hidden:
        movea.l hidden,a0
        bsr     read_line
        move.l  BUF_COPPER(a0),COP1LC(a5)
    ifd ZERO_WAIT
.to0:   bsr     read_line               ; failure control: waits for ever
        tst.w   d0
        bne.s   .to0
    else
        move.w  d0,d3                   ; the line of the write
        moveq   #0,d4                   ; wraps to wait for, minus 1
        cmpi.w  #2,d3
        bcc.s   .wrap
        moveq   #1,d4
.wrap:  bsr     read_line
        cmp.w   d3,d0
        bcs.s   .fell
        move.w  d0,d3                   ; still rising
        bra.s   .wrap
.fell:  move.w  d0,d3
        dbra    d4,.wrap
    endif
        bsr     read_line               ; for the check only: after a true
        cmpi.w  #FIRST_SHOWN,d0         ; wrap the beam is above the
        bcs.s   .swap                   ; display; after a false one it is
        addq.w  #1,false_wraps          ; still at the bottom
.swap:
    ifnd DRAW_SHOWN
        movea.l hidden,a0
        move.l  BUF_OTHER(a0),hidden
    endif
        rts

; The 9-bit beam line in d0. VPOSR bit 0 is V8, VHPOSR bits 15-8 are V7-V0
; (node0045). They are two word reads, and the line can change between
; them: line 255 to 256 then reads as line 0. Read VPOSR, VHPOSR and VPOSR
; again, and read again if the two VPOSR words differ.
read_line:
    ifd RACY_LINE
        move.l  VPOSR(a5),d0            ; failure control: one long read
        lsr.l   #8,d0
        andi.w  #$1ff,d0
    else
        move.w  d1,-(sp)
.again: move.w  VPOSR(a5),d0
        move.w  VHPOSR(a5),d1
        cmp.w   VPOSR(a5),d0
        bne.s   .again
        andi.w  #1,d0
        lsl.w   #8,d0
        lsr.w   #8,d1
        or.w    d1,d0
        move.w  (sp)+,d1
    endif
        rts
; <<< END EXAMPLE

; --- CONTEXT: wait until the beam is on line d1
wait_line:
        bsr.s   read_line
        cmp.w   d1,d0
        bne.s   wait_line
        rts

; --- CONTEXT: restore, save and draw in the hidden buffer
draw_hidden:
    ifnd NO_RESTORE
        bsr     restore_all
    endif
        bsr     save_all
        bsr     draw_all
        rts

; --- CONTEXT: d7 = object. Return its byte offset in d1, its shift in d6.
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
        andi.l  #$ffff,d1
        andi.w  #15,d6
        ror.w   #4,d6                   ; shift into bits 15-12
        rts

; >>> EXAMPLE 5 of 9: save the background under every object
; Copy a 2-word rectangle for each object from the hidden buffer: A reads
; the screen, D writes that buffer's save area, LF $F0 (D = A). Save all
; objects before any draw. Record each offset in that buffer's list.
save_all:
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)      ; USEA|USED, LF $F0
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)         ; both word masks $FFFF
        move.w  #SCREEN_MOD,BLTAMOD(a5)
        move.w  #0,BLTDMOD(a5)
        movea.l hidden,a2
        movea.l BUF_SAVES(a2),a3
        movea.l BUF_OFFSETS(a2),a4
        moveq   #0,d7
.object:
        bsr     object_place
        move.l  d1,(a4)+
        movea.l BUF_BITMAP(a2),a1
        adda.l  d1,a1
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
        move.w  #OBJ_COUNT,BUF_COUNT(a2)
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 6 of 9: draw every object with the cookie-cut function
; A = mask, B = image, C = D = the hidden buffer. Where the mask is 1 the
; image goes to the screen, and elsewhere the screen stays (LF $CA). A and
; B shift right by the same amount. The blit is one word wider than the
; object, so the shifted bits have room.
draw_all:
        bsr     wait_blit
        move.l  #-1,BLTAFWM(a5)
        move.w  #0,BLTAMOD(a5)
        move.w  #0,BLTBMOD(a5)
        move.w  #SCREEN_MOD,BLTCMOD(a5)
        move.w  #SCREEN_MOD,BLTDMOD(a5)
        movea.l hidden,a3
        moveq   #0,d7
.object:
        bsr     object_place
        movea.l BUF_BITMAP(a3),a1
        adda.l  d1,a1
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

; >>> EXAMPLE 7 of 9: put the background back in the hidden buffer
; Copy each save of THIS buffer back to its offset in this buffer. The other
; buffer's saves are from other positions (the wrong-saves control).
restore_all:
        movea.l hidden,a2
        move.w  BUF_COUNT(a2),d7
        beq.s   .done                   ; nothing drawn in it yet
        movea.l BUF_BITMAP(a2),a0
    ifd WRONG_SAVES
        movea.l BUF_OTHER(a2),a2        ; failure control
    endif
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)
        move.w  #0,BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        move.w  #0,BLTAMOD(a5)
        move.w  #SCREEN_MOD,BLTDMOD(a5)
        movea.l BUF_SAVES(a2),a3
        movea.l BUF_OFFSETS(a2),a4
        subq.w  #1,d7
.object:
        movea.l a0,a1
        adda.l  (a4)+,a1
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
.done:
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

; --- CONTEXT: copy the Copper list template to a1, with planes at a2
build_copper:
        lea     copper_template,a0
        move.w  #COPPER_WORDS-1,d0
.copy:  move.w  (a0)+,(a1)+
        dbra    d0,.copy
        lea     COPPER_PLANES-COPPER_WORDS*2(a1),a1
        move.w  #BPL1PTH,d1
        moveq   #3,d2
.pointer:
        move.l  a2,d0
        swap    d0
        move.w  d1,(a1)+
        move.w  d0,(a1)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a1)+
        move.w  d0,(a1)+
        addq.w  #2,d1
        lea     PLANE_STEP(a2),a2
        dbra    d2,.pointer
        rts

; --- CONTEXT: d0 = a rotate-and-add sum of the shown bitmap (for the check only)
    ifd AUDIT
sum_shown:
        movea.l hidden,a0
    ifnd DRAW_SHOWN
        movea.l BUF_OTHER(a0),a0        ; the shown buffer is the other one
    endif
        movea.l BUF_BITMAP(a0),a0
        moveq   #0,d0
        move.w  #BITMAP_BYTES/4-1,d1
.sum:   rol.l   #1,d0
        add.l   (a0)+,d0
        dbra    d1,.sum
        rts
    endif

; --- CONTEXT: a0 = bitmap. Byte (row r, plane p, column c) = (3r + 5c + 67p) xor (r / 4)
fill_background:
        movea.l a0,a3
        moveq   #0,d1
.row:
        moveq   #0,d2
.plane:
        move.w  d1,d0
        mulu.w  #ROW_BYTES,d0
        move.w  d2,d4
        mulu.w  #PLANE_STEP,d4
        add.l   d4,d0
        movea.l a3,a0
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
gfx_name:
        dc.b    "graphics.library",0
        even
gfx_base:       dc.l    0
sum_before:     dc.l    0
frames_left:    dc.w    0
start_line:     dc.w    0

; >>> EXAMPLE 4 of 9: two display buffers
; Each buffer has its own bitmap, its own save area, its own list of save
; offsets and its own Copper list. `hidden` names the buffer to draw into.
; The other one is on the screen.
hidden:         dc.l    0
buf0:   dc.l    bitmap0,saves0,offsets0,copper0
        dc.w    0                       ; saves in the list
        dc.l    buf1
buf1:   dc.l    bitmap1,saves1,offsets1,copper1
        dc.w    0
        dc.l    buf0
offsets0:       dcb.l   OBJ_COUNT,0
offsets1:       dcb.l   OBJ_COUNT,0
; <<< END EXAMPLE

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

; --- CONTEXT: a 320 x 200 NTSC display of four lowres planes
copper_template:
        dc.w    DIWSTRT,FIRST_SHOWN<<8|$81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0038,DDFSTOP,$00d0
        dc.w    BPLCON0,$4200,BPLCON1,0,BPLCON2,0
        dc.w    BPL1MOD,ROW_BYTES-40,BPL2MOD,ROW_BYTES-40
template_planes:
        dcb.w   16,0
.c      set     0
        rept    16
        dc.w    COLOR00+.c*2,.c*$111
.c      set     .c+1
        endr
        dc.w    $ffff,$fffe
template_end:
COPPER_PLANES equ template_planes-copper_template
COPPER_WORDS  equ (template_end-copper_template)/2

; The blitter reads only chip RAM, so the image, the mask, the bitmaps and
; the save areas are in chip sections.
        section chip_data,DATA_C
; >>> EXAMPLE 3 of 9: the object image and its mask
        include "object.i"
; <<< END EXAMPLE

; --- CONTEXT: the result block that the check reads, then the buffers
        section screen,BSS_C
results:
frame_lines:    ds.w    1               ; +0 lines for the last frame's blits
gfx_version:    ds.w    1               ; +2 lib_Version of graphics.library
audit_bad:      ds.w    1               ; +4 frames that changed the shown bitmap
false_wraps:    ds.w    1               ; +6 wraps seen below the display start
                ds.b    24
copper0:        ds.w    COPPER_WORDS    ; +32
                ds.b    160-COPPER_WORDS*2
copper1:        ds.w    COPPER_WORDS    ; +192
                ds.b    320-COPPER_WORDS*2
bitmap0:        ds.b    BITMAP_BYTES    ; +512
bitmap1:        ds.b    BITMAP_BYTES    ; +32512
saves0:         ds.b    OBJ_COUNT*SAVE_BYTES
saves1:         ds.b    OBJ_COUNT*SAVE_BYTES
