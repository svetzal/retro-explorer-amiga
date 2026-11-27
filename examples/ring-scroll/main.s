; ring-scroll: scroll a four-plane lowres view smoothly in eight directions
; over a world of 128 x 128 tiles of 24 x 24 pixels, double buffered, with
; a fixed HUD below the view.
;
; There are ten example parts: the ring layout (part 1), the two buffers
; (part 2), the tile masks (part 3), one tile blit into the ring (part 4),
; the edge update with a held tile range for each buffer (part 5), the
; scroll registers for a view position (part 6), the Copper list (part 7),
; the HUD pointers (part 8), the order of the work in one picture (part 9)
; and, in the cargo variants only, blitter objects in world coordinates
; (part 10).
; The context makes test tiles, a test world and a test HUD, moves the view
; along a fixed path of 340 pictures, measures the cost of the edges and
; reports the checkpoint. In the sprites variants it puts eight sprites
; over the HUD.
;
; Sources, read 2026-11-26 from the ADCD 2.1 pages, Wayback copies under
; web.archive.org/web/2026/http://amigadev.elowar.com/read/ADCD_2.1/
; Hardware_Manual_guide (Commodore-Amiga, Amiga Hardware Reference Manual,
; 3rd ed., 1991): scrolling node0087, node0088, node0089, node008A,
; node008B, node008C; data fetch node0072, node0085; pointers node0075;
; Copper node0049, node004B, node004C, node0050; blitter node011F,
; node012A, node012B; sprites node00BA, node00BB, node0159.
; Method: Georg Steger, ScrollingTrick 1.0, Aminet dev/src, 1999
; (Scroller_YUnlimited2: a Copper WAIT resets the plane pointers at the
; line where the display leaves the bitmap).

CUSTOM   equ $dff000
DMACONR  equ $002
VPOSR    equ $004
VHPOSR   equ $006
BLTCON0  equ $040
BLTCON1  equ $042
BLTAFWM  equ $044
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
OpenLibrary equ -552
OwnBlitter equ -456
WaitBlit equ -228
CHECK    equ $100

; >>> EXAMPLE 1 of 10: the ring layout
; Each buffer has a bitmap that is linear in x and circular in y (a ring),
; with four interleaved planes. World pixel (x, y), plane p is at
;   ring + x/8 + p*BW + (y mod HR)*ROW.
; BW = 48 bytes (384 pixels, 16 tiles). The view is 320 pixels wide, so it
; touches at most 15 tiles (360 pixels). A new tile column at x overwrites
; only memory that also holds the column 384 pixels to its left, and the
; view no longer needs that column. HR = 168 rows (7 tile rows). The view
; is 144 lines high, so it touches at most 7 tile rows; a new tile row
; takes the ring slot of the row 7 rows away.
; As x grows, the view moves on through memory by x/8 bytes: up to 384
; bytes over the whole world. TAIL rows after the ring hold that creep. A
; 2-byte pad before the ring holds the early fetch word when x < 16.
TS       equ 24                 ; tile size in pixels
WORLD    equ 128                ; tiles each way
BW       equ 48                 ; bytes in one plane line of the ring
ROW      equ 4*BW               ; one pixel row, 4 planes: 192 bytes
HR       equ 7*TS               ; ring rows: 168
TAIL     equ 4*ROW              ; room for the x creep: 768 bytes
RING     equ HR*ROW+TAIL        ; 33024 bytes, plus the 2-byte pad
VIEW_H   equ 144                ; view lines
TOP      equ 44                 ; first display line (DIWSTRT $2c81)
FETCH    equ 42                 ; 21 words: DDFSTRT $30 .. DDFSTOP $d0
VMOD     equ ROW-FETCH          ; 150: the next row of the same plane
; <<< END EXAMPLE

; --- CONTEXT: the HUD bitmap, the tile store and the test tile types
HUD_H    equ 56
HUD_PL   equ 40
HUD_ROW  equ 4*HUD_PL
    ifd DDF38
HUD_FETCH equ 40                ; control only: no early word
    else
HUD_FETCH equ FETCH
    endif
HMOD     equ HUD_ROW-HUD_FETCH
TILE_V   equ 96*4               ; one version of a tile: 96 lines x 2 words
TILE_B   equ 2*TILE_V           ; aligned and shifted versions
NTYPES   equ 10

; --- CONTEXT: the path, as (dx, dy, pictures) segments, and its end
    ifd FAR
S_X      equ 2460
S_Y      equ 2680
    else
S_X      equ 600
S_Y      equ 900
    endif
PX       set S_X
PY       set S_Y
        section code,CODE              ; AmigaDOS starts at the first hunk
        section path_data,DATA
SEG     macro
        dc.w    \1,\2,\3
PX      set     PX+(\1)*(\3)
PY      set     PY+(\2)*(\3)
        endm
path:
        SEG     3,0,90
        SEG     0,2,120
        SEG     -2,0,40
        SEG     2,-3,50
        SEG     -1,1,37
        SEG     5,4,3
        dc.w    0,0,0
FX       equ PX                 ; final view position
FY       equ PY
; the test window: world pixels [FX, FX+320) x [FY, FY+144) are colour 0
CL       equ FX/TS
OX       equ FX-CL*TS
CR       equ (FX+319)/TS
EX       equ FX+319-CR*TS
RT       equ FY/TS
OY       equ FY-RT*TS
RB       equ (FY+VIEW_H-1)/TS
EY       equ FY+VIEW_H-1-RB*TS

        section code,CODE
; --- CONTEXT: own the blitter, keep other tasks off the CPU, build the test
start:
        move.l  4.w,a6
        lea     gfx_name,a1
        moveq   #0,d0
        jsr     OpenLibrary(a6)
        movea.l d0,a6
        jsr     OwnBlitter(a6)
        jsr     WaitBlit(a6)
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        bsr     make_tiles
        bsr     make_world
        bsr     make_hud
        ; fill both rings with colour 15, so a tile that is not drawn shows
        lea     ring0,a0
        move.w  #(RING+2)/2-1,d0
