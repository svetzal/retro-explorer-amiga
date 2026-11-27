; The world view: a 320 x 144 window on the 128 x 128 tile world, above
; the HUD. Read guidance/techniques/smooth-scrolling.md.
;
; Each display buffer has a ring bitmap: four interleaved planes of 48
; bytes and 168 rows (7 tile rows). It is linear in x and circular in y.
; World pixel (x, y) of plane p is at ring + x/8 + p*48 + (y mod 168)*192.
; A view that moves right uses later bytes, so the ring has 4 more rows
; for that creep. Each buffer keeps the range of tiles that it holds and
; draws only the tiles that a new view needs and it lacks.
;
; Horizontal scroll (HRM node0088, node008B): the data fetch starts one
; word early (DDFSTRT $30) and BPLCON1 delays the picture. Xf is the first
; fetched pixel, 16 * ceil(X0 / 16) - 16, and the delay is Xf + 16 - X0
; for both playfields. Vertical scroll: the plane pointers start at ring
; row (Y0 mod 168). The Copper loads ring row 0 again on the display line
; where the ring wraps (HRM node0047, node0048). At line 188 the Copper
; loads the HUD: rows 144-199 of the buffer's screen bitmap, delay 0.

RING_PLANE  equ 48
RING_ROW    equ PLANES*RING_PLANE
RING_ROWS   equ 7*TILE_SIZE
RING_BYTES  equ (RING_ROWS+4)*RING_ROW
VIEW_HEIGHT equ 144
VIEW_WIDTH  equ 320
FETCH_BYTES equ 42                      ; 21 words: DDFSTRT $30 to $d0
VIEW_MOD    equ RING_ROW-FETCH_BYTES
HUD_MOD     equ ROW_BYTES-FETCH_BYTES
HUD_FIRST   equ VIEW_HEIGHT             ; first screen row of the HUD
    ifd WORLD_BROKE
START_PLASTIC equ 0                     ; for the check only: nothing to spend
START_STEEL equ 0
    else
    ifd WORLD_WORKSHOPS
START_PLASTIC equ 20                    ; for the check only: the line and two
START_STEEL equ 40                      ; workshops
    else
START_PLASTIC equ 10                    ; the resources when the world opens
START_STEEL equ 24
    endif
    endif
WORLD_TILE  equ 2*PLANES*TILE_SIZE*4    ; two copies of 24 rows x 4 planes x 2 words
WORLD_PIXELS equ WORLD_SIZE*TILE_SIZE
VIEW_MAX_X  equ WORLD_PIXELS-VIEW_WIDTH
VIEW_MAX_Y  equ WORLD_PIXELS-VIEW_HEIGHT
SCROLL_SPEED equ 3                      ; pixels for each frame
MAX_PAN_FRAMES equ 4

; More fields of a display buffer (main.s BUF_*).
BUF_RING    equ 32
BUF_LEFT    equ 36                      ; tile columns and rows it holds
BUF_RIGHT   equ 38
BUF_TOP     equ 40
BUF_BOTTOM  equ 42
BUF_VALID   equ 44                      ; byte: the range is set
BUF_PENDING equ 46                      ; changed cells to draw again (word)
BUF_CELLS   equ 48                      ; PENDING_CELLS words
PENDING_CELLS equ 16
WORLD_TILES equ 31                      ; terrain 0-5, buildings 6-30
BUILDING_TILE equ 6
BIN_TILE    equ BUILDING_TILE+20

; The world Copper list (offsets from its start).
WCOP_CON1   equ 8*4+8*8+19*4            ; head, sprite pointers, colours
WCOP_TOP    equ WCOP_CON1+4
WCOP_WRAP   equ WCOP_TOP+PLANES*8
WCOP_HUD    equ WCOP_WRAP+4+PLANES*8
WCOP_BYTES  equ WCOP_HUD+4+PLANES*8+3*4+4

        section code,CODE

