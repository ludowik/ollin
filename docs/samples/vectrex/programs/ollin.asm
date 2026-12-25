; A demo for the Vectrex: four solids that turn, their near edges brighter than the far ones, the name that grows and shrinks, and a tune. A button goes to the next solid.
; tools/asm6809.py makes ollin.bin of it.

; The routines of the system ROM. They draw with DP on the page of the 6522 (D0), where Wait_Recal leaves it.
dp_to_c8        equ $F1AF
wait_recal      equ $F192
read_btns       equ $F1BA
do_sound        equ $F289
intensity_a     equ $F2AB
moveto_d        equ $F312
reset0ref       equ $F354
draw_line_d     equ $F3DF
draw_vlp        equ $F410
init_music_chk  equ $F687

; The memory of the system
buttons_pressed equ $C811       ; the buttons that have just gone down
line_count      equ $C823       ; Draw_Line_d goes on with as many lines more
music_flag      equ $C856       ; 1 starts a tune, 0 once it is over
scale           equ $D004       ; how long the beam moves: the size of what is drawn

; Ours
turn            equ $C880       ; the two angles, 256 to a turn
tilt            equ $C881
sin_turn        equ $C882
cos_turn        equ $C883
sin_tilt        equ $C884
cos_tilt        equ $C885
count           equ $C886
solid           equ $C887       ; 0, 2, 4 or 6: where its address is in `solids`
images          equ $C888       ; how many are left before the next solid
depth           equ $C889
points          equ $C890       ; y, x and depth of each point, as it is turned

solid_size      equ $A8
solid_y         equ -24         ; the middle of the solid, below that of the screen
name_y          equ 92

; What the ROM looks for in a cartridge, and shows before it starts it
        fcc "g GCE 2026"
        fcb $80
        fdb tune
        fcb -8,80,32,-60        ; height, width, y, x
        fcc "OLLIN DEMO"
        fcb $80,0

start:  clr turn
        clr tilt
        clr solid
        lda #250
        sta images
        lda #1
        sta music_flag

image:  jsr dp_to_c8
        ldu #tune
        jsr init_music_chk
        jsr wait_recal
        jsr do_sound
        lda music_flag
        bne playing
        inc music_flag          ; the tune is over: it begins again
playing:
        jsr read_btns
        lda buttons_pressed
        bne next
        dec images
        bne same
next:   lda solid
        adda #2
        anda #6
        sta solid
        lda #250
        sta images
same:   lda turn
        adda #2
        sta turn
        inc tilt

        ldb turn
        bsr sine
        sta sin_turn
        addb #64
        bsr sine
        sta cos_turn
        ldb tilt
        bsr sine
        sta sin_tilt
        addb #64
        bsr sine
        sta cos_tilt

        bsr draw_name
        ldx #solids
        ldb solid
        abx
        ldy ,x
        bsr turn_points
        lbsr draw_edges
        bra image

; A = the sine of B, from -127 to 127
sine:   ldx #sine_table
        abx
        lda ,x
        rts

draw_name:
        jsr reset0ref
        lda #$7F
        sta <scale
        jsr intensity_a
        lda #name_y
        clrb
        jsr moveto_d
        ldb tilt
        lslb
        bsr sine
        asra
        asra
        adda #88                ; from 57 to 119
        sta <scale
        ldx #name
        jmp draw_vlp

; Turns the points of the solid at Y, and leaves Y on its edges. The solids look the same from both ends, so that each point turned gives the opposite one too.
turn_points:
        lda ,y+
        sta count
        ldu #points
turn_point:
        lda ,y                  ; x cos - z sin
        ldb cos_turn
        bsr times
        sta 1,u
        lda 2,y
        ldb sin_turn
        bsr times
        nega
        adda 1,u
        sta 1,u
        nega
        sta 4,u
        lda ,y                  ; depth = x sin + z cos
        ldb sin_turn
        bsr times
        sta depth
        lda 2,y
        ldb cos_turn
        bsr times
        adda depth
        sta depth
        ldb sin_tilt            ; y cos - depth sin
        bsr times
        nega
        sta ,u
        lda 1,y
        ldb cos_tilt
        bsr times
        adda ,u
        sta ,u
        nega
        sta 3,u
        lda 1,y                 ; y sin + depth cos
        ldb sin_tilt
        bsr times
        sta 2,u
        lda depth
        ldb cos_tilt
        bsr times
        adda 2,u
        sta 2,u
        nega
        sta 5,u
        leau 6,u
        leay 3,y
        dec count
        bne turn_point
        rts

; A = A * B / 128, both signed: MUL has no sign, which is put back afterwards
times:  pshs a,b
        tsta
        bpl times_a
        nega
times_a:
        tstb
        bpl times_b
        negb
