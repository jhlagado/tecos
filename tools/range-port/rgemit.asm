; Range analysis, continued from
; RANGE.ASM: admission and emission.

; Mark the steps that need a check, in
; descriptor bit 15, and select the
; ILLEGAL QUANTITY hook when one does.
; A narrowed value, the result or a \
; dividend, that may not fit a word is
; checked by the step that made it,
; from operands that fit: P/V after
; ADC or SBC, -32768 for negation, or a
; window on H before * 2^k, k to 7.
; Carry when anything else would need
; a check. Main registers change.

rgAdmit:
  xor a
  ld (RGCHKS),a
  ld (RGI),a

.adLp:
  ld a,(RGCOUNT)
  ld hl,RGI
  cp (hl)        ; all done?
  jp z,.adEnd
  ld a,(hl)
  call rgNarr    ; narrowed?
  jr nz,.adNx
  ld a,(RGI)
  call rgFits    ; may it not fit?
  jr nc,.adNx
  ld a,(RGI)
  call rgOp
  cp RG_NEG
  jr z,.adNeg
  cp RG_ADD
  jr z,.adAS
  cp RG_SUB
  jr z,.adAS
  cp RG_MUL      ; nothing else
  scf            ; can check
  ret nz
  ld a,(RGI)
  dec a
  call rgValA    ; the constant
  ld a,d
  or a           ; carry clear
  call m,rgNegW  ; its size
  ret c
  call rgLog2    ; B = its power
  ret c
  ld a,b
  cp 8           ; k to 7
  ccf
  ret c
  jr .adL2

.adNeg:
  ld a,(RGI)
  dec a          ; the operand
  jr .adOp

.adAS:
  ld a,(RGI)
  dec a
  call rgOp
  cp RG_CONST
  jr nz,.adBin
  ld a,(RGI)
  dec a
  call rgValA
  call rgNegW    ; its negation a word?
  ret c

.adL2:
  ld a,(RGI)
  sub 2          ; the left operand

.adOp:
  call rgFits
  ret c
  jr .adMk

.adBin:
  ld a,(RGI)
  dec a
  call rgFits    ; the right fits?
  ret c
  ld a,(RGI)
  dec a
  call rgStA
  dec a          ; the left's end
  call rgFits
  ret c

.adMk:
  ld a,(RGI)
  call rgFct
  inc hl
  set 7,(hl)     ; checked here
  ld a,1
  ld (RGCHKS),a

.adNx:
  ld hl,RGI
  inc (hl)
  jp .adLp

.adEnd:
  ld a,(RGCHKS)
  or a           ; any check?
  call nz,intHooks  ; the hook
  or a
  ret

; Z when step A is narrowed: the
; result, or a \ dividend. A, C and HL
; change.

rgNarr:
  ld c,a
  ld a,(RGCOUNT)
  dec a
  cp c           ; the last step?
  ret z
  ld a,c
  add a,2
  call rgOp      ; a \ two on?
  cp RG_IDIV
  ret

; Carry when step A may not fit a word.
; A literal always does. A and HL
; change.

rgFits:
  push af
  call rgOp
  cp RG_CONST
  jr z,.ftC
  pop af
  call rgFct
  ld a,(hl)
  and $3F        ; the width
  bit 6,(hl)     ; signed?
  jr nz,.ftS
  cp 16          ; to 15 bits fits
  ccf
  ret

.ftS:
  cp 17          ; to 16 bits fits
  ccf
  ret

.ftC:
  pop af
  or a
  ret

; NZ when step A checks itself. A and
; HL change.

rgChk:
  call rgFct
  inc hl
  bit 7,(hl)
  ret

; Emit the records in order, with the
; value in HL and earlier ones pushed.
; A load or literal just before a
; binary step is its right operand,
; which the step takes as LD DE or an
; immediate. Main registers change.

rgEmit:
  xor a
  ld (RGLIVE),a  ; nothing in HL
  ld (RGI),a

.emLp:
  ld a,(RGCOUNT)
  ld hl,RGI
  cp (hl)        ; all done?
  ret z
  ld a,(hl)
  call rgOp
  cp RG_NEG
  jr nc,.emOp
  ld a,(RGI)
  inc a
  call rgOp
  cp RG_ADD      ; before a binary step?
  jr nc,.emNx
  ld a,(RGLIVE)
  or a           ; a value in HL?
  jr z,.emV
  ld a,$E5       ; PUSH HL
  rst $08