; Leave the yards for the world. The view starts on the pile in the centre
; region. Both buffers draw the whole view again.
enter_world:
        st      world_mode
        clr.b   yard_mode
        bsr     clear_list
        move.w  #WORLD_SIZE,map_width
        move.w  #WORLD_SIZE,map_height
        move.l  #world_map,map_terrain
        move.l  #world_occupancy,map_occupancy
        lea     world_occupancy,a0
        move.w  #WORLD_SIZE*WORLD_SIZE/4-1,d0
.occupancy:
        clr.l   (a0)+
        dbra    d0,.occupancy
        clr.w   line_y                  ; items in world pixels (cargo.s)
        clr.w   cargo_left
        move.w  #RING_PLANE-4,cargo_mod
        lea     inventory,a1        ; the world has no stock: it has costs
        moveq   #TOOL_COUNT-1,d0
.stock:
        clr.b   (a1)+
        dbra    d0,.stock
        clr.b   active_tool
        clr.b   yard_turn
        clr.b   placement_error
        clr.b   plastic_total
        clr.b   steel_total
        move.w  #START_PLASTIC,resources
        move.w  #START_STEEL,resources+2
        clr.b   parts                   ; bytes: parts+1 is an odd address
        clr.b   parts+1
        clr.b   parts+2
        move.w  #VIEW_START_X,view_x
        move.w  #VIEW_START_Y,view_y
    ifd KEY_TEST
        move.w  #VIEW_MAX_X-4,view_x    ; for the check only: near the far corner
        move.w  #VIEW_MAX_Y-4,view_y
    endif
        move.w  sim_frames,pan_frames
        lea     buf0,a0
        lea     wcopper0,a1
        bsr     .buffer
        lea     buf1,a0
        lea     wcopper1,a1
.buffer:
        move.l  a1,BUF_COPPER(a0)
        clr.w   BUF_COUNT(a0)
        clr.b   BUF_VALID(a0)
        clr.w   BUF_PENDING(a0)
        st      BUF_DIRTY(a0)
        ; The HUD art: screen rows 144-199 with the palette of six tools.
        movea.l BUF_BITMAP(a0),a2
        lea     HUD_FIRST*ROW_BYTES(a2),a2
        lea     world_hud_art,a1
        move.w  #(200-HUD_FIRST)*ROW_BYTES/4-1,d0
.copy:
        move.l  (a1)+,(a2)+
        dbra    d0,.copy
        bra     build_world_copper

; Move the view by the held keys: SCROLL_SPEED pixels for each frame since
; the last picture, so the speed stays the same when a picture takes more
; than one frame. Keep the view inside the world.
pan_view:
        move.w  sim_frames,d0
        move.w  d0,d1
        sub.w   pan_frames,d0
        move.w  d1,pan_frames
        bne.s   .some
        moveq   #1,d0                   ; no counted frame: the first picture
.some:
        cmpi.w  #MAX_PAN_FRAMES,d0
        bls.s   .frames
        moveq   #MAX_PAN_FRAMES,d0
.frames:
        mulu.w  #SCROLL_SPEED,d0
        move.b  keys_held,d1
        btst    #HELD_RIGHT,d1
        beq.s   .left
        add.w   d0,view_x
.left:
        btst    #HELD_LEFT,d1
        beq.s   .down
        sub.w   d0,view_x
.down:
        btst    #HELD_DOWN,d1
        beq.s   .up
        add.w   d0,view_y
.up:
        btst    #HELD_UP,d1
        beq.s   .clamp
        sub.w   d0,view_y
.clamp:
    ifnd NO_CLAMP
        lea     view_x,a0
        move.w  #VIEW_MAX_X,d1
        bsr     .limit
        lea     view_y,a0
        move.w  #VIEW_MAX_Y,d1
.limit:
        tst.w   (a0)
        bpl.s   .high
        clr.w   (a0)
.high:
        cmp.w   (a0),d1
        bge.s   .inside
        move.w  d1,(a0)
.inside:
    endif
        rts

