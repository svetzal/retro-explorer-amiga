; Building rates and capacities. A rate is the number of steps between items.
; A building accepts one item per entry interval and sends one per exit
; interval. It holds no more items than its capacity, so a slow entry backs
; up the belt behind it. A step is STEP_FRAMES frames. An item moves one
; 8-pixel slot each step, so a belt cell of three slots holds three items.

        section code,CODE

; Count every entry and exit wait down by one step.
tick_rates:
        lea     entry_wait,a6
        moveq   #2*YARD_CELLS-1,d0
.wait:
        tst.b   (a6)
        beq.s   .ready
        subq.b  #1,(a6)
.ready:
        addq.l  #1,a6
        dbra    d0,.wait
        rts

; d7 sends to d0, and a0 holds the building types. Return Z set when both
; are ready, and start the receiver's entry wait and the sender's exit wait.
transfer_ready:
        lea     exit_wait,a6
        tst.b   (a6,d7.w)
        bne.s   .done
        lea     entry_wait,a6
        tst.b   (a6,d0.w)
        bne.s   .done
        moveq   #0,d2
        move.b  (a0,d0.w),d2
        move.b  entry_rates(pc,d2.w),(a6,d0.w)
        move.b  (a0,d7.w),d2
        lea     exit_wait,a6
        move.b  exit_rates(pc,d2.w),(a6,d7.w)
        moveq   #0,d2
.done:
        rts

; Index by building type: empty, junk, gatherer, belt, sorter, bend,
; plastic bin, steel bin and rock.
entry_rates:
        dc.b    0,0,0,1,10,1,1,1,0
exit_rates:
        dc.b    0,0,6,1,1,1,0,0,0
capacity:
        dc.b    0,0,1,3,1,3,2,2,0
        even

        section rate_state,BSS
entry_wait:
        ds.b    YARD_CELLS
exit_wait:
        ds.b    YARD_CELLS
yard_done:
        ds.b    YARD_CELLS