.emV:
  ld a,1
  ld (RGLIVE),a
  ld a,(RGI)
  call rgOp
  cp RG_LOAD
  jr z,.emLd
  ld a,(RGI)
  call rgValA
  ld a,$21       ; LD HL,n
  call emitW
  jr .emNx

.emLd:
  ld a,(RGI)
  call rgCell    ; DE = its cell
  ld a,$2A       ; LD HL,(cell)
  call emitW

.emNx:
  ld hl,RGI
  inc (hl)       ; the next step
  jr .emLp

.emOp:
  cp RG_ADD
  jr z,.emAS
  cp RG_SUB
  jr z,.emAS
  cp RG_MUL
  jp z,.emMul
  cp RG_IDIV
  jp z,.emDiv

; Negation, and when checked, LD A,H,
; XOR 80H, OR L and JP Z to the hook:
; only -32768 negates to 8000h.

  call rgNegt
  ld a,(RGI)
  call rgChk
  jr z,.emNx
  rst $18
  DB 4,$7C,$EE,$80,$B5
  ld a,$CA       ; JP Z,hook
  call rgHook
  jr .emNx

; + and -. A constant is added in
; place, a load is LD DE,(cell), and a
; value computed after the left one is
; POP DE, with EX DE,HL for -. Then
; ADD HL,DE, or OR A and ADC or SBC,
; with JP PE to the hook when checked.

.emAS:
  ld (RGOPER),a
  ld a,(RGI)
  dec a
  call rgOp
  cp RG_CONST
  jr z,.emAC
  cp RG_LOAD
  jr nz,.emPop
  ld a,(RGI)
  dec a
  call rgCell
  ld a,$ED
  rst $08
  ld a,$5B       ; LD DE,(cell)
  call emitW
  jr .emASo

.emPop:
  ld a,$D1       ; POP DE
  rst $08
  ld a,(RGOPER)
  cp RG_SUB
  jr nz,.emASo
  ld a,$EB       ; EX DE,HL
  rst $08

.emASo:
  ld a,(RGOPER)
  cp RG_SUB
  jr z,.emSb
  ld a,(RGI)
  call rgChk
  jr nz,.emAdc
  ld a,$19       ; ADD HL,DE
  rst $08
  jp .emNx

.emAdc:
  rst $18
  DB 3,$B7,$ED,$5A  ; OR A: ADC HL,DE
  jr .emPe

.emSb:
  rst $18
  DB 3,$B7,$ED,$52  ; OR A: SBC HL,DE
  ld a,(RGI)
  call rgChk
  jp z,.emNx

.emPe:
  ld a,$EA       ; JP PE,hook
  call rgHook
  jp .emNx

; A constant: checked, LD DE,c and the
; ADC. Between two bytes, H zero, INC
; L or DEC L, or LD A,L with ADD A,n
; or SUB n and LD L,A. Else rgAddTo.

.emAC:
  ld a,(RGI)
  dec a
  call rgValA    ; DE = the constant
  ld a,(RGOPER)
  cp RG_SUB
  call z,rgNegW  ; - C is + -C
  ld a,(RGI)
  call rgChk
  jr z,.emAU
  ld a,$11       ; LD DE,c
  call emitW
  jr .emAdc

.emAU:
  ld a,(RGI)
  sub 2
  call rgUByte   ; the left a byte?
  jr nz,.emAT
  ld a,(RGI)
  call rgUByte   ; and the sum?
  jr nz,.emAT
  ld a,e
  bit 7,d
  jr nz,.emBN
  cp 3           ; 1 or 2?
  jr nc,.emBA
  ld b,a
  ld hl,TbIncL
  jr .emRp

.emBA:
  ld a,$7D       ; LD A,L
  rst $08
  ld a,$C6       ; ADD A,n

.emBo:
  rst $08
  ld a,e
  rst $08
  ld a,$6F       ; LD L,A
  rst $08
  jp .emNx

.emBN:
  neg            ; its size
  cp 3
  jr nc,.emBS
  ld b,a
  ld hl,TbDecL

.emRp:
  call rgRepT
  jp .emNx

