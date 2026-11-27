; Salvage Line: display setup and tutorial loop.
; Amiga Hardware Reference Manual, 3rd ed., ch. 2, ch. 3, ch. 7 and app. B.
; Ch. 3 basic NTSC playfield: 320 pixels / 8 = 40 bytes per row per plane.
; 200 rows * 40 bytes = 8000 bytes per plane. Four planes give 16 colours.

CUSTOM   equ $dff000
VPOSR    equ $004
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
SPR0PTH  equ $120
SPR0CTL  equ $142
SPRCTL_STRIDE equ 8
COLOR00  equ $180
COLOR17  equ $1a2
STEP_FRAMES equ 5
PLANES   equ 4
PLANE_BYTES equ 8000            ; size of one plane's data
; The screen is an interleaved bitmap: row r holds plane 0 to plane 3, 40
; bytes each. One blit can then cover all four planes of an item.
ROW_BYTES equ PLANES*40
SCREEN_PLANE equ 40
SCREEN_BYTES equ PLANES*PLANE_BYTES
FIRST_SHOWN equ $2c             ; DIWSTRT line: the first line of the display
AUDIT_FRAMES equ 60

; Library vector offsets: -(30 + 6 x n) for the n-th function of
; exec_lib.fd and graphics_lib.fd (Includes_and_Autodocs_2 node0586,
; node058C). Read guidance/techniques/blitter-objects.md.
Forbid   equ -132
OpenLibrary equ -552
OwnBlitter equ -456
WaitBlit equ -228
CHECK    equ $100

; A display buffer: its bitmap, cargo saves, cargo draw list, Copper list,
; pointer sprite and tile cache, then its world view (view.s BUF_*). The program draws into the buffer that
; `hidden` names, while the other one shows. Read the double buffering part
; of guidance/techniques/blitter-objects.md.
BUF_BITMAP equ 0
BUF_SAVES  equ 4
BUF_DRAWS  equ 8
BUF_COPPER equ 12
BUF_SPRITE equ 16
BUF_DRAWN  equ 20
BUF_COUNT  equ 24
BUF_DIRTY  equ 26
BUF_OTHER  equ 28

; Point a register at an offset in the hidden bitmap.
screen  macro
        movea.l hidden,\2
        movea.l BUF_BITMAP(\2),\2
        lea     \1(\2),\2
        endm

        section code,CODE
start:
        ; Own the blitter for the life of the program. The program turns
        ; off all DMA and makes no system call after this, so it never
        ; gives the blitter back (Autodocs OwnBlitter, node030C).
        move.l  4.w,a6
        lea     gfx_name,a1
        moveq   #0,d0
        jsr     OpenLibrary(a6)
        tst.l   d0
        beq     no_graphics
        movea.l d0,a6
        jsr     OwnBlitter(a6)
        jsr     WaitBlit(a6)
        move.l  4.w,a6
        jsr     Forbid(a6)
        bsr     init_keys
        lea     CUSTOM,a5
        move.w  #$8240,DMACON(a5)   ; set master and blitter DMA for the first draw
        lea     planes,a0           ; both buffers start with the same picture
        lea     planes1,a1
        move.w  #SCREEN_BYTES/4-1,d0
.twin:
        move.l  (a0)+,(a1)+
        dbra    d0,.twin
        move.l  #buf0,hidden
        bsr     generate_world
    ifd WORLD_TEST
        lea     world_map,a0        ; for the check only: report the map
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
        bra     hold
    endif
        bsr     init_tutorial
    ifd WORLD_PAN
        bsr     enter_world
    endif
    ifd WORLD_START
        bsr     enter_world         ; to try the world without the tutorial
    endif
    ifd WORLD_BUILD
        bsr     enter_world         ; for the check only
        bsr     world_build_view
    endif
    ifd TEST_LINE
        bsr     test_line
    endif
    ifd NEXT_WORLD
        move.w  #NEXT_X+8,d0        ; for the check only: click Next Yard
        move.w  #TOOL_Y+8,d1
        bsr     click_screen
    endif
    ifd TEST_YARD
        bsr     test_free_yard
    endif
        st      buf0+BUF_DIRTY
        st      buf1+BUF_DIRTY
        bsr     draw_hidden

        lea     buf0,a0
        bsr     build_copper
        lea     buf1,a0
        bsr     build_copper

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
        move.l  buf0+BUF_COPPER,COP1LC(a5)
    ifnd PLANES_OFF
        move.w  #$83e0,DMACON(a5)   ; set master, bitplane, Copper, blitter and sprite DMA
    else
        move.w  #$82e0,DMACON(a5)   ; failure control: Copper runs without bitplanes
    endif
        move.w  d0,COPJMP1(a5)

        ; Show the first buffer for one full frame before the checkpoint.
        bsr     show_hidden
        bsr     wait_wrap
    ifd WORLD_BUILD
        bsr     game_frame          ; for the check only: buffer 1 draws
        bsr     show_hidden
        bsr     world_build
        bsr     game_frame          ; each buffer draws the changed cells
        bsr     show_hidden
        bsr     game_frame
        bsr     show_hidden
    ifd WORLD_BUILD_VIEW
    ifd WORLD_CARGO
        move.w  #299,d0             ; for the check only: run the line, then
