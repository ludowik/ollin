; The boot ROM of the Game Boy, written here: the name "Ollin" slides down the screen, two notes ring, and the cartridge starts.
; tools/asm_sm83.py makes boot.rom of it. The console has it at 0000-00FF, over the cartridge, until something is written to FF50.

snd_1_length    equ $11         ; the registers, in the page FF00
snd_1_volume    equ $12
snd_1_low       equ $13
snd_1_high      equ $14
snd_level       equ $24
snd_sides       equ $25
snd_on          equ $26
lcd_control     equ $40
scroll_y        equ $42
line            equ $44
palette         equ $47
boot_off        equ $50

tiles           equ $8010       ; tile 0 stays blank
map_top         equ $9907       ; the name is 6 tiles by 2, in the middle of the screen
map_bottom      equ $9927
above           equ 80          ; scrolled by this much, the name is just above the screen

        ld sp,$FFFE
        xor a
        ld hl,$9FFF             ; the video RAM is not empty at power-on
clear:  ld [hl-],a
        bit 7,h
        jr nz,clear

        ld de,name
        ld hl,tiles
        ld c,96
copy:   ld a,[de]
        inc de
        ld [hl+],a              ; the same bits in both planes: the darkest colour
        ld [hl+],a
        dec c
        jr nz,copy

        ld hl,map_top
        ld a,1
place:  ld [hl+],a
        inc a
        cp 7
        jr nz,same
        ld l,map_bottom & $FF
same:   cp 13
        jr nz,place

        ld a,$80                ; the sound chip on, and the first voice a square wave
        ldh [snd_on],a
        ldh [snd_1_length],a
        ld a,$F3                ; it starts loud and dies away
        ldh [snd_1_volume],a
        ldh [snd_sides],a
        ld a,$77
        ldh [snd_level],a

        ld a,$FC
        ldh [palette],a
        ld b,above
        ld a,b
        ldh [scroll_y],a
        ld a,$91
        ldh [lcd_control],a

slide:  ld c,1
        call frames
        ld a,b                  ; 1 to 3 lines an image, fewer as it comes near
        swap a
        srl a
        and 7
        inc a
        ld c,a
        ld a,b
        sub c
        ld b,a
        ldh [scroll_y],a
        jr nz,slide

        ld a,$83                ; 1049 Hz, then the octave above
        ld c,5
        call note
        ld a,$C1
        ld c,55
        call note
        jr leave

; Plays the note whose low byte is A, for C images
note:   ldh [snd_1_low],a
        ld a,$87
        ldh [snd_1_high],a

; Waits for C images: line 144 begins the vertical blank, and line 145 has to come so that one is not counted twice
frames: ldh a,[line]
        cp 144
        jr nz,frames
next:   ldh a,[line]
        cp 145
        jr nz,next
        dec c
        jr nz,frames
        ret

name:   row "................................................"
        row "......####.......###...###...###................"
        row "....########.....###...###...###................"
        row "...####..####....###...###......................"
        row "...###....###....###...###......................"
        row "..###......###...###...###...###...###.####....."
        row "..###......###...###...###...###...#########...."
        row "..###......###...###...###...###...####..####..."
        row "..###......###...###...###...###...###....###..."
        row "..###......###...###...###...###...###....###..."
        row "..###......###...###...###...###...###....###..."
        row "...###....###....###...###...###...###....###..."
        row "...####..####....###...###...###...###....###..."
        row "....########.....###...###...###...###....###..."
        row "......####.......###...###...###...###....###..."
        row "................................................"

; The registers as the maker's ROM leaves them, by which some games know the console. The last instruction takes this ROM away, and the next one is the cartridge's, at 0100.
leave:  ld bc,$01B0
        push bc
        pop af
        ld bc,$0013
        ld de,$00D8
        ld hl,$014D
        pad $FE
        ldh [boot_off],a
