; The keyboard: keyboard.device KBD_READMATRIX, polled once for each
; picture from the main loop, inside the state hold. Read
; guidance/techniques/keyboard-input.md and examples/keyboard-matrix.
;
; Key n is bit (n MOD 8) of byte (n DIV 8) of the matrix, 1 = down
; (Includes_and_Autodocs_2 node050F). On Kickstart 1.3 the length must be
; exactly 13. The request completes at once, so DoIO does not wait and
; Forbid holds (keyboard-input guide). Kickstart 1.3 has no CreateMsgPort,
; so the reply port is built by hand (exec/ports.i node009D, exec/lists.i
; node0081, exec/io.i node0098).

FindTask     equ -294
AllocSignal  equ -330
OpenDevice   equ -444
DoIO         equ -456
NT_MSGPORT   equ 4
LN_TYPE      equ 8
MP_FLAGS     equ 14
MP_SIGBIT    equ 15
MP_SIGTASK   equ 16
MP_MSGLIST   equ 20
MP_SIZE      equ 34
MN_REPLYPORT equ 14
MN_LENGTH    equ 18
IO_COMMAND   equ 28
IO_LENGTH    equ 36
IO_DATA      equ 40
IOSTD_SIZE   equ 48
KBD_READMATRIX equ 10
MATRIX       equ 13

; Raw key codes (Devices_Manual_guide node019D, figure 7-1).
KEY_W        equ $11
KEY_A        equ $20
KEY_S        equ $21
KEY_D        equ $22
KEY_1        equ $01                    ; 1 to 7 are $01 to $07
KEY_R        equ $13
PRESS_KEYS   equ 8
    ifd KEY_TURNS
KEY_PICTURES equ 28                     ; for the check only: the script and more
    else
KEY_PICTURES equ 8
    endif

; Bits of keys_held.
HELD_UP      equ 0
HELD_LEFT    equ 1
HELD_DOWN    equ 2
HELD_RIGHT   equ 3

        section code,CODE

; Build the reply port and the request, then open keyboard.device unit 0.
; If the open fails, the game runs with no keys.
init_keys:
        move.l  4.w,a6
        moveq   #-1,d0
        jsr     AllocSignal(a6)
        move.b  d0,key_port+MP_SIGBIT
        sub.l   a1,a1
        jsr     FindTask(a6)
        move.l  d0,key_port+MP_SIGTASK
        move.b  #NT_MSGPORT,key_port+LN_TYPE
        clr.b   key_port+MP_FLAGS       ; PA_SIGNAL
        lea     key_port+MP_MSGLIST,a0
        move.l  a0,8(a0)                ; lh_TailPred = the list
        addq.l  #4,a0
        clr.l   (a0)                    ; lh_Tail = 0
        move.l  a0,-(a0)                ; lh_Head = &lh_Tail
        move.l  #key_port,key_request+MN_REPLYPORT
        move.w  #IOSTD_SIZE,key_request+MN_LENGTH
        lea     keyboard_name,a0
        moveq   #0,d0
        lea     key_request,a1
        moveq   #0,d1
        jsr     OpenDevice(a6)
        move.b  d0,keys_closed
        rts

; Read the matrix and set keys_held. A key of press_keys that is down now
; and was up at the last poll is a press: press_key acts on it. Never call
; this from an interrupt: DoIO can wait.
poll_keys:
        movem.l d2-d7/a2-a6,-(sp)
    ifd KEY_TEST
        bsr     test_matrix             ; for the check only
    else
        tst.b   keys_closed
        bne     .done
        move.l  4.w,a6
        lea     key_request,a1
        move.w  #KBD_READMATRIX,IO_COMMAND(a1)
        move.l  #key_matrix,IO_DATA(a1)
        move.l  #MATRIX,IO_LENGTH(a1)
        jsr     DoIO(a6)
        tst.b   d0
        bne.s   .done                   ; keep the last held keys
    endif
        lea     key_matrix,a0
        lea     held_keys,a2
        moveq   #0,d2
        moveq   #0,d0                   ; bit of keys_held
.held:
        move.b  (a2)+,d1
        bsr     key_down
        beq.s   .up
        bset    d0,d2
.up:
        addq.w  #1,d0
        cmpi.w  #4,d0
        bcs.s   .held
        move.b  d2,keys_held
        lea     press_keys,a2
        moveq   #PRESS_KEYS-1,d7
.press:
        move.b  (a2)+,d1
        lea     key_matrix,a0
        bsr     key_down
        beq.s   .next                   ; up now
    ifnd NO_EDGE
        lea     key_previous,a0
        bsr     key_down
        bne.s   .next                   ; down at the last poll
    endif
        movem.l d7/a2,-(sp)
        bsr     press_key
        movem.l (sp)+,d7/a2
.next:
        dbra    d7,.press
        lea     key_matrix,a0
        lea     key_previous,a1
        moveq   #MATRIX-1,d0
.copy:
        move.b  (a0)+,(a1)+
        dbra    d0,.copy
.done:
        movem.l (sp)+,d2-d7/a2-a6
        rts

; d1 = a pressed key. 1 to 7 pick the tool in that palette slot, as a click
; on the slot does. Only the world has slot 7. R turns the tool, as a click on Turn does (the yard and
; the world).
press_key:
        andi.w  #$ff,d1
        cmpi.b  #KEY_R,d1
        beq.s   .turn
        subq.w  #KEY_1,d1               ; palette slot
        tst.b   world_mode
        bne.s   .slot
        cmpi.w  #TOOL_COUNT,d1
        bcc.s   .done                   ; the tutorial has six tools
        tst.b   yard_mode
        beq.s   .slot
        cmpi.w  #YARD_TOOLS,d1
        bcc.s   .done                   ; the yard has four tools