; a0 = hidden buffer. Draw the tiles that its view lacks, then write the
; view into its Copper list.
paint_world:
        movea.l a0,a3
        bsr     update_edges
    ifnd NO_PENDING
        bsr     draw_pending
    endif
        bra     patch_copper

; d0 = a cell whose building changed. Each buffer draws it again in its
; next picture, if the cell is in its view. A full list redraws the view.
queue_cell:
        movem.l d1/a0,-(sp)
        lea     buf0,a0
        bsr     .buffer
        lea     buf1,a0
        bsr     .buffer
        movem.l (sp)+,d1/a0
        rts
.buffer:
        move.w  BUF_PENDING(a0),d1
        cmpi.w  #PENDING_CELLS,d1
        bcs.s   .add
        clr.b   BUF_VALID(a0)
        rts
.add:
        addq.w  #1,BUF_PENDING(a0)
        add.w   d1,d1
        move.w  d0,BUF_CELLS(a0,d1.w)
        rts

; a3 = buffer. Draw each changed cell that its new range holds.
draw_pending:
        move.w  BUF_PENDING(a3),d7
        beq.s   .done
        clr.w   BUF_PENDING(a3)
        tst.b   BUF_VALID(a3)
        beq.s   .done                   ; the whole view was drawn
        subq.w  #1,d7
        lea     BUF_CELLS(a3),a4
.cell:
        move.w  (a4)+,d6
        move.w  d6,d5
        andi.w  #WORLD_SIZE-1,d5        ; column
        lsr.w   #7,d6                   ; row (WORLD_SIZE = 128)
        cmp.w   BUF_LEFT(a3),d5
        bcs.s   .next
        cmp.w   BUF_RIGHT(a3),d5
        bhi.s   .next
        cmp.w   BUF_TOP(a3),d6
        bcs.s   .next
        cmp.w   BUF_BOTTOM(a3),d6
        bhi.s   .next
        movem.l d7/a4,-(sp)
        bsr     draw_world_tile
        movem.l (sp)+,d7/a4
.next:
        dbra    d7,.cell
.done:
        rts

; a3 = buffer. The view needs tile columns n_left to n_right and rows n_top
; to n_bottom. Draw each needed tile outside the range that the buffer
; holds. Any jump works; a longer jump draws more tiles.
update_edges:
    ifd SHARED_EDGES
        lea     buf0,a4                 ; failure control: one range for both
    else
        movea.l a3,a4
    endif
        moveq   #0,d0
        move.w  view_x,d0
        divu.w  #TILE_SIZE,d0
        move.w  d0,n_left
        moveq   #0,d0
        move.w  view_x,d0
        addi.w  #VIEW_WIDTH-1,d0
        divu.w  #TILE_SIZE,d0
        move.w  d0,n_right
        moveq   #0,d0
        move.w  view_y,d0
        divu.w  #TILE_SIZE,d0
        move.w  d0,n_top
        moveq   #0,d0
        move.w  view_y,d0
        addi.w  #VIEW_HEIGHT-1,d0
        divu.w  #TILE_SIZE,d0
        move.w  d0,n_bottom
        tst.b   BUF_VALID(a4)
        bne.s   .columns
        move.w  n_top,d6                ; the whole view
.all_rows:
        move.w  n_left,d5
.all_columns:
        bsr     draw_world_tile
        addq.w  #1,d5
        cmp.w   n_right,d5
        bls.s   .all_columns
        addq.w  #1,d6
        cmp.w   n_bottom,d6
        bls.s   .all_rows
        bra.s   .store
.columns:
        move.w  n_left,d5               ; new columns, all needed rows
.column:
        cmp.w   BUF_LEFT(a4),d5
        bcs.s   .new_column
        cmp.w   BUF_RIGHT(a4),d5
        bls.s   .next_column
.new_column:
        move.w  n_top,d6
.column_tile:
        bsr     draw_world_tile
        addq.w  #1,d6
        cmp.w   n_bottom,d6
        bls.s   .column_tile
