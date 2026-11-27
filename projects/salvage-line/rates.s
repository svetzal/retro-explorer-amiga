; Building rates and capacities. A rate is the number of steps between items.
; A building accepts one item per entry interval and sends one per exit
; interval. It holds no more items than its capacity, so a slow entry backs
; up the belt behind it. A step is STEP_FRAMES frames. An item moves one
; 8-pixel slot each step, so a belt of three slots holds three items. The
; waits are fields of the building list (tutorial.s).

        section code,CODE

; Count every entry and exit wait in the list down by one step.
tick_rates:
        move.w  building_count,d0
        beq.s   .done
        subq.w  #1,d0
        lea     b_entry_wait,a6
.building:
        tst.b   (a6)
        beq.s   .exit
        subq.b  #1,(a6)
.exit:
        tst.b   b_exit_wait-b_entry_wait(a6)
        beq.s   .next
        subq.b  #1,b_exit_wait-b_entry_wait(a6)
.next:
        addq.l  #1,a6
        dbra    d0,.building
.done:
        rts

; Building d7 sends to building d0. a0 = b_type and a4 = b_exit_wait.
; Return Z set when both are ready, and start the receiver's entry wait
; and the sender's exit wait.
transfer_ready:
        tst.b   B_EXIT_WAIT(a4,d7.w)
        bne.s   .done
        tst.b   B_ENTRY_WAIT(a4,d0.w)
        bne.s   .done
        moveq   #0,d2
        move.b  (a0,d0.w),d2
        move.b  entry_rates(pc,d2.w),B_ENTRY_WAIT(a4,d0.w)
        move.b  (a0,d7.w),d2
        move.b  exit_rates(pc,d2.w),B_EXIT_WAIT(a4,d7.w)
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