.p0:    move.w  #$ffff,(a0)+
        dbra    d0,.p0
        lea     ring1,a0
        move.w  #(RING+2)/2-1,d0
.p1:    move.w  #$ffff,(a0)+
        dbra    d0,.p1
        lea     copper0,a0
        bsr     init_copper
        lea     copper1,a0
        bsr     init_copper
        move.w  #S_X,pos_x
        move.w  #S_Y,pos_y
        move.w  #$07ff,DMACON(a5)
        lea     SPR0CTL(a5),a0
        moveq   #7,d1
.dis:   clr.w   (a0)                    ; disarm each sprite
        addq.l  #8,a0
        dbra    d1,.dis
        move.w  #$8240,DMACON(a5)       ; DMAEN, BLTEN
        bsr     picture                 ; buffer 0 at the start
        move.l  #copper0,COP1LC(a5)
        move.w  d0,COPJMP1(a5)
    ifd SPRITES
    ifnd NO_SPREN
        move.w  #$83e0,DMACON(a5)       ; DMAEN, BPLEN, COPEN, BLTEN, SPREN
    else
        move.w  #$83c0,DMACON(a5)       ; control: no sprite DMA
    endif
    else
        move.w  #$83c0,DMACON(a5)       ; DMAEN, BPLEN, COPEN, BLTEN
    endif
        bsr     picture                 ; buffer 1 at the start
        clr.w   cost_n                  ; costs: path pictures only
        clr.w   cost_max
        clr.w   col_max
        clr.w   row_max
; --- CONTEXT: one picture for each step of the path
        lea     path,a4
.seg:   move.w  4(a4),d7
        beq.s   .done
        subq.w  #1,d7
.step:  move.w  (a4),d0
        add.w   d0,pos_x
        move.w  2(a4),d0
        add.w   d0,pos_y
        addq.w  #1,pic_i
        movem.l d7/a4,-(sp)
        bsr     picture
        movem.l (sp)+,d7/a4
        dbra    d7,.step
        addq.l  #6,a4
        bra.s   .seg
.done:
    ifd ODD
        bsr     picture                 ; show the other buffer, same place
    endif
        bsr     bench
; --- CONTEXT: report checkpoint 1 with the result block, then hold (for the check only)
        lea     results,a0
        move.w  pos_x,(a0)
        move.w  pos_y,2(a0)
        movea.l shown,a1
        movea.l BUF_COP(a1),a1
        move.w  COP_CON1+2(a1),4(a0)
        move.w  COP_WRAP(a1),6(a0)
        move.w  cost_n,8(a0)
        move.w  cost_max,10(a0)
        move.w  cost_max_tiles,12(a0)
        move.w  col_max,14(a0)
        move.w  row_max,16(a0)
        move.w  col_n,18(a0)
        move.w  row_n,20(a0)
        move.w  bench_col,22(a0)
        move.w  bench_row,24(a0)
        move.w  bench_one,26(a0)
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  bra.s   .hold

; ---------------------------------------------------------------------------
; >>> EXAMPLE 9 of 10: one picture, drawn into the hidden buffer
; The view position (pos_x, pos_y) has moved. Work in the hidden buffer
; only: restore the cargo, draw the new edge tiles, save and draw the
; cargo, then write the scroll registers into its Copper list. Write that
; list to COP1LC; the Copper starts there at the next vertical blank
; (node0050). Then wait for the frame wrap and swap the buffers. A write in
; line 0 or 1 can miss this frame, so then wait one more frame.
picture:
        bsr     wait_wrap
        bsr     read_line
        move.w  d0,t_start              ; measurement only
        clr.w   tiles_drawn
        clr.w   cols_drawn
        clr.w   rows_drawn
    ifd CARGO
    ifnd RESTORE_LATE
        movea.l hidden,a3
        bsr     restore_cargo
    endif
    endif
        movea.l hidden,a3
        bsr     update_edges
    ifd RESTORE_LATE
        movea.l hidden,a3
        bsr     restore_cargo           ; control: restore after the edges
    endif
        bsr     wait_blit
        bsr     record_cost             ; measurement only
    ifd CARGO
        movea.l hidden,a3
        bsr     draw_cargo
        bsr     wait_blit
    endif
        movea.l hidden,a3
        bsr     patch_copper
        movea.l hidden,a0
        bsr     read_line
        move.l  BUF_COP(a0),COP1LC(a5)
        move.l  a0,shown
        cmpi.w  #2,d0
        bcc.s   .once
        bsr     wait_wrap
.once:  bsr     wait_wrap
        movea.l hidden,a0
        move.l  BUF_OTHER(a0),hidden
        rts
; <<< END EXAMPLE

; --- CONTEXT: d0 = lines since t_start. Keep the worst costs (measurement only).
record_cost:
        bsr     read_line
        sub.w   t_start,d0
        bpl.s   .pos
        addi.w  #263,d0
.pos:   move.w  tiles_drawn,d1
        beq.s   .none
        addq.w  #1,cost_n
        cmp.w   cost_max,d0
        bls.s   .m1
        move.w  d0,cost_max
        move.w  d1,cost_max_tiles
.m1:    tst.w   rows_drawn
        bne.s   .row
        cmp.w   col_max,d0
        bls.s   .none
        move.w  d0,col_max
        move.w  cols_drawn,col_n
        bra.s   .none
.row:   tst.w   cols_drawn
        bne.s   .none
        cmp.w   row_max,d0
        bls.s   .none
        move.w  d0,row_max
        move.w  rows_drawn,row_n
.none:  rts