.next_column:
        addq.w  #1,d5
        cmp.w   n_right,d5
        bls.s   .column
        move.w  n_top,d6                ; new rows, all needed columns
.row:
        cmp.w   BUF_TOP(a4),d6
        bcs.s   .new_row
        cmp.w   BUF_BOTTOM(a4),d6
        bls.s   .next_row
.new_row:
        move.w  n_left,d5
.row_tile:
        bsr     draw_world_tile
        addq.w  #1,d5
        cmp.w   n_right,d5
        bls.s   .row_tile
.next_row:
        addq.w  #1,d6
        cmp.w   n_bottom,d6
        bls.s   .row
.store:
        st      BUF_VALID(a4)
        move.w  n_left,BUF_LEFT(a4)
        move.w  n_right,BUF_RIGHT(a4)
        move.w  n_top,BUF_TOP(a4)
        move.w  n_bottom,BUF_BOTTOM(a4)
        rts

; d5 = tile column, d6 = tile row, a3 = buffer. One blit, D = AB + /AC:
; A is the mask, B the tile and C = D the ring, 96 lines (24 rows x 4
; planes) of 2 words. An even column starts on a word; an odd column starts
; 8 pixels into one, so it uses the shifted copy and the other mask.
draw_world_tile:
        bsr     world_tile_at
        mulu.w  #WORLD_TILE,d0
        lea     world_art,a0
        adda.l  d0,a0
        lea     world_masks,a1
        move.w  d5,d0
        mulu.w  #3,d0                   ; byte of the tile column
        btst    #0,d5
        beq.s   .even
        lea     WORLD_TILE/2(a0),a0
        lea     WORLD_TILE/2(a1),a1
        subq.w  #1,d0
.even:
        moveq   #0,d1
        move.w  d6,d1
        divu.w  #7,d1
        swap    d1                      ; row mod 7: the ring's tile row
        mulu.w  #TILE_SIZE*RING_ROW,d1
        add.l   d0,d1
        movea.l BUF_RING(a3),a2
        adda.l  d1,a2
        bsr     wait_blit
        move.w  #$0fca,BLTCON0(a5)
        clr.w   BLTCON1(a5)
        move.l  #-1,BLTAFWM(a5)
        clr.w   BLTAMOD(a5)
        clr.w   BLTBMOD(a5)
        move.w  #RING_PLANE-4,BLTCMOD(a5)
        move.w  #RING_PLANE-4,BLTDMOD(a5)
        move.l  a1,BLTAPT(a5)
        move.l  a0,BLTBPT(a5)
        move.l  a2,BLTCPT(a5)
        move.l  a2,BLTDPT(a5)
        move.w  #(PLANES*TILE_SIZE)<<6|2,BLTSIZE(a5)
        rts

; d5 = tile column, d6 = tile row. Return the tile graphic in d0: a pile,
; a rock, or one of four ground tiles from a hash of the cell.
world_tile_at:
        move.w  d6,d0
        lsl.w   #7,d0                   ; WORLD_SIZE = 128
        add.w   d5,d0
        lea     world_occupancy,a0
        moveq   #0,d1
        move.b  (a0,d0.w),d1
        beq.s   .terrain
        subq.w  #1,d1                   ; the building: its type and facing
        lea     b_type,a0
        moveq   #0,d0
        move.b  (a0,d1.w),d0
        cmpi.b  #6,d0
        bcc.s   .bin
        move.b  b_facing-b_type(a0,d1.w),d1
        subq.w  #2,d0
        lsl.w   #2,d0                   ; the yard tile order (free_tile_index)
        add.w   d1,d0
        addi.w  #BUILDING_TILE,d0
        rts
.bin:
        cmpi.b  #WORKSHOP,d0
        bne.s   .fixed
        add.b   b_facing-b_type(a0,d1.w),d0 ; its part: the tiles after the bins
.fixed:
        addi.w  #BIN_TILE-6,d0
        rts
