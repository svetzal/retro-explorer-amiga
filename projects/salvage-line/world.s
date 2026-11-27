; Build the world map from a fixed seed. The same seed gives the same world.
; The map has one byte for each tile, row by row: 0 ground, 1 trash pile,
; 8 rock (the building codes of the yard). The world is split into regions
; of REGION x REGION tiles. Each region has one chance in PILE_CHANCE of
; one trash pile, at least PILE_MARGIN tiles in from its edges, so piles
; are rare and spread out. The start region always has a pile. A rock goes
; on one ground tile in ROCK_CHANCE, never on or next to a pile.
WORLD_SIZE  equ 128
    ifd WRONG_SEED
WORLD_SEED  equ $5a1f0e38               ; failure control: another seed
    else
WORLD_SEED  equ $5a1f0e37
    endif
REGION      equ 16
REGIONS     equ WORLD_SIZE/REGION
PILE_CHANCE equ 4
PILE_MARGIN equ 2
ROCK_CHANCE equ 32
START_REGION equ (REGIONS/2)*REGIONS+REGIONS/2
WORLD_PILE  equ 1
WORLD_ROCK  equ 8

        section code,CODE

; d0 = n (1 to 65535). Return a random number from 0 to n - 1 in d0.
; A 32-bit xorshift step (shifts 13, 17, 5) gives the next state. The high
; 16 bits of the state, times n, divided by 65536, give the result.
; Changes d1 and d2.
random:
        move.l  rng_state,d1
        move.l  d1,d2
        lsl.l   #8,d2
        lsl.l   #5,d2
        eor.l   d2,d1                   ; x ^= x << 13
        move.l  d1,d2
        swap    d2
        andi.l  #$ffff,d2
        lsr.l   #1,d2
        eor.l   d2,d1                   ; x ^= x >> 17
        move.l  d1,d2
        lsl.l   #5,d2
        eor.l   d2,d1                   ; x ^= x << 5
        move.l  d1,rng_state
        swap    d1
        mulu.w  d0,d1
        swap    d1
        moveq   #0,d0
        move.w  d1,d0
        rts

generate_world:
        move.l  #WORLD_SEED,rng_state
        lea     world_map,a0
        move.w  #WORLD_SIZE*WORLD_SIZE/4-1,d0
.clear:
        clr.l   (a0)+
        dbra    d0,.clear
        lea     world_map,a0
        ; Trash piles: three random numbers for each region, in row order.
        moveq   #0,d7                   ; region number
.region:
        moveq   #PILE_CHANCE,d0
        bsr     random
        move.w  d0,d5                   ; 0: this region has a pile
        moveq   #REGION-2*PILE_MARGIN,d0
        bsr     random
        move.w  d0,d3
        moveq   #REGION-2*PILE_MARGIN,d0
        bsr     random
        move.w  d0,d4
        cmpi.w  #START_REGION,d7
        beq.s   .pile
        tst.w   d5
        bne.s   .next_region
.pile:
        move.w  d7,d0
        divu.w  #REGIONS,d0             ; d0 = region row, high word = column
        move.w  d0,d1
        mulu.w  #REGION,d1
        add.w   d4,d1
        addq.w  #PILE_MARGIN,d1         ; tile row
        swap    d0
        mulu.w  #REGION,d0
        add.w   d3,d0
        addq.w  #PILE_MARGIN,d0         ; tile column
        lsl.w   #7,d1                   ; WORLD_SIZE bytes for each row
        add.w   d0,d1
        move.b  #WORLD_PILE,(a0,d1.w)
.next_region:
        addq.w  #1,d7
        cmpi.w  #REGIONS*REGIONS,d7
        bcs.s   .region
        ; Rocks: one random number for each tile, in row order.
        lea     WORLD_SIZE(a0),a1       ; the row below (an index offset is 8 bits)
        moveq   #0,d4                   ; tile row
.row:
        moveq   #0,d3                   ; tile column
.tile:
        moveq   #ROCK_CHANCE,d0
        bsr     random
        tst.w   d0
        bne.s   .next_tile
        move.w  d4,d1
        lsl.w   #7,d1
        add.w   d3,d1
        tst.b   (a0,d1.w)
        bne.s   .next_tile              ; a pile is there
        tst.w   d3
        beq.s   .right
        cmpi.b  #WORLD_PILE,-1(a0,d1.w)
        beq.s   .next_tile
.right:
        cmpi.w  #WORLD_SIZE-1,d3
        beq.s   .up
        cmpi.b  #WORLD_PILE,1(a0,d1.w)
        beq.s   .next_tile
.up:
        tst.w   d4
        beq.s   .down
        cmpi.b  #WORLD_PILE,-WORLD_SIZE(a0,d1.w)
        beq.s   .next_tile
.down:
        cmpi.w  #WORLD_SIZE-1,d4
        beq.s   .rock
        cmpi.b  #WORLD_PILE,(a1,d1.w)
        beq.s   .next_tile
.rock:
        move.b  #WORLD_ROCK,(a0,d1.w)
.next_tile:
        addq.w  #1,d3
        cmpi.w  #WORLD_SIZE,d3
        bcs.s   .tile
        addq.w  #1,d4
        cmpi.w  #WORLD_SIZE,d4
        bcs.s   .row
        rts

        section world_state,BSS
rng_state:
        ds.l    1
world_map:
        ds.b    WORLD_SIZE*WORLD_SIZE