; --- CONTEXT: measurement only. Draw again tiles that the hidden buffer
; already holds, from display line 60: one tile, one column, one row.
bench:
    ifd HOG
        move.w  #$8400,DMACON(a5)       ; measurement: BLTPRI on
    endif
        movea.l hidden,a3
        bsr     bench_start
        move.w  n_cl,d5
        move.w  n_rt,d6
        bsr     draw_tile
        bsr     bench_end
        move.w  d0,bench_one
        bsr     bench_start
        move.w  n_cl,d5
        move.w  n_rt,d6
.c:     bsr     draw_tile
        addq.w  #1,d6
        cmp.w   n_rb,d6
        bls.s   .c
        bsr     bench_end
        move.w  d0,bench_col
        bsr     bench_start
        move.w  n_cl,d5
        move.w  n_rt,d6
.r:     bsr     draw_tile
        addq.w  #1,d5
        cmp.w   n_cr,d5
        bls.s   .r
        bsr     bench_end
        move.w  d0,bench_row
    ifd HOG
        move.w  #$0400,DMACON(a5)
    endif
        rts
bench_start:
        bsr     wait_wrap
.w:     bsr     read_line
        cmpi.w  #60,d0
        bcs.s   .w
        move.w  d0,t_start
        rts
bench_end:
        bsr     wait_blit
        bsr     read_line
        sub.w   t_start,d0
        rts

; ---------------------------------------------------------------------------
; >>> EXAMPLE 5 of 10: draw only the tiles that the buffer lacks
; Each buffer keeps the tile range that it holds (BUF_CL..BUF_CR columns,
; BUF_RT..BUF_RB rows). Both buffers get the same new tiles, one picture
; apart, so they cannot share one range. Draw each needed column that is
; outside the held columns, for all needed rows. Then draw each needed row
; that is outside the held rows, for all needed columns. A jump of any size
; works; it only draws more tiles. a3 = buffer.
update_edges:
    ifd SHARED_STATE
        lea     buf0,a4                 ; control: one range for both buffers
    else
        movea.l a3,a4
    endif
        moveq   #0,d0
        move.w  pos_x,d0
        divu.w  #TS,d0
        move.w  d0,n_cl
        moveq   #0,d0
        move.w  pos_x,d0
        addi.w  #319,d0
        divu.w  #TS,d0
        move.w  d0,n_cr
        moveq   #0,d0
        move.w  pos_y,d0
        divu.w  #TS,d0
        move.w  d0,n_rt
        moveq   #0,d0
        move.w  pos_y,d0
        addi.w  #VIEW_H-1,d0
        divu.w  #TS,d0
        move.w  d0,n_rb
        tst.w   BUF_VALID(a4)
        bne.s   .partial
        ; the first picture of this buffer: every needed tile
        move.w  n_rt,d6
.ar:    move.w  n_cl,d5
.ac:    bsr     draw_tile
        addq.w  #1,d5
        cmp.w   n_cr,d5
        bls.s   .ac
        addq.w  #1,d6
        cmp.w   n_rb,d6
        bls.s   .ar
        bra     .store
.partial:
        move.w  n_cl,d5
.col:   cmp.w   BUF_CL(a4),d5
        bcs.s   .colnew
    ifnd NO_RIGHT_EDGE
        cmp.w   BUF_CR(a4),d5
        bhi.s   .colnew
    endif
        bra.s   .colnext
.colnew:
        addq.w  #1,cols_drawn
        move.w  n_rt,d6
.cr:    bsr     draw_tile
        addq.w  #1,d6
        cmp.w   n_rb,d6
        bls.s   .cr
.colnext:
        addq.w  #1,d5
        cmp.w   n_cr,d5
        bls.s   .col
        move.w  n_rt,d6
.row:   cmp.w   BUF_RT(a4),d6
        bcs.s   .rownew
        cmp.w   BUF_RB(a4),d6
        bhi.s   .rownew
        bra.s   .rownext
.rownew:
        addq.w  #1,rows_drawn
        move.w  n_cl,d5
.rc:    bsr     draw_tile
        addq.w  #1,d5
        cmp.w   n_cr,d5
        bls.s   .rc
.rownext:
        addq.w  #1,d6
        cmp.w   n_rb,d6
        bls.s   .row
.store:
        move.w  #1,BUF_VALID(a4)
        move.w  n_cl,BUF_CL(a4)
        move.w  n_cr,BUF_CR(a4)
        move.w  n_rt,BUF_RT(a4)
        move.w  n_rb,BUF_RB(a4)
        rts
; <<< END EXAMPLE

; >>> EXAMPLE 4 of 10: one tile into the ring with one blit
; Tile (c, r) starts at byte 3c of a plane line, in ring slot r mod 7.
; For even c that byte is even: the tile is bytes 3c..3c+2 of a 2-word
; blit. For odd c the blit starts one byte early, at 3c - 1. A = the mask
; of the version, B = the tile (aligned or shifted version), C = D = the
; ring. D = AB + /AC ($CA, node011F) keeps the 8 pixels of the next tile.
; No shift. 96 lines = 24 rows x 4 planes; modulo BW - 4 for C and D.
; d5 = column, d6 = row, a3 = buffer.
draw_tile:
        addq.w  #1,tiles_drawn          ; measurement only
        move.w  d6,d0
        mulu.w  #WORLD,d0
        add.w   d5,d0
        lea     world_map,a0
        moveq   #0,d1
        move.b  (a0,d0.l),d1            ; tile type
        mulu.w  #TILE_B,d1
        lea     tiles,a0
        adda.l  d1,a0                   ; aligned version
        lea     mask_even,a1
        move.w  d5,d0
        mulu.w  #3,d0                   ; byte 3c
        btst    #0,d5
        beq.s   .even
        lea     TILE_V(a0),a0           ; shifted version
        lea     mask_odd,a1
        subq.w  #1,d0