.terrain:
        lea     world_map,a0
        moveq   #0,d1
        move.b  (a0,d0.w),d1
        moveq   #4,d0
        cmpi.b  #WORLD_PILE,d1
        beq.s   .done
        moveq   #5,d0
        cmpi.b  #WORLD_ROCK,d1
        beq.s   .done
        ; A product of the column and row mixes the cell, so the ground
        ; tiles make no lattice. All arithmetic is on 16-bit words.
        move.w  d5,d0
        mulu.w  #$9e,d0
        move.w  d6,d1
        mulu.w  #$3b,d1
        add.w   d1,d0                   ; a = $9e c + $3b r
        move.w  d6,d1
        lsl.w   #3,d1
        eor.w   d5,d1                   ; c xor 8r
        move.l  d2,-(sp)
        move.w  d5,d2
        lsl.w   #2,d2
        eor.w   d6,d2
        eori.w  #$55,d2                 ; r xor 4c xor $55
        mulu.w  d2,d1
        move.l  (sp)+,d2
        eor.w   d1,d0                   ; h = a xor b
        move.w  d0,d1
        lsr.w   #5,d1
        eor.w   d1,d0                   ; h xor h >> 5
        andi.w  #7,d0
        move.b  ground_tiles(pc,d0.w),d0
.done:
        rts
; Three plain ground tiles, and scrub in one cell of eight.
ground_tiles:
        dc.b    0,1,2,0,1,2,0,3

; a3 = buffer: write the view's delay, plane pointers and wrap into its
; Copper list.
patch_copper:
        movea.l BUF_COPPER(a3),a0
        move.w  view_x,d0
        move.w  d0,d1
        addi.w  #15,d1
        andi.w  #$fff0,d1
        subi.w  #16,d1                  ; Xf: the first fetched pixel
        move.w  d1,d2
        addi.w  #16,d2
        sub.w   d0,d2                   ; delay Xf + 16 - X0, 0 to 15
    ifd WRONG_DELAY
        neg.w   d2                      ; failure control: 16 - delay
        andi.w  #15,d2
    endif
        mulu.w  #$11,d2
        move.w  d2,WCOP_CON1+2(a0)
        asr.w   #3,d1
        ext.l   d1                      ; byte of Xf (-2 at x 0)
        movea.l BUF_RING(a3),a1
        adda.l  d1,a1
        moveq   #0,d0
        move.w  view_y,d0
        divu.w  #RING_ROWS,d0
        swap    d0                      ; ring row of the view's top
        moveq   #0,d3
        move.w  d0,d3
        mulu.w  #RING_ROW,d3
        lea     (a1,d3.l),a2
        lea     WCOP_TOP(a0),a4
        bsr     .pointers
        move.w  #RING_ROWS,d4
        sub.w   d0,d4                   ; view row of ring row 0
        cmpi.w  #VIEW_HEIGHT-1,d4
        bls.s   .wraps
        ; No wrap in the view: on the last line, load the pointers that
        ; the fetch reaches anyway.
        move.w  #VIEW_HEIGHT-1,d4
        move.w  d0,d3
        add.w   d4,d3
        mulu.w  #RING_ROW,d3
        lea     (a1,d3.l),a2
        bra.s   .wait
.wraps:
    ifd NO_WRAP
        move.w  d0,d3                   ; failure control: no reload
        add.w   d4,d3
        mulu.w  #RING_ROW,d3
        lea     (a1,d3.l),a2
    else
        movea.l a1,a2                   ; ring row 0
    endif
.wait:
        addi.w  #FIRST_SHOWN,d4
        lsl.w   #8,d4
        ori.w   #1,d4                   ; WAIT for the line, horizontal 0
        move.w  d4,WCOP_WRAP(a0)
        lea     WCOP_WRAP+4(a0),a4
; a2 = plane 0 address, a4 = 4 pairs of Copper moves.
.pointers:
        move.l  a2,d3
        moveq   #PLANES-1,d5