.emBS:
  ld e,a
  ld a,$7D       ; LD A,L
  rst $08
  ld a,$D6       ; SUB n
  jr .emBo

.emAT:
  call rgAddTo
  jp .emNx

; * by a constant: LD HL,0 for zero.
; Checked, by -2^k or 2^k: negate for a
; negative one, then LD A,H, ADD A,2^
; (7-k), CP 2^(8-k), JP NC to the hook
; and k ADD HL,HL. Else rgMulBy.

.emMul:
  ld a,(RGI)
  dec a
  call rgValA    ; DE = the constant
  ld a,d
  or e
  jr nz,.emM1
  ld a,$21       ; LD HL,0
  call emitW
  jp .emNx

.emM1:
  ld a,(RGI)
  call rgChk
  jr nz,.emMC
  call rgMulBy
  jp .emNx

.emMC:
  bit 7,d
  jr z,.emMP
  call rgNegt
  call rgNegW    ; its size

.emMP:
  call rgLog2    ; B = k
  ld a,$7C       ; LD A,H
  rst $08
  ld a,$C6       ; ADD A,n
  rst $08
  ld a,7
  sub b
  call rgPow2
  rst $08
  ld a,$FE       ; CP n
  rst $08
  ld a,8
  sub b
  call rgPow2
  rst $08
  ld a,$D2       ; JP NC,hook
  push bc
  call rgHook
  pop bc
  ld hl,TbAddHL
  jp .emRp

; \ by 2^k. A dividend never negative
; shifts in zeros: k SRL L for 8 bits,
; LD L,H and LD H,0 for 8 of them,
; else SRL H, RR L. One that may be
; negative first has BIT 7,H, JR Z and
; a bias of 2^k - 1, then LD L,H, LD
; A,H, RLA, SBC A,A, LD H,A for 8
; shifts, SRA L when it fits 8 bits
; signed, else SRA H, RR L.

.emDiv:
  ld a,(RGI)
  dec a
  call rgValA
  call rgLog2    ; B = k
  inc b
  dec b          ; by 1?
  jp z,.emNx
  ld a,(RGI)
  sub 2
  call rgFct
  ld c,(hl)      ; the dividend's
  ld a,c
  and $3F        ; its width
  bit 6,c
  jr nz,.edS
  cp 9           ; a byte?
  jr nc,.edW
  ld a,b
  cp 8
  ld hl,TbSrlL
  jp c,.emRp
  rst $18
  DB 2,$2E,0     ; LD L,0
  jp .emNx

.edW:
  ld a,b
  cp 8
  ld hl,TbSrlHL
  jp c,.emRp
  rst $18
  DB 3,$6C,$26,0    ; LD L,H: LD H,0
  ld a,b
  sub 8          ; the shifts left
  ld b,a
  ld hl,TbSrlL
  jp .emRp

.edS:
  push af        ; its width
  push bc
  rst $18
  DB 3,$CB,$7C,$28  ; BIT 7,H: JR Z
  ld de,1

.edB:
  sla e
  rl d
  djnz .edB
  dec de         ; the bias
  ld a,d
  or a
  jr nz,.edBw
  ld a,e
  cp 4
  jr nc,.edBw
  rst $08        ; JR past A INC HL
  ld b,a
  ld hl,TbIncHL
  call rgRepT
  jr .edSh

.edBw:
  ld a,4         ; JR past 4 bytes
  rst $08
  ld a,$11       ; LD DE,bias
  call emitW
  ld a,$19       ; ADD HL,DE
  rst $08

.edSh:
  pop bc         ; B = k
  pop af         ; the width
  ld c,a
  ld a,b
  cp 8
  jr c,.edS2
  rst $18
  DB 5,$6C,$7C,$17,$9F,$67
  ld a,b
  sub 8          ; the shifts left
  ld b,a
  ld hl,TbSraL
  jp .emRp

.edS2:
  ld a,c
  cp 9           ; 8 bits signed?
  ld hl,TbSraL
  jp c,.emRp
  ld hl,TbSraHL
  jp .emRp

; Emit the negation of HL: XOR A, SUB
; L, LD L,A, SBC A,A, SUB H, LD H,A.

rgNegt:
  rst $18
  DB 6,$AF,$95,$6F,$9F,$94,$67
  ret

