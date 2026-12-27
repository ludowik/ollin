; The round of the five colours: the demo of ours on the ColecoVision and on the Amstrad CPC (programs/ollin.asm of each), whose processor is the same. The program gives `band`, which colours the band A in
; the colour C, and two bytes of RAM, `band_now` and `colour_now`.

; The next band takes the next colour
recolour:
        ld a,(colour_now)
        ld c,a
        call next_of
        ld (colour_now),a
        ld a,(band_now)
        push af
        call band
        pop af
        call next_of
        ld (band_now),a
        or a
        ret nz
        ld a,(colour_now)       ; a round is over: the colours have moved by one
        call next_of
        ld (colour_now),a
        ret

; The number after A, from 0 to 4
next_of:
        inc a
        cp 5
        ret nz
        xor a
        ret
