; TSUCC: successors of the instruction decoded at IX (record), IY = register image
; in: IX record, IY image, DE output record.  All 8 output bytes are written.
; ATTR, one byte per flow class: b7-6 count, b3-2 source (x4), b1-0 flags
;   source 0 next address, 4 target, 8 word at SP, 12 register named by the condition
; HALT reads source 1 at offset 3 of the record, which is zero.
TSUCC:
        ld c,(ix+2)         ; flow class
        ld b,0
        ld hl,ATTR
        add hl,bc
        ld a,(hl)           ; attribute byte
        ld c,(ix+0)         ; instruction length
        ld l,(iy+14)        ; PC
        ld h,(iy+15)
        add hl,bc           ; HL = PC + length
        ld b,a              ; B = attribute
        push hl             ; kept for successor 1 and the step-over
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
        and 12              ; source of successor 0
        jr z,ST             ; next address: HL is it already
        cp 8
        jr c,STG
        jr z,SSP
; register named by the condition byte: HL, IX or IY in the image
        push iy
        pop hl
        ld a,(ix+3)
        add a,a
        add a,6
        jr AD
; word at SP
SSP:    ld l,(iy+12)
        ld h,(iy+13)
        jr DR
; branch target: last operand's value, at 3 + 4 * operand count
STG:    push ix
        pop hl
        ld a,(ix+4)
        add a,a
        add a,a
        add a,3
AD:     add a,l             ; HL = HL + A
        ld l,a
        adc a,h
        sub l
        ld h,a
DR:     ld a,(hl)           ; HL = word at (HL)
        inc hl
        ld h,(hl)
        ld l,a
ST:     scf
        call PUT            ; successor 0
        pop hl              ; PC + length
        ld a,b
        add a,a             ; carry: count is 2
        call PUT            ; successor 1
        ld a,b
        rrca                ; carry: call flag
PUT:    sbc a,a             ; store HL at (DE) if carry, else zero
        ld c,a
        ld a,l
        and c
        ld (de),a
        inc de
        ld a,h
        and c
        ld (de),a
        inc de
        ret
ATTR:   DB $40,$44,$84,$44,$84,$84,$45,$85,$45,$48,$88,$48,$4C,$06