.plane:
        swap    d3
        move.w  d3,2(a4)
        swap    d3
        move.w  d3,6(a4)
        addq.l  #8,a4
        addi.l  #RING_PLANE,d3
        dbra    d5,.plane
        rts

; a0 = buffer. Write its world Copper list. patch_copper fills the view.
build_world_copper:
        movea.l BUF_COPPER(a0),a2
        lea     world_head,a1
        moveq   #8*2-1,d0
.head:
        move.w  (a1)+,(a2)+
        dbra    d0,.head
        move.w  #SPR0PTH,d1
        move.l  BUF_SPRITE(a0),d0
        bsr     copper_pair
        moveq   #6,d2
.null:
        move.l  #null_sprite,d0
        bsr     copper_pair
        dbra    d2,.null
        lea     palette,a1
        move.w  #COLOR00,d1
        moveq   #15,d2
.colour:
        move.w  d1,(a2)+
        move.w  (a1)+,(a2)+
        addq.w  #2,d1
        dbra    d2,.colour
        lea     pointer_colours,a1
        move.w  #COLOR17,d1
        moveq   #2,d2
.sprite_colour:
        move.w  d1,(a2)+
        move.w  (a1)+,(a2)+
        addq.w  #2,d1
        dbra    d2,.sprite_colour
        move.w  #BPLCON1,(a2)+
        clr.w   (a2)+
        bsr     .view_planes
        move.w  #(FIRST_SHOWN+VIEW_HEIGHT-1)<<8|1,(a2)+
        move.w  #$fffe,(a2)+
        bsr     .view_planes
        move.w  #(FIRST_SHOWN+HUD_FIRST)<<8|1,(a2)+
        move.w  #$fffe,(a2)+
    ifnd NO_HUD_SPLIT
        movea.l BUF_BITMAP(a0),a1
        lea     HUD_FIRST*ROW_BYTES-2(a1),a1
        move.w  #BPL1PTH,d1
        moveq   #PLANES-1,d2
.hud:
        move.l  a1,d0
        bsr     copper_pair
        lea     SCREEN_PLANE(a1),a1
        dbra    d2,.hud
        move.l  #BPLCON1<<16,(a2)+
        move.w  #BPL1MOD,(a2)+
        move.w  #HUD_MOD,(a2)+
        move.w  #BPL2MOD,(a2)+
        move.w  #HUD_MOD,(a2)+
    endif
        move.l  #$fffffffe,(a2)
        rts
.view_planes:
        move.w  #BPL1PTH,d1
        moveq   #PLANES-1,d2
.view_plane:
        moveq   #0,d0
        bsr     copper_pair
        dbra    d2,.view_plane
        rts

; Two Copper moves: register d1 gets the high word of d0, d1 + 2 the low.
copper_pair:
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        rts

    ifd WORLD_PAN
WORLD_REPORT equ 1
    endif
    ifd WORLD_BUILD_VIEW
WORLD_REPORT equ 1
    endif

    ifd WORLD_PAN
; For the check only: move the view along the path, one step for each
; picture, then report the view and the shown buffer's Copper words.
pan_world:
        lea     pan_path,a6
.segment:
        move.w  (a6)+,d7                ; steps
        beq.s   .report
        move.w  (a6)+,pan_dx
        move.w  (a6)+,pan_dy
.step:
        move.w  pan_dx,d0
        add.w   d0,view_x
        move.w  pan_dy,d0
        add.w   d0,view_y
        movem.l d7/a6,-(sp)
        bsr     game_frame
        bsr     show_hidden
        movem.l (sp)+,d7/a6
        subq.w  #1,d7
        bne.s   .step
        bra.s   .segment
.report:
        bra     report_view
    endif

    ifd WORLD_REPORT