; Emit JP with condition opcode A to
; the ILLEGAL QUANTITY hook.

rgHook:
  ld de,(NOUTERR)
  jp emitW

; DE = the cell of the scalar recorded
; at A, bound now that the form is
; admitted. Main registers change.

rgCell:
  call rgRec
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; the name's source
  call nameKey   ; DE, A its kind
  jp vCell

; Z when step A's descriptor is never
; negative and fits 8 bits. A and HL
; change.

rgUByte:
  call rgFct
  ld a,(hl)
  and $7F
  cp 9
  ccf
  sbc a,a        ; 00h if to 8 bits
  ret

; Add DE to HL modulo 2^16: nothing for
; 0, LD A,H, ADD A,n, LD H,A for a
; multiple of 256, INC HL or DEC HL to
; three times, else LD DE,n, ADD HL,DE.
; Main registers but DE change.

rgAddTo:
  ld a,d
  or e
  ret z          ; zero
  ld a,e
  or a
  jr nz,.aT2
  rst $18
  DB 2,$7C,$C6   ; LD A,H: ADD A,n
  ld a,d
  rst $08
  ld a,$67       ; LD H,A
  rst $08
  ret

.aT2:
  ld hl,3
  add hl,de      ; -3 to 3 is 0 to 6
  ld a,h
  or a
  jr nz,.aTw
  ld a,l
  cp 7
  jr nc,.aTw
  sub 3
  jr c,.aTd
  ld b,a
  ld hl,TbIncHL
  jr rgRepT

.aTd:
  neg            ; times
  ld b,a
  ld hl,TbDecHL
  jr rgRepT

.aTw:
  ld a,$11       ; LD DE,n
  call emitW
  ld a,$19       ; ADD HL,DE
  rst $08
  ret

; Emit the sequence at HL, a count and
; its bytes, B times. Main registers
; change.

rgRepT:
  inc b
  dec b
  ret z

.rTLp:
  push bc
  push hl
  ld b,(hl)      ; its length
  inc hl
  call emitHb
  pop hl
  pop bc
  djnz .rTLp
  ret

TbIncL:   DB    1,$2C
TbDecL:   DB    1,$2D
TbIncHL:  DB    1,$23
TbDecHL:  DB    1,$2B
TbAddHL:  DB    1,$29
TbSrlL:   DB    2,$CB,$3D
TbSraL:   DB    2,$CB,$2D
TbSrlHL:  DB    4,$CB,$3C,$CB,$1D
TbSraHL:  DB    4,$CB,$2C,$CB,$1D

; A = 2^A, A from 0 to 7. B survives.

rgPow2:
  push bc
  ld b,a
  ld a,1
  inc b

.p2Lp:
  dec b
  jr z,.p2X
  add a,a
  jr .p2Lp

.p2X:
  pop bc
  ret

; HL times DE modulo 2^16: negate for a
; negative DE, then for 2^k, k ADD
; HL,HL, LD H,L and LD L,0 for 8 of
; them; else LD D,H, LD E,L and an ADD
; HL,HL for each bit after the top, with
; ADD HL,DE for each one bit. Main
; registers change.

rgMulBy:
  bit 7,d
  jr z,.mB1
  call rgNegt
  call rgNegW    ; its size
  ld b,15
  jr c,.mBp      ; 8000h is 2^15

.mB1:
  call rgLog2    ; B = k
  jr c,.mBsa

.mBp:
  ld a,b
  cp 8
  jr c,.mBs
  rst $18
  DB 3,$65,$2E,0    ; LD H,L: LD L,0
  ld a,b
  sub 8          ; the shifts left
  ld b,a

.mBs:
  ld hl,TbAddHL
  jp rgRepT

.mBsa:
  rst $18
  DB 2,$54,$5D   ; LD D,H: LD E,L
  ld b,16

.mBt:
  dec b
  sla e
  rl d           ; past the top bit
  jr nc,.mBt

.mBl:
  inc b
  dec b
  ret z
  ld a,$29       ; ADD HL,HL
  rst $08
  sla e
  rl d           ; the next bit
  jr nc,.mBn
  ld a,$19       ; ADD HL,DE
  rst $08

.mBn:
  dec b
  jr .mBl