.even:  moveq   #0,d1
        move.w  d6,d1
        divu.w  #7,d1
        swap    d1                      ; r mod 7: ring slot
        mulu.w  #TS*ROW,d1
        ext.l   d0
        add.l   d0,d1
        movea.l BUF_RING(a3),a2
        adda.l  d1,a2
        bsr     wait_blit
        move.w  #$0fca,BLTCON0(a5)      ; USEA..USED, D = AB + /AC
        clr.w   BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        clr.w   BLTAMOD(a5)
        clr.w   BLTBMOD(a5)
        move.w  #BW-4,BLTCMOD(a5)
        move.w  #BW-4,BLTDMOD(a5)
        move.l  a1,BLTAPT(a5)
        move.l  a0,BLTBPT(a5)
        move.l  a2,BLTCPT(a5)
        move.l  a2,BLTDPT(a5)
        move.w  #96<<6|2,BLTSIZE(a5)
        rts
; <<< END EXAMPLE

; ---------------------------------------------------------------------------
; >>> EXAMPLE 6 of 10: the scroll registers for view position (X0, Y0)
; Horizontal: the fetch starts one word early (node0089). Each pixel of
; delay moves the picture one pixel right (node0088). So fetch from the
; word Xf = 16*ceil(X0/16) - 16 and delay by d = Xf + 16 - X0 (0..15).
; Screen x 0 then shows world x X0. Both playfields get d (node008B):
; BPLCON1 = d * $11.
; Vertical: the top pointers address ring row Y0 mod 168 (node0087). Ring
; row 0 comes at view line kw = 168 - (Y0 mod 168). If kw < 144, a Copper
; WAIT for that line, then 8 moves, point the planes at ring row 0. If
; not, the same WAIT and moves at the last view line write the pointers
; that the DMA reaches there anyway. a3 = buffer.
patch_copper:
        movea.l BUF_COP(a3),a0
        move.w  pos_x,d0
        move.w  d0,d1
        addi.w  #15,d1
        andi.w  #$fff0,d1
        subi.w  #16,d1                  ; Xf: first fetched pixel
        move.w  d1,d2
        addi.w  #16,d2
        sub.w   d0,d2                   ; delay d = Xf + 16 - X0
    ifd WRONG_DIR
        neg.w   d2                      ; control: 16 - d
        andi.w  #15,d2
    endif
    ifnd PF1_ONLY
        mulu.w  #$11,d2
    endif
        move.w  d2,COP_CON1+2(a0)
        asr.w   #3,d1
        ext.l   d1                      ; byte of Xf (can be -2)
        movea.l BUF_RING(a3),a1
        adda.l  d1,a1                   ; ring + Xf/8
        moveq   #0,d0
        move.w  pos_y,d0
        divu.w  #HR,d0
        swap    d0                      ; ys = Y0 mod HR
        moveq   #0,d3
        move.w  d0,d3
        mulu.w  #ROW,d3
        lea     (a1,d3.l),a2            ; top of the view
        lea     COP_TOP(a0),a4
        bsr     .ptrs
        move.w  #HR,d4
        sub.w   d0,d4                   ; kw: view line of ring row 0
        cmpi.w  #VIEW_H-1,d4
        bls.s   .wraps
        move.w  #VIEW_H-1,d4            ; no wrap in the view
        move.w  d0,d3
        add.w   d4,d3
        mulu.w  #ROW,d3
        lea     (a1,d3.l),a2
        bra.s   .wset
.wraps:
    ifd NO_WRAP
        move.w  d0,d3
        add.w   d4,d3
        mulu.w  #ROW,d3
        lea     (a1,d3.l),a2            ; control: no reload at the wrap
    else
        movea.l a1,a2                   ; ring row 0
    endif
.wset:  addi.w  #TOP,d4
        lsl.w   #8,d4
        ori.w   #$0001,d4               ; WAIT (line, h 0) (node004B)
        move.w  d4,COP_WRAP(a0)
        lea     COP_WRAP+4(a0),a4
        bsr.s   .ptrs
        rts
; a2 = plane 0 address, a4 = 8 Copper moves (BPL1PTH..BPL4PTL)
.ptrs:  move.l  a2,d3
        moveq   #3,d5
.pl:    swap    d3
        move.w  d3,2(a4)
        swap    d3
        move.w  d3,6(a4)
        addq.l  #8,a4
        addi.l  #BW,d3
        dbra    d5,.pl
        rts
; <<< END EXAMPLE

; --- CONTEXT: a0 = Copper list: copy the template, then write the fixed pointers
init_copper:
        movea.l a0,a3
        lea     cop_template,a1
        move.w  #COP_LEN/2-1,d0
.c:     move.w  (a1)+,(a0)+
        dbra    d0,.c
; >>> EXAMPLE 8 of 10: the HUD pointers
; The HUD is its own bitmap, 40 bytes per plane line, interleaved. The
; fetch still starts one word early, so point plane p at hud - 2 + p*40.
; At delay 0 that early word is not shown (node0088). A zero guard word
; before the HUD is the early word of plane 0 in the first row.
    ifnd HUD_SCROLL
        lea     COP_HUD(a3),a4
    ifd DDF38
        lea     hud,a2                  ; control only: fetch from $38
    else
        lea     hud-2,a2
    endif
        move.l  a2,d3
        moveq   #3,d5
.pl:    swap    d3
        move.w  d3,2(a4)
        swap    d3
        move.w  d3,6(a4)
        addq.l  #8,a4
        addi.l  #HUD_PL,d3
        dbra    d5,.pl
    endif
; <<< END EXAMPLE
    ifd SPRITES
; --- CONTEXT: the sprites variant: point the eight channels at their lists
        lea     COP_SPR(a3),a4
        lea     sprites,a2
        move.l  a2,d3
        moveq   #7,d5
