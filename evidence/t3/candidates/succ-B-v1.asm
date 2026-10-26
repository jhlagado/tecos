; TSUCC: successors of the instruction decoded at IX (record), IY = register image
; in: IX record, IY image, DE output record.  All 8 output bytes are written.
; attr byte per flow class: b7-6 count, b4-2 source, b1-0 flags
;   source 0 none, 1 next, 2 target, 3 word at SP, 4 register
TSUCC:
        ld c,(ix+2)         ; flow class
        ld b,0
        ld hl,ATTR
        add hl,bc
        ld b,(hl)           ; B = attribute byte
        ld a,(ix+0)         ; length
        add a,(iy+14)       ; + PC low
        ld l,a
        ld a,(iy+15)
        adc a,0             ; + PC high
        ld h,a
        push hl             ; save PC + length
        ld a,b
        rlca
        rlca
        and 3               ; count
        ld (de),a
        inc de
        ld a,b
        and 3               ; flags
        ld (de),a
        inc de
        ld a,b
        rra
        rra
        and 7               ; source of successor 0
        ld hl,0             ; none: stores zero
        jr z,ST
        dec a
        jr z,SN
        dec a
        jr z,ST2
        dec a
        jr nz,SR
; word at SP
        ld l,(iy+12)
        ld h,(iy+13)
        jr DR
; branch target: last operand's value, at 3 + 4*count
ST2:    push ix
        pop hl
        ld a,(ix+4)
        add a,a
        add a,a
        add a,3
        jr AD
SN:     pop hl              ; next address again
        push hl
        jr ST
; register named by the condition byte: HL, IX or IY in the image
SR:     push iy
        pop hl
        ld a,(ix+3)
        add a,a
        add a,6
AD:     add a,l             ; HL = HL + A
        ld l,a
        adc a,h
        sub l
        ld h,a
DR:     ld a,(hl)           ; HL = word at (HL)
        inc hl
        ld h,(hl)
        ld l,a
ST:     ld c,255
        call PUT            ; successor 0
        pop hl              ; PC + length
        ld a,b
        add a,a
        sbc a,a             ; mask: count is 2
        ld c,a
        call PUT            ; successor 1
        ld a,b
        rrca
        sbc a,a             ; mask: call flag
        ld c,a
PUT:    ld a,l              ; store HL and mask C at (DE)
        and c
        ld (de),a
        inc de
        ld a,h
        and c
        ld (de),a
        inc de
        ret
ATTR:   DB $44,$48,$88,$48,$88,$88,$49,$89,$49,$4C,$8C,$4C,$50,$02