.cargo_steps:                       ; draw its items in both buffers
        move.w  d0,-(sp)
        bsr     advance_line
        move.w  (sp)+,d0
        dbra    d0,.cargo_steps
        bsr     clear_moved
        st      redraw              ; as a step in play does: repaint the HUD
        bsr     game_frame
        bsr     show_hidden
        bsr     game_frame
        bsr     show_hidden
    endif
        bsr     report_view
        lea     world_report,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
        bra     hold
    else
        move.w  #299,d0
.world_steps:
        move.w  d0,-(sp)
        bsr     advance_line
        move.w  (sp)+,d0
        dbra    d0,.world_steps
        bsr     clear_moved
    endif
    endif
    ifd WORLD_PAN
        bsr     pan_world           ; for the check only
        lea     world_report,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
        bra     hold
    endif
    ifd AUDIT
        bsr     add_server
        move.w  #AUDIT_FRAMES,d7
.audit:
        move.w  d7,-(sp)
        bsr     game_frame
        bsr     show_hidden
        addq.w  #1,audit_frames     ; for the check only
        move.w  (sp)+,d7
        subq.w  #1,d7
        bne.s   .audit
        bsr     remove_server
    endif
    ifd REAL_TIME
        ; For the check only: slow pictures, real-time steps.
        bsr     add_server
.real_time:
        bsr     game_frame
        addq.w  #1,pictures
        bsr     show_hidden
        cmpi.w  #RT_FRAMES,sim_frames
        bcs.s   .real_time
        cmpi.b  #STEP_FRAMES,step_phase
        bcc.s   .real_time              ; a held step is still to come
        bsr     remove_server
    endif
    ifd CARGO_COST
        bsr     measure_cargo
    endif
    ifd KEY_PRESS_TEST
    ifd KEY_TURNS
        bsr     enter_yard          ; for the check only
    endif
        moveq   #KEY_PICTURES-1,d7  ; for the check only: the key script
.keys:
        move.w  d7,-(sp)
        bsr     game_frame
        bsr     show_hidden
        move.w  (sp)+,d7
        dbra    d7,.keys
    endif
        movea.l shown,a0            ; for the check only: the shown
        movea.l BUF_SPRITE(a0),a0   ; pointer sprite's control words
        move.l  (a0),pointer_words
        lea     game_state,a0
        move.l  #1,CHECK+4.w
        move.l  a0,CHECK+8.w
        move.l  #"CHKP",CHECK.w
    ifd TEST_LINE
        bra.s   hold
    endif
    ifd KEY_PRESS_TEST
        bra.s   hold
    endif
    ifd WORLD_BUILD
        bra     hold
    endif
    ifd TEST_YARD
    ifnd MOTION_DEMO
        bra.s   hold
    endif
    endif
        bsr     add_server
.frame:
        bsr     game_frame
        bsr     show_hidden
        bra.s   .frame
hold:
        bra.s   hold

; No graphics.library: report checkpoint 2 (for the check only).
no_graphics:
        move.l  #2,CHECK+4.w
        clr.l   CHECK+8.w
        move.l  #"CHKP",CHECK.w
        bra.s   hold

; One frame of the game, drawn into the hidden buffer.
game_frame:
    ifd AUDIT
        bsr     sum_shown           ; for the check only
        move.l  d0,-(sp)
    endif
        bsr     hold_state
        bsr     erase_cargo
        bsr     read_mouse
        bsr     poll_keys
        tst.b   world_mode
        beq.s   .keys_done
        bsr     pan_view
.keys_done:
    ifd MAIN_STEP
        bsr     line_frame              ; failure control: one step each 5 pictures
    endif
        bsr     draw_hidden
    ifd REAL_TIME
        bsr     wait_wrap               ; for the check only: a picture that
.slow:  bsr     read_line               ; takes about 2 frames
        cmpi.w  #130,d0
        bcs.s   .slow
    endif
        bsr     release_state
    ifd AUDIT
        bsr     wait_blit
        bsr     sum_shown           ; for the check only: the shown buffer
        cmp.l   (sp)+,d0            ; must not change while the hidden
        beq.s   .same               ; one is drawn
        addq.w  #1,audit_bad
