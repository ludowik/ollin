; A demo of ours for the Game Boy, the Spectrum's one (spectrum/programs/ollin.tap) in the machine code of this console: the name, a net of lines, circles and a tune, again and again, in
; three greys on black for want of colours. tools/asm_sm83.py makes ollin.gb of it. The maker's logo is not in the header, so a real console would not start it; ours does.

snd_1_sweep     equ $10         ; the registers, in the page FF00
snd_1_length    equ $11
snd_1_volume    equ $12
snd_1_low       equ $13
snd_1_high      equ $14
snd_level       equ $24
snd_sides       equ $25
snd_on          equ $26
lcd_control     equ $40
lcd_state       equ $41
scroll_y        equ $42
scroll_x        equ $43
row_shown       equ $44
palette         equ $47

tiles           equ $8000       ; tile 0 is blank, 1 to 3 are the blocks of the name
dots_tiles      equ $8100       ; then the picture: 20 columns of 12 tiles, a column after the other, so that the lines of a column follow each other in memory
map             equ $9800
picture_map     equ $98C0
right           equ 151         ; the picture goes from 0 to there, and down to the line of the bottom
bottom          equ 91
centre_x        equ 76
centre_y        equ 46

major_x         equ $C000       ; what each dot of a line adds to X and to Y, and what it adds at times
major_y         equ $C001
minor_x         equ $C002
minor_y         equ $C003
turn            equ $C004       ; which greys the three are

        pad $100
        nop
        jp start
        pad $134
        fcc "OLLIN"
        pad $150

start:  di
        ld sp,$FFFE
        ld c,1
        call images             ; the screen can only be put out between two images
        xor a
        ldh [lcd_control],a
        ld [turn],a             ; the RAM holds anything at power-on
        ld hl,$9FFF
clear:  ld [hl-],a
        bit 7,h
        jr nz,clear

        ld hl,$8010             ; the blocks: every dot of one plane, of the other, of both
        ld b,1
solid:  ld c,8
lines:  xor a
        bit 0,b
        jr z,low
        cpl
low:    ld [hl+],a
        xor a
        bit 1,b
        jr z,high
        cpl
high:   ld [hl+],a
        dec c
        jr nz,lines
        inc b
        ld a,b
        cp 4
        jr nz,solid

        ld hl,picture_map       ; twelve rows, whose tiles go by twelve from a column to the next
        ld b,16
        ld de,12
row_of: ld c,20
        ld a,b
place:  ld [hl+],a
        add a,e
        dec c
        jr nz,place
        add hl,de
        inc b
        ld a,b
        cp 28
        jr nz,row_of

        ld a,$FC                ; everything is four dots from the corner, which puts the name in the middle
        ldh [scroll_y],a
        ldh [scroll_x],a
        ld a,$93
        ldh [palette],a
        ld a,$80
        ldh [snd_on],a
        ldh [snd_1_length],a
        xor a
        ldh [snd_1_sweep],a
        ld a,$F3
        ldh [snd_1_volume],a
        ld a,$11
        ldh [snd_sides],a
        ld a,$77
        ldh [snd_level],a
        ld a,$91
        ldh [lcd_control],a

        ld de,name              ; the name, a tile to a block
        ld hl,map
        ld b,0
rows:   ld c,19
block:  call reachable
        ld a,[de]
        inc de
        sub $30
        ld [hl+],a
        dec c
        jr nz,block
        ld a,l
        add a,13
        ld l,a
        ld a,b
        add a,a
        add a,a
        add a,16
        call note
        ld c,4
        call images
        inc b
        ld a,b
        cp 5
        jr nz,rows

again:  call wipe
        ld b,0                  ; the net: 16 lines, and each turned upside down
