; A demo of ours for the Amstrad CPC, the Spectrum's one (spectrum/programs/ollin.tap) in machine code: the name in five colours, a net of lines, circles and a tune, again and again.
; tools/cpc_disk.py makes ollin.dsk of it. The firmware only loads it.
; The machine has either enough colours or enough dots: the name is in the first kind of picture (mode 0), the lines in the second (mode 1), and the gate array is told of the
; change, and of the colour of each band of lines, while the beam goes down.

gate            equ $7F         ; the ports, by their high byte: the gate array, the video chip, the three of the 8255
crtc            equ $BC
ppi_a           equ $F4
ppi_b           equ $F5
ppi_c           equ $F6

screen          equ $C000
top             equ 62          ; the lines and the circles are drawn from this line of the screen
bottom          equ 189
centre_x        equ 127
centre_y        equ 125
wiped           equ $1C0        ; what is put out: from the eighth row of the screen, 17 rows of 64 bytes
wiped_size      equ 17*64
mode_0          equ $8C         ; without the ROMs
mode_1          equ $8D

major_x         equ $8000       ; what each dot of a line adds to X and to Y, and what it adds at times
major_y         equ $8001
minor_x         equ $8002
minor_y         equ $8003
band_now        equ $8004       ; the band the next note of the tune paints, and with which of the five colours
colour_now      equ $8005
turn            equ $8006       ; which of the six interrupts of an image is next
passed          equ $8007       ; the images that went by
shown           equ $8008       ; the colour of the lines over the first band, where there are none, then in each of the five

        org $4000
start:  di
        ld sp,$8000
        ld a,$C3                ; the interrupt comes here, once the ROM is out of the way
        ld ($38),a
        ld hl,tick
        ld ($39),hl
        ld hl,screen
        ld bc,$4000
        call clear
        ld hl,settings
        ld d,5
        ld b,crtc
regs:   ld a,(hl)
        inc hl
        out (c),a
        inc b
        ld a,(hl)
        inc hl
        out (c),a
        dec b
        dec d
        jr nz,regs
        ld b,gate
        ld d,17
inks:   ld a,(hl)
        inc hl
        out (c),a
        dec d
        jr nz,inks
        call bands_back
        xor a
        ld (turn),a
        ld a,$54
        ld (shown),a
        ei

        ld hl,name              ; the name, eight lines of two bytes to a block
        ld d,1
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

again:  call wipe
        ld b,0                  ; the net: 18 lines, and each turned upside down
net:    push bc
        ld a,b
        add a,a
        add a,12
        call note
        ld a,b                  ; X is 15 times the number of the line
        add a,a
        add a,a
        add a,a
        add a,a
        sub b
        ld b,a
        srl a
        ld e,a
        ld a,b
        cpl
        ld d,a                  ; 255 - X
        push bc
        push de
        ld c,bottom
        ld hl,$01FF
        call line
        pop de
        pop bc
        ld b,d
        ld c,top
        ld hl,$FF01
        call line
        ld c,5
        call images
        pop bc
        inc b
        ld a,b
        cp 18
        jr nz,net
        ld c,75
        call images

        call wipe
        ld a,6
rings:  push af
        call circle
        pop af
        push af
        srl a
        add a,12
        call note
        ld c,5
        call images
        pop af
        add a,6
        cp 66
        jr nz,rings

        xor a
        ld (band_now),a
        inc a
        ld (colour_now),a
        ld hl,tune
play:   ld a,(hl)
        or a
        jr z,over
        inc hl
        ld b,a
        ld a,(hl)
        inc hl
        call note
        push hl
        push bc
        call recolour
        pop bc
        pop hl
        ld a,b                  ; six images a unit
        add a,a
        add a,b
        add a,a
        ld c,a
        call images
        jr play
over:   ld c,75
        call images
        jp again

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

; Puts out the lines and gives each band its colour
wipe:   ld hl,screen+wiped
        ld d,8
eighth: push hl
        ld bc,wiped_size
        call clear
        pop hl
        ld bc,$800
        add hl,bc
        dec d
        jr nz,eighth
bands_back:
        xor a
bands:  push af
        ld c,a
        call band
        pop af
        inc a
        cp 5
        jr nz,bands
        ret

; The band A of the screen, from 0, takes the colour C of the five
band:   ld b,0
        ld hl,five
        add hl,bc
        ld e,(hl)
        ld hl,shown+1
        ld c,a
        add hl,bc
        ld (hl),e
        ret

; A block of the name, at the column E of the row D
paint:  push de
        ld a,e                  ; six columns to a letter
        dec a
        ld hl,pens
which:  sub 6
        jr c,found
        inc hl
        jr which