.same:
    endif
        rts

; Hold the simulation state for one picture. Record the step count, so the
; check can see a step that ran during the picture.
hold_state:
    ifnd NO_HOLD
        st      sim_hold
    endif
        move.b  step_phase,view_phase
        move.w  step_count,held_steps
        rts

release_state:
        move.w  step_count,d0
        cmp.w   held_steps,d0
        beq.s   .whole
        addq.w  #1,torn                 ; for the check only
.whole:
        clr.b   sim_hold
        rts

; A repaint request marks both buffers. Repaint the hidden one after its
; cargo is gone, then draw the cargo and the pointer over it.
draw_hidden:
        tst.b   redraw
        beq.s   .paint
        clr.b   redraw
        st      buf0+BUF_DIRTY
        st      buf1+BUF_DIRTY
.paint:
        movea.l hidden,a0
        tst.b   world_mode
        beq.s   .dirty
        bsr     paint_world         ; the world view changes in each picture
        movea.l hidden,a0
        tst.b   BUF_DIRTY(a0)
        beq.s   .cargo
        clr.b   BUF_DIRTY(a0)
        bsr     paint_world_hud
        bra.s   .cargo
.dirty:
        tst.b   BUF_DIRTY(a0)
        beq.s   .cargo
        clr.b   BUF_DIRTY(a0)
        bsr     paint_frame
.cargo:
        bsr     draw_cargo
        bra     place_pointer

; Sprite 0 is the pointer: a crosshair centred on the mouse. Write its
; control words into the hidden buffer's sprite, so they change with the
; display switch. With DIWSTRT $2c81, playfield pixel (x, y) is HSTART
; $80 + x and VSTART 44 + y. Read guidance/techniques/hardware-sprites.md.
place_pointer:
        movea.l hidden,a0
        movea.l BUF_SPRITE(a0),a0
        move.w  mouse_y,d0
        addi.w  #FIRST_SHOWN-2,d0   ; VSTART of the top row
        move.w  d0,d1
        addq.w  #POINTER_ROWS,d1    ; VSTOP: the line after the last row
        move.w  mouse_x,d2
        addi.w  #$80-2,d2           ; HSTART of the left pixel
        lsl.w   #8,d0
        move.w  d2,d3
        lsr.w   #1,d3
        move.b  d3,d0               ; SPRxPOS: VSTART 7-0, HSTART 8-1
        lsl.w   #8,d1
        andi.w  #1,d2
        move.b  d2,d1               ; SPRxCTL: VSTOP 7-0, HSTART bit 0
        move.w  d0,(a0)+
        move.w  d1,(a0)
        rts

; a0 = buffer. Write its Copper list: the display, its plane pointers, its
; pointer sprite, null sprites for channels 1 to 7 and the colours.
build_copper:
        tst.b   world_mode
        bne     build_world_copper
        movea.l BUF_COPPER(a0),a2
        lea     copper_head,a1
        moveq   #COPPER_HEAD/2-1,d0
.head:
        move.w  (a1)+,(a2)+
        dbra    d0,.head
        movea.l BUF_BITMAP(a0),a1
        move.w  #BPL1PTH,d1
        moveq   #PLANES-1,d2
.plane:
        move.l  a1,d0
        bsr.s   .pointer
        lea     SCREEN_PLANE(a1),a1
        dbra    d2,.plane
        move.w  #SPR0PTH,d1
        move.l  BUF_SPRITE(a0),d0
        bsr.s   .pointer
        moveq   #6,d2
.null:
        move.l  #null_sprite,d0
        bsr.s   .pointer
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
        move.l  #$fffffffe,(a2)
        rts
; Two Copper moves: register d1 gets the high word of d0, d1 + 2 the low.
.pointer:
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        swap    d0
        move.w  d1,(a2)+
        move.w  d0,(a2)+
        addq.w  #2,d1
        rts

; Show the hidden buffer from the next frame start. The Copper starts again
; at COP1LC at each vertical blank (HRM node0056), and its list sets the
; plane and sprite pointers. Wait for the frame wrap before drawing into
; the old buffer. A write in line 0 or 1 can come after this frame's
; restart, so it waits for a second wrap.
show_hidden:
        movea.l hidden,a0
        bsr     read_line
        move.l  BUF_COPPER(a0),COP1LC(a5)
        move.l  a0,shown
        move.w  d0,d3
        cmpi.w  #2,d3
        bcc.s   .once
        bsr.s   wait_wrap
.once:
        bsr.s   wait_wrap
    ifnd DRAW_SHOWN
        movea.l hidden,a0
        move.l  BUF_OTHER(a0),hidden
    endif
        rts