.sp:    swap    d3
        move.w  d3,2(a4)
        swap    d3
        move.w  d3,6(a4)
        addq.l  #8,a4
        addi.l  #SPR_LEN,d3
        dbra    d5,.sp
    endif
        rts

; ---------------------------------------------------------------------------
; >>> EXAMPLE 10 of 10: blitter objects in world coordinates (cargo variant)
; Items are 16 x 6 pixels at world pixel positions. Each buffer keeps its
; own saves (BUF_SAVES) and a list of the parts that it drew (BUF_LIST).
; Draw an item only if it meets the view. Its 2-word blit then stays near
; the view, and a spill lands in memory that this frame does not show. An
; item that crosses ring row 167/0 is two blits. Order in each picture:
; restore, then the edges, then save and draw (part 9).
CARGO_N  equ 5
ENTRY    equ 12                         ; addr1.l, lines1.w, addr2.l, lines2.w

; a3 = buffer: copy each save of its list back
restore_cargo:
    ifd NO_RESTORE
        rts                             ; control: no restore
    endif
        movea.l BUF_LIST(a3),a2
        move.w  (a2)+,d7
        beq.s   .done
        movea.l BUF_SAVES(a3),a1
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)      ; USEA, USED, D = A
        clr.w   BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        clr.w   BLTAMOD(a5)
        move.w  #BW-4,BLTDMOD(a5)
        subq.w  #1,d7
.item:  move.l  (a2)+,d0                ; part 1
        move.w  (a2)+,d1
        bsr     wait_blit
        move.l  a1,BLTAPT(a5)
        move.l  d0,BLTDPT(a5)
        lsl.w   #6,d1
        ori.w   #2,d1
        move.w  d1,BLTSIZE(a5)
        move.w  -2(a2),d1
        lsl.w   #2,d1
        lea     (a1,d1.w),a0            ; save of part 2
        move.l  (a2)+,d0
        move.w  (a2)+,d1
        beq.s   .next
        bsr     wait_blit
        move.l  a0,BLTAPT(a5)
        move.l  d0,BLTDPT(a5)
        lsl.w   #6,d1
        ori.w   #2,d1
        move.w  d1,BLTSIZE(a5)
.next:  lea     96(a1),a1
        dbra    d7,.item
.done:
        movea.l BUF_LIST(a3),a2
        clr.w   (a2)
        movea.l hidden,a3
        rts

; a3 = buffer: save and draw each item that meets the view
draw_cargo:
        movea.l BUF_LIST(a3),a2
        move.l  a2,list_base
        clr.w   (a2)+
        movea.l BUF_SAVES(a3),a1
        moveq   #0,d7                   ; item
.item:  bsr     cargo_pos               ; d0 = x, d1 = y; d2 = 0 if absent
        tst.w   d2
        beq     .skip
    ifnd NO_CLIP
        move.w  d0,d2
        addi.w  #16,d2
        cmp.w   pos_x,d2
        ble     .skip                   ; right edge <= X0
        move.w  pos_x,d2
        addi.w  #320,d2
        cmp.w   d2,d0
        bge     .skip                   ; x >= X0 + 320
        move.w  d1,d2
        addq.w  #6,d2
        cmp.w   pos_y,d2
        ble     .skip
        move.w  pos_y,d2
        addi.w  #VIEW_H,d2
        cmp.w   d2,d1
        bge     .skip
    endif
        ; ring address and split
        move.w  d0,d4
        andi.w  #15,d4                  ; shift
        lsr.w   #4,d0
        add.w   d0,d0
        ext.l   d0
        movea.l BUF_RING(a3),a0
        adda.l  d0,a0                   ; ring + word of x (part 2 address)
        moveq   #0,d2
        move.w  d1,d2
        divu.w  #HR,d2
        swap    d2                      ; r0 = y mod HR
        move.w  #HR,d3
        sub.w   d2,d3                   ; rows to the ring end
        cmpi.w  #6,d3
        bls.s   .split
        moveq   #6,d3
.split: moveq   #0,d5
        move.w  d2,d5
        mulu.w  #ROW,d5
        lea     (a0,d5.l),a4            ; part 1 address
        move.w  d3,d5
        lsl.w   #2,d5                   ; lines1
        moveq   #24,d6
        sub.w   d5,d6                   ; lines2
        movea.l list_base,a6
        addq.w  #1,(a6)
        move.l  a4,(a2)+
        move.w  d5,(a2)+
        move.l  a0,(a2)+
        move.w  d6,(a2)+
        ; save part 1, part 2
        bsr     wait_blit
        move.w  #$09f0,BLTCON0(a5)
        clr.w   BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        move.w  #BW-4,BLTAMOD(a5)
        clr.w   BLTDMOD(a5)
        move.l  a4,BLTAPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  d5,d0
        lsl.w   #6,d0
        ori.w   #2,d0
        move.w  d0,BLTSIZE(a5)
        tst.w   d6
        beq.s   .draw
        bsr     wait_blit
        move.w  d5,d0
        lsl.w   #2,d0
        lea     (a1,d0.w),a6
        move.l  a0,BLTAPT(a5)
        move.l  a6,BLTDPT(a5)
        move.w  d6,d0
        lsl.w   #6,d0
        ori.w   #2,d0
        move.w  d0,BLTSIZE(a5)
