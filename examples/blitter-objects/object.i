; Written by pack_object.py from PICTURE in expected.py. Do not edit.
; Each row of each plane is the object word and a zero word. The zero
; word takes the bits that the shift moves out of the object word.
    ifnd SEPARATE
; Interleaved: for each row, plane 0 to plane 3. The mask repeats for
; each plane row, so that one blit masks all four planes.
object_image:
        dc.w    $0f00,0,$00f0,0,$0000,0,$0ff0,0
        dc.w    $3c3c,0,$0c30,0,$03c0,0,$3ffc,0
        dc.w    $7c3e,0,$33cc,0,$0ff0,0,$7ffe,0
        dc.w    $7ffe,0,$33cc,0,$0ff0,0,$7ffe,0
        dc.w    $3c3c,0,$0c30,0,$03c0,0,$3ffc,0
        dc.w    $0f00,0,$00f0,0,$0000,0,$0ff0,0
object_mask:
        dc.w    $0ff0,0,$0ff0,0,$0ff0,0,$0ff0,0
        dc.w    $3ffc,0,$3ffc,0,$3ffc,0,$3ffc,0
        dc.w    $7ffe,0,$7ffe,0,$7ffe,0,$7ffe,0
        dc.w    $7ffe,0,$7ffe,0,$7ffe,0,$7ffe,0
        dc.w    $3ffc,0,$3ffc,0,$3ffc,0,$3ffc,0
        dc.w    $0ff0,0,$0ff0,0,$0ff0,0,$0ff0,0
    else
; Separate planes: all rows of plane 0, then plane 1, and so on. One
; mask serves each plane.
object_image:
        dc.w    $0f00,0,$3c3c,0,$7c3e,0,$7ffe,0,$3c3c,0,$0f00,0
        dc.w    $00f0,0,$0c30,0,$33cc,0,$33cc,0,$0c30,0,$00f0,0
        dc.w    $0000,0,$03c0,0,$0ff0,0,$0ff0,0,$03c0,0,$0000,0
        dc.w    $0ff0,0,$3ffc,0,$7ffe,0,$7ffe,0,$3ffc,0,$0ff0,0
object_mask:
        dc.w    $0ff0,0,$3ffc,0,$7ffe,0,$7ffe,0,$3ffc,0,$0ff0,0
    endif
