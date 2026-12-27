; Draws the name, a note to each row: the demo of ours on the ColecoVision and on the Amstrad CPC (programs/ollin.asm of each), whose processor is the same. HL is the bitmap and D is 1; the program gives `paint`, which paints
; the block E, D, `note` and `images`.
row_of: ld e,1
block:  ld a,(hl)
        inc hl
        push hl
        cp $23
        call z,paint
        pop hl
        inc e
        ld a,e
        cp 30
        jr nz,block
        ld a,d
        add a,a
        add a,a
        add a,12
        call note
        ld c,4
        call images
        inc d
        ld a,d
        cp 6
        jr nz,row_of
