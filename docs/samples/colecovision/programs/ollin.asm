; A demo of ours for the ColecoVision, the Spectrum's one (spectrum/programs/ollin.tap) in the machine code of this console: the name in five colours, a net of lines, circles and
; a tune, again and again. tools/asm_z80.py makes ollin.col of it. The BIOS only starts it: the picture and the sound are made here.

vdp             equ $BE         ; the ports: the video RAM, the video chip's registers and state, the sound chip
vdp_control     equ $BF
psg             equ $FF

names           equ $1800       ; in the video RAM, the dots being at 0000
colours         equ $2000
top             equ 64          ; the lines and the circles are drawn from this line of the screen
bottom          equ 175
centre_x        equ 127
centre_y        equ 119
band_size       equ $300        ; the colours of three rows of the screen
black           equ $11

fading          equ $7000       ; in the RAM: how long the note has been fading, a quarter of a step of its volume an image
major_x         equ $7001       ; what each dot of a line adds to X and to Y, and what it adds at times
major_y         equ $7002
minor_x         equ $7003
minor_y         equ $7004
band_now        equ $7005       ; the band the next note of the tune paints, and with which of the five colours
colour_now      equ $7006

        org $8000
        dw $AA55                ; the BIOS goes straight to the cartridge
        dw 0,0,0,0
        dw start
        pad $8021
        retn                    ; the interrupt of the video chip, which is never allowed

start:  ld sp,$7400
        ld hl,silence
        ld b,4
quiet:  ld a,(hl)
        out (psg),a
        inc hl
        djnz quiet
        in a,(vdp_control)
        ld b,16
regs:   ld a,(hl)
        out (vdp_control),a
        inc hl
        djnz regs

        ld hl,0                 ; every dot off, and black on black
        ld bc,$1800
        ld e,l
        call fill
        ld hl,colours
        ld bc,$1800
        ld e,black
        call fill
        ld hl,names             ; each cell of a third of the screen has its own dots
        call write_at
        ld b,3
        xor a
cells:  out (vdp),a
        inc a
        jr nz,cells
        djnz cells
        ld a,$D0                ; the first height of the sprites, which follow the names: there are none
        out (vdp),a
        ld a,$C0                ; the display on
        out (vdp_control),a
        ld a,$81
        out (vdp_control),a

        ld hl,name              ; the name, a cell of the screen to a block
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
        ld e,b
        ld d,0
        ld hl,rises
        add hl,de
        ld e,(hl)
        ld b,a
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
        ld c,6
        call images
        pop bc
        inc b
        ld a,b
        cp 18
        jp nz,net
        ld c,90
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
        ld c,6
        call images
        pop af
        add a,6
        cp 60
        jr nz,rings

        xor a
        ld (band_now),a
        inc a
        ld (colour_now),a
        ld hl,tune
play:   ld a,(hl)
        or a
        jp z,over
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
        ld a,b                  ; eight images a unit
        add a,a
        add a,a
        add a,a
        ld c,a
        call images
        jr play
over:   ld c,90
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
wipe:   ld hl,$0700
        ld bc,$0F00
        ld e,0
        call fill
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
        ld b,a
        add a,a
        add a,b
        add a,$27
        ld h,a
        ld l,0
        ld bc,band_size
        jr fill

; A block of the name, at the column E of the row D
paint:  push de
        ld a,e                  ; six columns to a letter
        dec a
        ld hl,five
which:  sub 6
        jr c,found
        inc hl
        jr which
found:  ld c,(hl)
        ld a,e
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,d
        push hl
        push bc
        ld bc,8
        ld e,$FF
        call fill
        pop bc
        ld e,c
        pop hl
        set 5,h
        ld bc,8
        call fill
        pop de
        ret

; Writes E into the BC bytes of the video RAM from HL
fill:   call write_at
more:   ld a,e
        out (vdp),a
        dec bc
        ld a,b
        or c
        jr nz,more
        ret

; What is written to the video RAM next goes to HL
write_at:
        ld a,l
        out (vdp_control),a
        ld a,h
        or $40
        out (vdp_control),a
        ret

        include "../../lib/ollin_demo.asm"

; Lights the dot X = B, Y = C
plot:   push hl
        push de
        ld a,b
        and 7
        ld e,a
        ld d,0
        ld hl,dot
        add hl,de
        ld d,(hl)
        ld a,c                  ; its byte: eight lines of a cell, 32 cells a row
        rrca
        rrca
        rrca
        and $1F
        ld h,a
        ld a,c
        and 7
        ld l,a
        ld a,b
        and $F8
        or l
        ld l,a
        out (vdp_control),a
        ld a,h
        out (vdp_control),a
        nop                     ; the video chip has to fetch the byte
        nop
        nop
        in a,(vdp)
        or d
        ld d,a
        call write_at
        ld a,d
        out (vdp),a
        pop de
        pop hl
        ret

; Strikes the note A, in semitones from the C below the middle one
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
pitch:  ld a,e
        and $0F
        or $80
        out (psg),a
        srl d
        rr e
        srl d
        rr e
        srl e
        srl e
        ld a,e
        out (psg),a
        xor a
        ld (fading),a
        ld a,$90
        out (psg),a
        pop bc
        pop de
        pop hl
        ret

; Waits for C images, while the note fades
images: in a,(vdp_control)
        and $80
        jr z,images
        ld a,(fading)
        cp 60
        jr z,faded
        inc a
        ld (fading),a
        rrca
        rrca
        and $0F
        or $90
        out (psg),a
faded:  dec c
        jr nz,images
        ret

silence:
        fcb $9F,$BF,$DF,$FF
        fcb $02,$80,$80,$81,$06,$82,$FF,$83,$03,$84,$36,$85,$07,$86,$01,$87     ; the finest picture, dots at 0000, colours at 2000, the display off
five:   fcb $91,$B1,$21,$71,$D1                 ; red, yellow, green, cyan and magenta, on black
rises:  fcb 0,6,13,19,26,32,39,45,52,58,64,71,77,84,90,97,103,110
periods:
        dw 855,807,762,719,679,641,605,571,539,508,480,453

name:   fcc " ###  #     #     ##### #   #"
        fcc "#   # #     #       #   ##  #"
        fcc "#   # #     #       #   # # #"
        fcc "#   # #     #       #   #  ##"
        fcc " ###  ##### ##### ##### #   #"