; Wait until the beam line falls: the frame wrap. Do not wait for line 0 by
; equality. The system's vertical blank interrupt runs in that line.
wait_wrap:
        bsr.s   read_line
        move.w  d0,d3
.rise:
        bsr.s   read_line
        cmp.w   d3,d0
        bcs.s   .fell
        move.w  d0,d3
        bra.s   .rise
.fell:
        rts

; The 9-bit beam line in d0. VPOSR bit 0 is V8 and VHPOSR bits 15-8 are
; V7-V0 (HRM node0045). The line can change between the two reads, so read
; VPOSR again and repeat if it changed.
read_line:
        move.w  d1,-(sp)
.again:
        move.w  VPOSR(a5),d0
        move.w  VHPOSR(a5),d1
        cmp.w   VPOSR(a5),d0
        bne.s   .again
        andi.w  #1,d0
        lsl.w   #8,d0
        lsr.w   #8,d1
        or.w    d1,d0
        move.w  (sp)+,d1
        rts

    ifd AUDIT
; d0 = a rotate-and-add sum of the shown bitmap (for the check only).
sum_shown:
        movea.l shown,a0
        movea.l BUF_BITMAP(a0),a0
        move.w  #SCREEN_BYTES/4-1,d1
        moveq   #0,d0
.sum:
        rol.l   #1,d0
        add.l   (a0)+,d0
        dbra    d1,.sum
        rts
    endif

paint_frame:
        tst.b   yard_mode
        bne     paint_free_yard
        bra     paint_yard

        include "tutorial.s"
        include "yard.s"
        include "cargo.s"
        include "rates.s"
        include "line.s"
        include "sim.s"
        include "world.s"
        include "view.s"
        include "keys.s"
        include "worldplay.s"
        include "workshop.s"

        section display,DATA_C
; The start of each Copper list. BPLCON2 $24 puts every sprite in front of
; the playfield, in both priority fields (hardware-sprites guide).
copper_head:
        dc.w    DIWSTRT,$2c81,DIWSTOP,$f4c1
        dc.w    DDFSTRT,$0038,DDFSTOP,$00d0
        dc.w    BPLCON0,$4200,BPLCON1,0,BPLCON2,$24
        dc.w    BPL1MOD,ROW_BYTES-40,BPL2MOD,ROW_BYTES-40
COPPER_HEAD equ *-copper_head
COPPER_BYTES equ COPPER_HEAD+(PLANES+8)*8+19*4+4
copper0:
        ds.b    COPPER_BYTES
copper1:
        ds.b    COPPER_BYTES
; A sprite: its control words, two words for each row, then two zero
; words. Only the first word of a row is set, so the crosshair is colour
; 17 (HRM node00BC, node00D0).
POINTER_ROWS equ 5
pointer0:
        dc.w    0,0
        dc.w    $2000,0,$2000,0,$f800,0,$2000,0,$2000,0
        dc.w    0,0
pointer1:
        dc.w    0,0
        dc.w    $2000,0,$2000,0,$f800,0,$2000,0,$2000,0
        dc.w    0,0
null_sprite:
        dc.w    0,0
palette:
        incbin  "art/tutorial.bin",0,16*2
planes:
        incbin  "art/tutorial.bin",32,PLANES*PLANE_BYTES

        section second_screen,BSS_C
planes1:
        ds.b    SCREEN_BYTES

        section buffers,DATA
gfx_name:
        dc.b    "graphics.library",0
        even
pointer_colours:
        dc.w    $fff,0,0
held_steps:
        dc.w    0
hidden:
        dc.l    buf0
shown:                              ; the buffer that COP1LC names
        dc.l    buf0
buf0:   dc.l    planes,cargo_saved0,cargo_draws0,copper0,pointer0,yard_drawn
        dc.w    0                   ; cargo items drawn
        dc.b    0,0                 ; repaint needed, pad
        dc.l    buf1
        dc.l    ring0               ; the world view (view.s)
        dc.w    0,0,0,0             ; tile columns and rows it holds
        dc.b    0,0                 ; the range is set, pad
        dc.w    0                   ; changed cells to draw again
        dcb.w   PENDING_CELLS,0
buf1:   dc.l    planes1,cargo_saved1,cargo_draws1,copper1,pointer1,yard_drawn1
        dc.w    0
        dc.b    0,0
        dc.l    buf0
        dc.l    ring1
        dc.w    0,0,0,0
        dc.b    0,0
        dc.w    0
        dcb.w   PENDING_CELLS,0
; The tile cache of each buffer: the tile last drawn in each cell of the
; view, or -1.
yard_drawn:
        dcb.w   YARD_CELLS,-1
yard_drawn1:
        dcb.w   YARD_CELLS,-1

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