found:  ld c,(hl)
        ld a,d                  ; 64 bytes a row, two a column
        rrca
        rrca
        ld l,a
        and 3
        or $C0
        ld h,a
        ld a,l
        and $C0
        add a,e
        add a,e
        ld l,a
        ld b,8
eight:  ld (hl),c
        inc l
        ld (hl),c
        dec l
        ld a,h
        add a,8
        ld h,a
        djnz eight
        pop de
        ret

; Puts 0 in the BC bytes from HL
clear:  ld (hl),0
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,clear
        ret

        include "../../lib/ollin_demo.asm"

; Lights the dot X = B, Y = C
plot:   push hl
        push de
        ld a,c                  ; its byte: 64 a row of the screen, whose eight lines are $800 apart
        and $F8
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,b
        rrca
        rrca
        and $3F
        or l
        ld l,a
        ld a,c
        and 7
        add a,a
        add a,a
        add a,a
        or $C0
        or h
        ld h,a
        ld a,b
        and 3
        push hl
        ld hl,dot
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        pop hl
        or (hl)
        ld (hl),a
        pop de
        pop hl
        ret

; Strikes the note A, in semitones from the C below the middle one: the envelope of the sound chip makes it fade
note:   push hl
        push de
        push bc
        ld c,$FF
octave: inc c
        sub 12
        jr nc,octave
        add a,12
        add a,a
        ld e,a
        ld d,0
        ld hl,periods
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc c
lower:  dec c                   ; an octave up, half the period
        jr z,pitch
        srl d
        rr e
        jr lower
pitch:  ld l,0
        ld a,e
        call sound
        ld a,d
        call sound
        ld hl,struck
        ld d,6
voice:  ld e,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld l,e
        call sound
        pop hl
        dec d
        jr nz,voice
        pop bc
        pop de
        pop hl
        ret

; Writes A to the register L of the sound chip, by way of the 8255, and moves on to the next
sound:  ld b,ppi_a
        out (c),l
        ld c,$C0
        call strobe
        ld b,ppi_a
        out (c),a
        ld c,$80
        call strobe
        inc l
        ret
strobe: ld b,ppi_c
        out (c),c
        ld c,0
        out (c),c
        ret

; Waits for C images
images: push hl
        ld hl,passed
image:  ld a,(hl)
same:   halt
        cp (hl)
        jr z,same
        dec c
        jr nz,image
        pop hl
        ret

; The interrupt, 52 lines after the one before: the first of an image comes with its synchronisation, the third 34 lines down the screen. The third, the fourth and the fifth
; change the colour of the lines, wait for half of the way to the next and change it again.
tick:   push af
        push bc
        push hl
        ld b,ppi_b
        in a,(c)
        rrca
        jr nc,within
        ld hl,passed
        inc (hl)
        xor a
        ld (turn),a
within: ld a,(turn)
        ld c,a
        inc a
        ld (turn),a
        ld a,c
        sub 2
        jr c,done
        cp 3
        jr z,below
        ld hl,shown
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        call ink
        ld bc,234               ; 26 lines, so that both changes fall between two lines
half:   dec bc
        ld a,b
        or c
        jr nz,half
        call ink
        ld c,mode_1
        jr shape
below:  ld c,mode_0
shape:  ld b,gate
        out (c),c
done:   pop hl
        pop bc
        pop af
        ei
        ret

; The lines take the colour at HL, which moves on
ink:    ld b,gate
        ld c,1
        out (c),c
        ld c,(hl)
        out (c),c
        inc hl
        ret

; The registers of the video chip: 32 cells of 8 dots a line, in the middle, from C000
settings:
        fcb 1,32,2,42,6,25,12,$30,13,0
; The colours, each after its pen: black, the lines, the five of the name, and the border; then the kind of picture
        fcb 0,$54,1,$54,2,$4C,3,$4A,4,$52,5,$53,6,$4D,16,$54,mode_0
five:   fcb $4C,$4A,$52,$53,$4D                 ; red, yellow, green, cyan and magenta
pens:   fcb $0C,$CC,$30,$F0,$3C                 ; two dots of the pens 2 to 6
; The sound chip, a register and its value: the first voice alone, its volume that of the envelope, which goes down once in a second
struck: fcb 7,$3E,8,$10,11,0,12,$0F,9,0,13,0
periods:
        dw 478,451,426,402,379,358,338,319,301,284,268,253

name:   fcc " ###  #     #     ##### #   #"
        fcc "#   # #     #       #   ##  #"
        fcc "#   # #     #       #   # # #"
        fcc "#   # #     #       #   #  ##"
        fcc " ###  ##### ##### ##### #   #"