.slot:
        mulu.w  #TOOL_WIDTH,d1
        move.w  d1,d0
        addi.w  #TOOL_X+TOOL_WIDTH/2,d0
        move.w  #TOOL_Y+TOOL_HEIGHT/2,d1
        bra     click_screen
.turn:
        tst.b   world_mode
        bne     turn_world
        tst.b   yard_mode
        beq.s   .done
        move.w  #TURN_X+8,d0
        move.w  #TOOL_Y+TOOL_HEIGHT/2,d1
        bra     click_screen
.done:
        rts

; Z clear when key d1 is down in the matrix at a0.
key_down:
        movem.l d0-d1,-(sp)
        moveq   #0,d0
        move.b  d1,d0
        lsr.w   #3,d0
        andi.w  #7,d1
        btst    d1,(a0,d0.w)
        movem.l (sp)+,d0-d1
        rts

    ifd KEY_TEST
; For the check only: copy the next synthetic matrix of key_script. Each
; entry is a picture count, then 13 matrix bytes and a pad byte.
test_matrix:
        movea.l key_script_at,a0
        tst.w   (a0)
        beq.s   .clear
        lea     2(a0),a1
        lea     key_matrix,a2
        moveq   #MATRIX-1,d0
.copy:
        move.b  (a1)+,(a2)+
        dbra    d0,.copy
        subq.w  #1,(a0)
        bne     .done
        lea     2+MATRIX+1(a0),a0
        move.l  a0,key_script_at
.done:
        rts
.clear:
        lea     key_matrix,a2
        moveq   #MATRIX-1,d0
.zero:
        clr.b   (a2)+
        dbra    d0,.zero
        rts
    endif

        section keys_data,DATA
keyboard_name:
        dc.b    "keyboard.device",0
; Keys for the bits of keys_held: up, left, down, right.
held_keys:
        dc.b    KEY_W,KEY_A,KEY_S,KEY_D
press_keys:
        dc.b    KEY_1,KEY_1+1,KEY_1+2,KEY_1+3,KEY_1+4,KEY_1+5,KEY_1+6,KEY_R
keys_held:
        dc.b    0
keys_closed:
        dc.b    0
key_matrix:
        ds.b    MATRIX
key_previous:
        ds.b    MATRIX
        even
key_port:
        ds.b    MP_SIZE
key_request:
        ds.b    IOSTD_SIZE
    ifd KEY_TEST
; A matrix with key n down: byte n DIV 8 has bit n MOD 8.
KEY_BYTE4_A equ 1<<(KEY_A&7)
KEY_BYTE4_S equ 1<<(KEY_S&7)
KEY_BYTE4_D equ 1<<(KEY_D&7)
KEY_BYTE2_W equ 1<<(KEY_W&7)
KEY_BYTE0_1 equ 1<<KEY_1
KEY_BYTE0_2 equ 1<<(KEY_1+1)
KEY_BYTE0_4 equ 1<<(KEY_1+3)
KEY_BYTE2_R equ 1<<(KEY_R&7)
key_script_at:
        dc.l    key_script
    ifd KEY_PICKS
; The tutorial: press 3, hold it for 3 pictures, release, then press 5.
key_script:
        dc.w    3
        dc.b    KEY_BYTE0_1<<2,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    1
        dc.b    0,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    1
        dc.b    KEY_BYTE0_1<<4,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    0
    endif
    ifd KEY_TURNS
; The yard: press 2, then R five times; press 6, which the yard does not
; have; press 4, then R five times. The last R is held for 3 pictures.
key_script:
        dc.w    1
        dc.b    KEY_BYTE0_2,0,0,0,0,0,0,0,0,0,0,0,0,0
        rept    5
        dc.w    1
        dc.b    0,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    1
        dc.b    0,0,KEY_BYTE2_R,0,0,0,0,0,0,0,0,0,0,0
        endr
        dc.w    1
        dc.b    KEY_BYTE0_1<<5,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    1
        dc.b    KEY_BYTE0_4,0,0,0,0,0,0,0,0,0,0,0,0,0
        rept    4
        dc.w    1
        dc.b    0,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    1
        dc.b    0,0,KEY_BYTE2_R,0,0,0,0,0,0,0,0,0,0,0
        endr
        dc.w    1
        dc.b    0,0,0,0,0,0,0,0,0,0,0,0,0,0
        dc.w    3                       ; held for 3 pictures: one press
        dc.b    0,0,KEY_BYTE2_R,0,0,0,0,0,0,0,0,0,0,0
        dc.w    0
    endif
    ifnd KEY_PICKS
    ifnd KEY_TURNS
; From the view near the far corner: down-right into the clamp, then up
; and left, then left, then down, then no keys.
key_script:
        dc.w    4
        dc.b    0,0,0,0,KEY_BYTE4_S|KEY_BYTE4_D,0,0,0,0,0,0,0,0,0
        dc.w    30
        dc.b    0,0,KEY_BYTE2_W,0,KEY_BYTE4_A,0,0,0,0,0,0,0,0,0
        dc.w    20
        dc.b    0,0,0,0,KEY_BYTE4_A,0,0,0,0,0,0,0,0,0
        dc.w    10
        dc.b    0,0,0,0,KEY_BYTE4_S,0,0,0,0,0,0,0,0,0
        dc.w    0
    endif
    endif
    endif