.draw:  ; draw part 1, part 2: A = mask, B = image, C = D = ring, $CA
        bsr     wait_blit
        move.w  d4,d0
        ror.w   #4,d0                   ; shift to bits 15-12
        move.w  d0,BLTCON1(a5)
        ori.w   #$0fca,d0
        move.w  d0,BLTCON0(a5)
        clr.w   BLTAMOD(a5)
        clr.w   BLTBMOD(a5)
        move.w  #BW-4,BLTCMOD(a5)
        move.w  #BW-4,BLTDMOD(a5)
        move.l  #cargo_mask,BLTAPT(a5)
        move.l  #cargo_image,BLTBPT(a5)
        move.l  a4,BLTCPT(a5)
        move.l  a4,BLTDPT(a5)
        move.w  d5,d0
        lsl.w   #6,d0
        ori.w   #2,d0
        move.w  d0,BLTSIZE(a5)
        tst.w   d6
        beq.s   .drawn
        bsr     wait_blit
        move.w  d5,d0
        lsl.w   #2,d0
        ext.l   d0
        move.l  #cargo_mask,d1
        add.l   d0,d1
        move.l  d1,BLTAPT(a5)
        move.l  #cargo_image,d1
        add.l   d0,d1
        move.l  d1,BLTBPT(a5)
        move.l  a0,BLTCPT(a5)
        move.l  a0,BLTDPT(a5)
        move.w  d6,d0
        lsl.w   #6,d0
        ori.w   #2,d0
        move.w  d0,BLTSIZE(a5)
.drawn: lea     96(a1),a1
.skip:  addq.w  #1,d7
        cmpi.w  #CARGO_N,d7
        bcs     .item
        rts
; <<< END EXAMPLE

; --- CONTEXT: d7 = item. d0 = x, d1 = y in world pixels, d2 = 0 if absent.
; Three items stay still. Item 3 moves along y 1140 from x 880 to 1210.
; Item 4 is there only in pictures 251 to 285.
cargo_pos:
        moveq   #1,d2
        cmpi.w  #4,d7
        bne.s   .live
        cmpi.w  #286,pic_i
        bcc.s   .gone
        cmpi.w  #251,pic_i
        bcc.s   .live
.gone:  moveq   #0,d2
        rts
.live:  lea     cargo_table,a0
        move.w  d7,d0
        lsl.w   #2,d0
        move.w  2(a0,d0.w),d1
        move.w  (a0,d0.w),d0
        cmpi.w  #3,d7
        bne.s   .fixed
        move.w  pic_i,d3
        subi.w  #150,d3
        bpl.s   .m1
        moveq   #0,d3
.m1:    add.w   d3,d3
        cmpi.w  #330,d3
        bls.s   .m2
        move.w  #330,d3
.m2:    add.w   d3,d0
.fixed: rts

; ---------------------------------------------------------------------------
; --- CONTEXT: test tiles. Type 0 = stripes N(x, y) = 1 + ((x + y) / 4) mod 6.
; Types 1..9: colour 0 inside [x0, x1] x [y0, y1], N outside. Each tile is
; stored twice: aligned (t0 t1 t2 00) and shifted (00 t0 t1 t2), 96 lines.
make_tiles:
        lea     tiles,a0
        lea     type_ranges,a1
        moveq   #NTYPES-1,d7
.type:  moveq   #0,d6                   ; y
.y:     moveq   #0,d5                   ; plane
.p:     moveq   #0,d4                   ; 24 bits of this plane line
        moveq   #0,d3                   ; x
.x:     cmp.w   (a1),d3
        blt.s   .n
        cmp.w   2(a1),d3
        bgt.s   .n
        cmp.w   4(a1),d6
        blt.s   .n
        cmp.w   6(a1),d6
        bgt.s   .n
        moveq   #0,d0
        bra.s   .c
.n:     move.w  d3,d0
        add.w   d6,d0
        lsr.w   #2,d0
        ext.l   d0
        divu.w  #6,d0
        swap    d0
        addq.w  #1,d0
.c:     add.l   d4,d4
        btst    d5,d0
        beq.s   .z
        addq.l  #1,d4
.z:     addq.w  #1,d3
        cmpi.w  #TS,d3
        bcs.s   .x
        move.w  d6,d0
        lsl.w   #2,d0
        add.w   d5,d0
        lsl.w   #2,d0                   ; (y*4+p)*4
        move.l  d4,d1
        lsl.l   #8,d1
        move.l  d1,(a0,d0.w)
        lea     TILE_V(a0),a2
        move.l  d4,(a2,d0.w)
        addq.w  #1,d5
        cmpi.w  #4,d5
        bcs.s   .p
        addq.w  #1,d6
        cmpi.w  #TS,d6
        bcs.s   .y
        lea     TILE_B(a0),a0
        addq.l  #8,a1
        dbra    d7,.type
        rts

; --- CONTEXT: test world: type 0 everywhere, the window types in the window
make_world:
        lea     world_map,a0
        move.w  #WORLD*WORLD/4-1,d0
.clr:   clr.l   (a0)+
        dbra    d0,.clr
        move.w  #RT,d6
.r:     moveq   #1,d2                   ; y class: 0 top, 1 middle, 2 bottom
        cmpi.w  #RT,d6
        bne.s   .r1
        moveq   #0,d2
.r1:    cmpi.w  #RB,d6
        bne.s   .r2
        moveq   #2,d2
.r2:    move.w  #CL,d5
.cc:    moveq   #1,d1
        cmpi.w  #CL,d5
        bne.s   .c1
        moveq   #0,d1
.c1:    cmpi.w  #CR,d5
        bne.s   .c2
        moveq   #2,d1
.c2:    move.w  d1,d0
        mulu.w  #3,d0
        add.w   d2,d0
        addq.w  #1,d0                   ; type 1 + xclass*3 + yclass
        move.w  d6,d3
        mulu.w  #WORLD,d3
        add.w   d5,d3
        lea     world_map,a0
        move.b  d0,(a0,d3.l)
        addq.w  #1,d5
        cmpi.w  #CR,d5
        bls.s   .cc
        addq.w  #1,d6
        cmpi.w  #RB,d6
        bls.s   .r
        rts