; For the check only: the view and the shown buffer's Copper words.
report_view:
        lea     world_report,a0
        move.w  view_x,(a0)+
        move.w  view_y,(a0)+
        movea.l shown,a1
        movea.l BUF_COPPER(a1),a1
        move.w  WCOP_CON1+2(a1),(a0)+
        move.w  WCOP_WRAP(a1),(a0)+
        move.w  WCOP_TOP+2(a1),(a0)+    ; plane 1 pointer at the top
        move.w  WCOP_TOP+6(a1),(a0)+
        move.w  WCOP_WRAP+6(a1),(a0)+   ; plane 1 pointer at the wrap
        move.w  WCOP_WRAP+10(a1),(a0)+
        rts
    endif

        section view_data,DATA
VIEW_START_X equ 64*TILE_SIZE-VIEW_WIDTH/2
VIEW_START_Y equ 64*TILE_SIZE-VIEW_HEIGHT/2
view_x:     dc.w    VIEW_START_X        ; the world pixel at the view's top left
view_y:     dc.w    VIEW_START_Y
pan_frames: dc.w    0                   ; sim_frames at the last pan
n_left:     dc.w    0
n_right:    dc.w    0
n_top:      dc.w    0
n_bottom:   dc.w    0
world_mode: dc.b    0
            even
; The head of each world Copper list. BPLCON2 $24: sprites in front.
world_head:
        dc.w    DIWSTRT,$2c81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0030,DDFSTOP,$00d0
        dc.w    BPLCON0,$4200,BPLCON2,$24
        dc.w    BPL1MOD,VIEW_MOD,BPL2MOD,VIEW_MOD
    ifd WORLD_PAN
; Steps, then dx and dy for each step. It crosses tile columns and rows in
; both directions and the ring wrap in both directions.
pan_path:
    ifd KEY_TEST
        dc.w    66,0,0                  ; the keys move the view (keys.s)
        dc.w    0
    endif
        dc.w    40,3,0
        dc.w    60,0,2
        dc.w    30,-2,-3
        dc.w    6,5,4
        dc.w    25,-1,1
        dc.w    0
pan_dx: dc.w    0
pan_dy: dc.w    0
    endif

        section view_hud,DATA
world_hud_art:
        incbin  "art/world.bin",(WORLD_TILES+1)*WORLD_TILE,(200-HUD_FIRST)*ROW_BYTES
world_digits:
        incbin  "art/world.bin",(WORLD_TILES+1)*WORLD_TILE+(200-HUD_FIRST)*ROW_BYTES,10*PLANES*12
; The workshop for each part, in the format of copy_tile, for the preview.
workshop_previews:
        incbin  "art/world.bin",(WORLD_TILES+1)*WORLD_TILE+(200-HUD_FIRST)*ROW_BYTES+10*PLANES*12,3*TILE_BYTES
; The cost of each tool in the world, for slots 1 to 7: plastic, then
; steel. pack_art.py draws the same costs below the palette, and
; expected.py has them in COSTS.
world_costs:
        dc.b    2,4                     ; gatherer
        dc.b    0,1                     ; belt
        dc.b    2,3                     ; sorter
        dc.b    0,1                     ; bend
        dc.b    1,2                     ; plastic bin
        dc.b    1,2                     ; steel bin
        dc.b    4,6                     ; workshop (workshop.s)
        even

        section world_cells,BSS
; The building number + 1 on each world cell, or 0.
world_occupancy:
        ds.b    WORLD_SIZE*WORLD_SIZE

        section view_art,DATA_C
world_art:
        incbin  "art/world.bin",0,WORLD_TILES*WORLD_TILE
world_masks:
        incbin  "art/world.bin",WORLD_TILES*WORLD_TILE,WORLD_TILE
wcopper0:
        ds.b    WCOP_BYTES
wcopper1:
        ds.b    WCOP_BYTES

; The report for the check, then the two rings. Each ring has two bytes in
; front: at x 0 the hidden first word of the fetch is ring - 2.
        section rings,BSS_C
world_report:
        ds.w    8
        ds.b    2
ring0:  ds.b    RING_BYTES
        ds.b    2
ring1:  ds.b    RING_BYTES