times_b:
        mul
        lslb
        rola
        ldb ,s
        eorb 1,s
        bpl times_end
        nega
times_end:
        leas 2,s
        rts

; Draws the edges at Y, two points each
draw_edges:
        lda #solid_size
        sta <scale
        lda ,y+
        sta count
draw_edge:
        ldx #points
        ldb ,y+
        abx
        ldu #points
        ldb ,y+
        leau b,u
        lda 2,x                 ; the brightness goes with the depth of its middle
        adda 2,u
        nega
        asra
        asra
        adda #$48
        jsr intensity_a
        jsr reset0ref
        ldd ,x
        adda #solid_y
        jsr moveto_d
        clr line_count
        ldd ,u
        suba ,x
        subb 1,x
        jsr draw_line_d
        dec count
        bne draw_edge
        rts

; The name, for Draw_VLp: 0 moves and $FF draws, by y and x, up to a 1
name:   fcb 0,12,-56
        fcb $FF,0,16, $FF,-24,0, $FF,0,-16, $FF,24,0
        fcb 0,0,24, $FF,-24,0, $FF,0,16
        fcb 0,24,8, $FF,-24,0, $FF,0,16
        fcb 0,0,8, $FF,0,16, 0,0,-8, $FF,24,0, 0,0,-8, $FF,0,16
        fcb 0,-24,8, $FF,24,0, $FF,-24,16, $FF,24,0
        fcb 1

; A tune for the ROM: the addresses of an envelope and of a vibrato, then notes ($11 is middle C, 0 the G of the octave below; $80 more when another voice plays with it) and their length in images
tune:   fdb envelope,vibrato
        fcb $91,$05,24, $93,$05,24, $95,$0C,24, $91,$0C,24
        fcb $91,$05,24, $93,$05,24, $95,$0C,24, $91,$0C,24
        fcb $95,$05,24, $96,$05,24, $98,$0C,48
        fcb $95,$05,24, $96,$05,24, $98,$0C,48
        fcb $98,$05,12, $9A,$05,12, $98,$05,12, $96,$05,12, $95,$0C,24, $91,$0C,24
        fcb $98,$05,12, $9A,$05,12, $98,$05,12, $96,$05,12, $95,$0C,24, $91,$0C,24
        fcb $91,$05,24, $8C,$00,24, $91,$05,48
        fcb $91,$05,24, $8C,$00,24, $91,$05,48
        fcb $3F,$80
envelope:
        fdb $FFEE,$DDCC,$BBAA,$9988,$7766,$5544,$3322,$1100
vibrato:
        fcb 0,0,0,0,0,0,0,0

sine_table:
        sines 127

; A solid: how many points, one of each opposite pair (x, y, z), then how many edges and the two points of each. Point n is at 3n; the opposite of an even one is the next.
solids: fdb cube,octahedron,cuboctahedron,icosahedron
cube:
        fcb 4
        fcb 35,35,35
        fcb 35,35,-35
        fcb 35,-35,35
        fcb 35,-35,-35
        fcb 12
        fcb 0,6, 0,12, 0,21, 3,9, 3,15, 3,18
        fcb 6,15, 6,18, 9,12, 9,21, 12,18, 15,21
octahedron:
        fcb 3
        fcb 60,0,0
        fcb 0,60,0
        fcb 0,0,60
        fcb 12
        fcb 0,6, 0,9, 0,12, 0,15, 3,6, 3,9
        fcb 3,12, 3,15, 6,12, 6,15, 9,12, 9,15
cuboctahedron:
        fcb 6
        fcb 42,42,0
        fcb 42,-42,0
        fcb 42,0,42
        fcb 42,0,-42
        fcb 0,42,42
        fcb 0,42,-42
        fcb 24
        fcb 0,12, 0,18, 0,24, 0,30, 3,15, 3,21
        fcb 3,27, 3,33, 6,12, 6,18, 6,27, 6,33
        fcb 9,15, 9,21, 9,24, 9,30, 12,24, 12,33
        fcb 15,27, 15,30, 18,27, 18,30, 21,24, 21,33
icosahedron:
        fcb 6
        fcb 0,32,51
        fcb 0,32,-51
        fcb 32,51,0
        fcb 32,-51,0
        fcb 51,0,32
        fcb -51,0,32
        fcb 30
        fcb 0,9, 0,12, 0,21, 0,24, 0,30, 3,6
        fcb 3,15, 3,18, 3,27, 3,33, 6,12, 6,21
        fcb 6,27, 6,33, 9,15, 9,18, 9,24, 9,30
        fcb 12,21, 12,24, 12,33, 15,18, 15,27, 15,30
        fcb 18,24, 18,33, 21,27, 21,30, 24,33, 27,30