; --- CONTEXT: test HUD: colour 7 (planes 0, 1, 2) everywhere. In the
; sprites variant, a 16-pixel hole of colour 6 at x 64 in bands 0 to 6.
make_hud:
        lea     hud,a0
        move.w  #HUD_H-1,d0
.r:     moveq   #3*HUD_PL/4-1,d1
.s:     move.l  #-1,(a0)+
        dbra    d1,.s
        moveq   #HUD_PL/4-1,d1
.z:     clr.l   (a0)+
        dbra    d1,.z
        dbra    d0,.r
    ifd SPRITES
        lea     hud+(SPR_ROW0*HUD_ROW)+8,a0
        moveq   #6,d1                   ; bands 0..6
.band:  moveq   #SPR_H-1,d0
        movea.l a0,a1
.hole:  clr.w   (a1)                    ; plane 0 clear: colour 6
        lea     HUD_ROW(a1),a1
        dbra    d0,.hole
        lea     SPR_STEP*HUD_ROW(a0),a0
        dbra    d1,.band
    endif
        rts

; ---------------------------------------------------------------------------
; --- CONTEXT: the blitter wait, the frame wrap and the beam line
wait_blit:
        btst    #14-8,DMACONR(a5)
.b:     btst    #14-8,DMACONR(a5)
        bne.s   .b
        rts
wait_wrap:
        bsr.s   read_line
        move.w  d0,d3
.rise:  bsr.s   read_line
        cmp.w   d3,d0
        bcs.s   .fell
        move.w  d0,d3
        bra.s   .rise
.fell:  rts
read_line:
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
        rts

; ---------------------------------------------------------------------------
        section data,DATA
; --- CONTEXT: the result block (for the check only), then the state
results: ds.w   16
gfx_name: dc.b  "graphics.library",0
        even
; per type: x0, x1, y0, y1 of the colour 0 part (type 0: none)
type_ranges:
        dc.w    99,-1,99,-1
        dc.w    OX,23,OY,23             ; left, top
        dc.w    OX,23,0,23              ; left, middle
        dc.w    OX,23,0,EY              ; left, bottom
        dc.w    0,23,OY,23
        dc.w    0,23,0,23
        dc.w    0,23,0,EY
        dc.w    0,EX,OY,23              ; right
        dc.w    0,EX,0,23
        dc.w    0,EX,0,EY
; >>> EXAMPLE 2 of 10: the two buffers
; A buffer record: its ring, its Copper list, the other buffer, the valid
; flag and held tile range, its cargo saves and its cargo list.
BUF_RING  equ 0
BUF_COP   equ 4
BUF_OTHER equ 8
BUF_VALID equ 12
BUF_CL    equ 14
BUF_CR    equ 16
BUF_RT    equ 18
BUF_RB    equ 20
BUF_SAVES equ 22
BUF_LIST  equ 26
buf0:   dc.l    ring0+2,copper0,buf1
        dc.w    0,0,0,0,0
        dc.l    saves0,list0
buf1:   dc.l    ring1+2,copper1,buf0
        dc.w    0,0,0,0,0
        dc.l    saves1,list1
hidden: dc.l    buf0
shown:  dc.l    buf0
; <<< END EXAMPLE
list0:  dc.w    0
        ds.b    CARGO_N*ENTRY
list1:  dc.w    0
        ds.b    CARGO_N*ENTRY
list_base: dc.l 0
pos_x:  dc.w    0
pos_y:  dc.w    0
pic_i:  dc.w    0
n_cl:   dc.w    0
n_cr:   dc.w    0
n_rt:   dc.w    0
n_rb:   dc.w    0
t_start: dc.w   0
tiles_drawn: dc.w 0
cols_drawn: dc.w 0
rows_drawn: dc.w 0
cost_n: dc.w    0
cost_max: dc.w  0
cost_max_tiles: dc.w 0
col_max: dc.w   0
col_n:  dc.w    0
row_max: dc.w   0
row_n:  dc.w    0
bench_col: dc.w 0
bench_row: dc.w 0
bench_one: dc.w 0
; x, y of the cargo items (item 3 moves, see cargo_pos)
cargo_table:
        dc.w    900,960
        dc.w    1000,950
        dc.w    1100,970
        dc.w    880,1140
        dc.w    1000,1101

        section chip,DATA_C
; >>> EXAMPLE 3 of 10: the tile masks
; One mask for each tile version, 96 lines of 2 words: the 24 pixels of
; the tile set, the 8 pixels of the next tile clear.
mask_even:
        rept    96
        dc.w    $ffff,$ff00
        endr
mask_odd:
        rept    96
        dc.w    $00ff,$ffff
        endr
; <<< END EXAMPLE

; --- CONTEXT: a cargo item, 16 x 6 pixels of colour 9 (planes 0 and 3),
; each line 2 words (the second word takes the shift).
cargo_image:
        rept    6
        dc.w    $ffff,0,0,0,0,0,$ffff,0
        endr
cargo_mask:
        rept    24
        dc.w    $ffff,0
        endr

CMOVE   macro
        dc.w    \1,\2
        endm
PTRS    macro
        CMOVE   BPL1PTH,0
        CMOVE   BPL1PTH+2,0
        CMOVE   BPL1PTH+4,0
        CMOVE   BPL1PTH+6,0
        CMOVE   BPL1PTH+8,0
        CMOVE   BPL1PTH+10,0
        CMOVE   BPL1PTH+12,0
        CMOVE   BPL1PTH+14,0
        endm