net:    push bc
        ld a,b
        add a,a
        add a,12
        call note
        ld a,b                  ; X is 10 times the number of the line, and the rise 6 times
        add a,a
        ld c,a
        add a,a
        ld e,a
        add a,a
        add a,c
        ld b,a
        ld a,e
        add a,c
        ld e,a
        ld a,right
        sub b
        ld d,a
        push bc
        push de
        ld c,bottom
        ld hl,$01FF
        call line
        pop de
        pop bc
        ld b,d                  ; as far from the right as the first is from the left
        ld c,0
        ld hl,$FF01
        call line
        ld c,6
        call images
        pop bc
        inc b
        ld a,b
        cp 16
        jr nz,net
        ld c,90
        call images

        call wipe
        ld a,5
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
        add a,5
        cp 50
        jr nz,rings

        ld hl,tune
play:   ld a,[hl+]
        or a
        jr z,over
        ld b,a
        ld a,[hl+]
        call note
        push hl
        ld a,[turn]             ; the greys turn at each note
        inc a
        cp 3
        jr nz,turned
        xor a
turned: ld [turn],a
        ld e,a
        ld d,0
        ld hl,greys
        add hl,de
        ld a,[hl]
        ldh [palette],a
        pop hl
        ld a,b                  ; eight images a unit
        add a,a
        add a,a
        add a,a
        ld c,a
        call images
        jr play
over:   xor a
        ld [turn],a
        ld a,$93
        ldh [palette],a
        ld c,90
        call images
        jp again

; Puts out the picture
wipe:   ld hl,dots_tiles
wiping: call reachable
        xor a
        ld [hl+],a
        ld [hl+],a
        ld a,h
        cp $90
        jr nz,wiping
        ret

; Waits until the video RAM can be written, for 20 cycles at least: the picture chip keeps it while it draws a line
reachable:
        ldh a,[lcd_state]
        and 2
        jr nz,reachable
        ret

        include "../../lib/ollin_demo.asm"

; Lights the dot X = B, Y = C, in the grey of its height
plot:   push hl
        push de
        push bc
        ld a,b
        and $F8
        rrca
        rrca
        ld e,a
        ld d,0
        ld hl,columns
        add hl,de
        ld a,[hl+]
        ld h,[hl]
        ld l,a
        ld a,c
        add a,a
        ld e,a
        add hl,de
        push hl
        ld a,b
        and 7
        ld e,a
        ld hl,dot
        add hl,de
        ld b,[hl]
        ld a,c
        srl a
        srl a
        srl a
        ld e,a
        ld hl,shades
        add hl,de
        ld e,[hl]
        pop hl
        bit 0,e
        call nz,light
        inc hl
        bit 1,e
        call nz,light
        pop bc
        pop de
        pop hl
        ret

light:  call reachable
        ld a,[hl]
        or b
        ld [hl],a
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
        ld a,[hl+]
        ld h,[hl]
        ld l,a
        inc c
lower:  dec c                   ; an octave up, half the period
        jr z,pitch
        srl h
        rr l
        jr lower
pitch:  xor a                   ; the chip counts up to 2048
        sub l
        ldh [snd_1_low],a
        ld a,$88
        sbc h
        ldh [snd_1_high],a
        pop bc
        pop de
        pop hl
        ret

; Waits for C images: line 144 begins the vertical blank, and line 145 has to come so that one is not counted twice
images: ldh a,[row_shown]
        cp 144
        jr nz,images
next:   ldh a,[row_shown]
        cp 145
        jr nz,next
        dec c
        jr nz,images
        ret

greys:  fcb $93,$27,$4B                         ; the three greys, on black
shades: fcb 1,1,2,2,3,3,2,2,1,1,2,2             ; of each row of the picture
columns:
        dw $8100,$81C0,$8280,$8340,$8400,$84C0,$8580,$8640,$8700,$87C0
        dw $8880,$8940,$8A00,$8AC0,$8B80,$8C40,$8D00,$8DC0,$8E80,$8F40
periods:
        dw 1002,946,893,843,795,751,709,669,631,596,562,531

name:   fcc "0110020003000102002"
        fcc "1001020003000102202"
        fcc "1001020003000102022"
        fcc "1001020003000102002"
        fcc "0110022203330102002"
