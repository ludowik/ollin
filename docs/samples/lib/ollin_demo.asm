; What the demos of ours on the ColecoVision, on the Amstrad CPC and on the Game Boy share (programs/ollin.asm of each): the tune, the lines and the circles, in the instructions their
; processors have in common. The program that includes it gives `centre_x` and `centre_y`, the centre of the circles, four bytes of RAM (`major_x`, `major_y`, `minor_x`, `minor_y`), and `plot`, which lights the dot X = B, Y = C
; without changing a register but A: it has to come right after the include, since the last lines here run into it.

; Each note: how long, in eighths of a second, and which; the round of Brother John
tune:   fcb 2,12,2,14,2,16,2,12,2,12,2,14,2,16,2,12
        fcb 2,16,2,17,4,19,2,16,2,17,4,19
        fcb 1,19,1,21,1,19,1,17,2,16,2,12,1,19,1,21,1,19,1,17,2,16,2,12
        fcb 2,12,2,7,4,12,2,12,2,7,4,12,0

; The eight dots of a byte
dot:    fcb $80,$40,$20,$10,$08,$04,$02,$01

; A line from X = B, Y = C, over D dots across and E dots up or down, by steps of H and L (1 or -1). The longer of the two gives a dot a step; the other moves when the sum of
; its lengths goes past the longer.
line:   ld a,d
        cp e
        jr c,steep
        ld a,h
        ld (major_x),a
        ld a,l
        ld (minor_y),a
        xor a
        ld (major_y),a
        ld (minor_x),a
        jr draw
steep:  ld a,l
        ld (major_y),a
        ld a,h
        ld (minor_x),a
        xor a
        ld (major_x),a
        ld (minor_y),a
        ld a,d
        ld d,e
        ld e,a
draw:   ld l,d
        ld h,d
        srl h
dots:   call plot
        ld a,l
        or a
        ret z
        dec l
        ld a,h
        sub e
        jr nc,along
        add a,d
        push af
        ld a,(minor_x)
        add a,b
        ld b,a
        ld a,(minor_y)
        add a,c
        ld c,a
        pop af
along:  ld h,a
        ld a,(major_x)
        add a,b
        ld b,a
        ld a,(major_y)
        add a,c
        ld c,a
        jr dots

; The circle of radius A, eight dots at a time: D goes down from A and E up from 0 until they meet, H says when D has to
circle: ld d,a
        ld e,0
        ld a,1
        sub d
        ld h,a
round:  call four
        ld a,d
        ld d,e
        ld e,a
        call four
        ld a,d
        ld d,e
        ld e,a
        cp d
        ret nc
        inc e
        ld a,e
        bit 7,h
        jr nz,inside
        dec d
        sub d
inside: add a,a
        inc a
        add a,h
        ld h,a
        jr round

; The four dots at D across and E up or down from the centre
four:   ld a,centre_x
        add a,d
        ld b,a
        call two
        ld a,centre_x
        sub d
        ld b,a
two:    ld a,centre_y
        add a,e
        ld c,a
        call plot
        ld a,centre_y
        sub e
        ld c,a