cop_template:
; --- CONTEXT: test colours. View colour 0 and HUD colour 7 are the same.
        CMOVE   COLOR00+0,$246
        CMOVE   COLOR00+2,$f00
        CMOVE   COLOR00+4,$0f0
        CMOVE   COLOR00+6,$00f
        CMOVE   COLOR00+8,$ff0
        CMOVE   COLOR00+10,$0ff
        CMOVE   COLOR00+12,$f0f         ; 6: the sprite holes
        CMOVE   COLOR00+14,$246         ; 7: the HUD
        CMOVE   COLOR00+16,$888
        CMOVE   COLOR00+18,$f80         ; 9: cargo
        CMOVE   COLOR00+20,$08f
        CMOVE   COLOR00+22,$8f0
        CMOVE   COLOR00+24,$f08
        CMOVE   COLOR00+26,$0f8
        CMOVE   COLOR00+28,$fff         ; 14: the HUD's early word
        CMOVE   COLOR00+30,$ff8         ; 15: the fill before the tiles
    ifd SPRITES
; --- CONTEXT: the sprites variants: 8 pointers, priority and colours.
; Value 1 of sprites 0..5 has the band colour; values 2 and 3 differ.
; Colours 29..31 (sprites 6 and 7) differ. With S6_OK, colour 29 has the
; band colour, so band 6 is one colour only if sprite 6 shows value 1.
COP_SPR equ *-cop_template
SPTR    set     SPR0PTH
        rept    16
        CMOVE   SPTR,0
SPTR    set     SPTR+2
        endr
        CMOVE   BPLCON2,$0024           ; sprites in front (node0159)
        CMOVE   COLOR00+34,$246         ; 17
        CMOVE   COLOR00+36,$f00
        CMOVE   COLOR00+38,$f00
        CMOVE   COLOR00+42,$246         ; 21
        CMOVE   COLOR00+44,$f00
        CMOVE   COLOR00+46,$f00
        CMOVE   COLOR00+50,$246         ; 25
        CMOVE   COLOR00+52,$f00
        CMOVE   COLOR00+54,$f00
    ifd S6_OK
        CMOVE   COLOR00+58,$246         ; 29
    else
        CMOVE   COLOR00+58,$f00         ; 29
    endif
        CMOVE   COLOR00+60,$f00         ; 30
        CMOVE   COLOR00+62,$f00         ; 31
    else
        CMOVE   BPLCON2,0
    endif

; >>> EXAMPLE 7 of 10: the Copper list of one buffer
; The head: window, fetch $30..$d0 (21 words, node0072, node0089), four
; planes, modulo ROW - 42 = 150 (node008A). Then BPLCON1, 8 moves for the
; top pointers, the WAIT for the wrap line with 8 more moves, and the HUD
; split at line 188: 8 HUD pointer moves, BPLCON1 0 and the HUD modulo
; 160 - 42 = 118. A MOVE takes 4 memory cycle times and a WAIT 6
; (node0049); the 8 moves after WAIT(line, h 0) end before the fetch at $30.
; patch_copper (part 6) writes COP_CON1, COP_TOP and COP_WRAP.
        CMOVE   DIWSTRT,$2c81
        CMOVE   DIWSTOP,$f4c1
    ifd DDF38
        CMOVE   DDFSTRT,$0038           ; control only: normal fetch start
    else
        CMOVE   DDFSTRT,$0030
    endif
        CMOVE   DDFSTOP,$00d0
        CMOVE   BPLCON0,$4200
        CMOVE   BPL1MOD,VMOD
        CMOVE   BPL2MOD,VMOD
COP_CON1 equ *-cop_template
        CMOVE   BPLCON1,0
COP_TOP equ *-cop_template
        PTRS
COP_WRAP equ *-cop_template
        dc.w    $0001,$fffe
        PTRS
        dc.w    ((TOP+VIEW_H)&$ff)<<8|$01,$fffe
    ifnd HUD_SCROLL
COP_HUD equ *-cop_template
        PTRS
    ifnd HUD_DELAY
        CMOVE   BPLCON1,0
    endif
        CMOVE   BPL1MOD,HMOD
        CMOVE   BPL2MOD,HMOD
    endif
; <<< END EXAMPLE
    ifd SPRITES
; --- CONTEXT: the sprites variants: before band 7, colour 29 differs in
; every build, so band 7 is one colour only if sprite 7 shows nothing.
        dc.w    ((TOP+VIEW_H+SPR_ROW0+7*SPR_STEP-2)&$ff)<<8|$01,$fffe
        CMOVE   COLOR00+58,$f00
    endif
        dc.w    $ffff,$fffe
COP_LEN equ *-cop_template

; --- CONTEXT: the sprites variant. Sprite k covers x 64..79 of HUD rows
; SPR_ROW0 + 7k .. + 4 with value 1 (first word set, node00BA, node00BB).
; HSTART $80 + x and VSTART 44 + y for DIWSTRT $2c81.
SPR_ROW0 equ 1
SPR_STEP equ 7
SPR_H    equ 5
SPR_LEN  equ 4+SPR_H*4+4
    ifd SPRITES
sprites:
SV0     set     TOP+VIEW_H+SPR_ROW0
        rept    8
SV1     set     SV0+SPR_H
SH      set     $80+64
        dc.w    (SV0&$ff)<<8|(SH>>1)&$ff
        dc.w    (SV1&$ff)<<8|(SH&1)
        rept    SPR_H
        dc.w    $ffff,$0000
        endr
        dc.w    0,0
SV0     set     SV0+SPR_STEP
        endr
    endif

        section chipbss,BSS_C
copper0: ds.b   COP_LEN
copper1: ds.b   COP_LEN
ring0:  ds.b    RING+2
ring1:  ds.b    RING+2
saves0: ds.b    CARGO_N*96
saves1: ds.b    CARGO_N*96
hud_pad: ds.w   1                       ; the guard word before the HUD
hud:    ds.b    HUD_H*HUD_ROW
tiles:  ds.b    NTYPES*TILE_B

        section bss,BSS
world_map: ds.b WORLD*WORLD
