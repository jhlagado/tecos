; Range analysis, continued from
; RANGE.ASM: admission and emission.

; Mark the steps that need a check and
; select the ILLEGAL QUANTITY hook when
; one does. A narrowed value, the
; result or a \ dividend, that may not
; fit a word is checked by the step
; that made it when rgOne allows,
; descriptor bit 15, else computed in
; 24 bits by RGWIDE.ASM, bit 12. Carry
; when neither can. Main registers
; change.

rgAdmit:
  call rgParent  ; each parent
  xor a          ; zero
  ld (RGCHKS),a  ; no check yet
  ld (RGI),a     ; from step 0

.adlp:
  ld a,(RGCOUNT)    ; the count
  ld hl,RGI      ; the step
  cp (hl)        ; all done?
  jr z,.adend    ; all done
  ld a,(hl)      ; this step
  call rgRelW    ; compares words?
  ret c          ; no: refused
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 1,(hl)     ; I16MUL's product?
  jr z,.adw      ; no
  ld a,(RGI)     ; this step
  call rgNarr    ; narrowed?
  scf            ; else its value may
  ret nz         ; pass a word: refused

.adw:
  ld a,(RGI)     ; this step
  call rgNarr    ; narrowed?
  jr nz,.adnx    ; not narrowed
  ld a,(RGI)     ; this step
  call rgFits    ; may it not fit?
  jr nc,.adnx    ; it fits
  call rgOne     ; checks itself?
  ld b,$80       ; checked there
  jr nc,.admk    ; it does
  ld a,(RGI)     ; this step
  call rgWide    ; a wide region?
  ret c          ; neither: refused
  ld b,$10       ; a 24-bit check

.admk:
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  ld a,(hl)      ; its marks
  or b           ; and the check
  ld (hl),a      ; marked
  ld a,1         ; a check
  ld (RGCHKS),a  ; is needed

.adnx:
  ld hl,RGI      ; the step
  inc (hl)       ; the next
  jr .adlp       ; and on

.adend:
  ld a,(RGCHKS)  ; any check?
  or a           ; any check?
  call nz,intHooks  ; the hook
  or a           ; carry clear
  ret            ; admitted

; No carry when step RGI checks itself,
; from operands that fit: P/V after ADC
; or SBC, -32768 for negation, or a
; window on H before * 2^k, k to 7. A,
; B, DE and HL change.

rgOne:
  ld a,(RGI)     ; this step
  call rgOp      ; its operation
  cp RG_NEG      ; a negation?
  jr z,.onneg
  cp RG_ADD      ; +?
  jr z,.onas
  cp RG_SUB      ; -?
  jr z,.onas
  cp RG_MUL      ; nothing else
  scf            ; can check
  ret nz         ; else none
  ld a,(RGI)     ; this step
  dec a          ; its constant
  call rgValA    ; the constant
  ld a,d         ; its sign
  or a           ; carry clear
  call m,rgNegW  ; its size
  ret c          ; -32768
  call rgLog2    ; B = its power
  ret c          ; not a power
  ld a,b         ; the power
  cp 8           ; k to 7
  ccf            ; carry: 8 or more
  ret c          ; too big
  jr .onl2       ; the left fits?

.onneg:
  ld a,(RGI)     ; this step
  dec a          ; the operand
  jp rgFits      ; carry: may not fit

.onas:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_CONST    ; a constant?
  jr nz,.onbin   ; no: two values
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; its value
  call rgNegW    ; its negation a word?
  ret c          ; -32768

.onl2:
  ld a,(RGI)     ; this step
  sub 2          ; the left operand
  jp rgFits      ; carry: may not fit

.onbin:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgFits    ; the right fits?
  ret c          ; no
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgStA     ; its start
  dec a          ; the left's end
  jp rgFits      ; carry: may not fit

; Z when step A is narrowed: the result
; but an IF's condition, or an operand
; of \, MOD, NOT, AND, OR or XOR, or a
; subscript, of one or two. A, C and HL
; change.

rgNarr:
  ld c,a         ; the step
  ld a,(RGCOUNT)    ; the count
  dec a          ; the last step
  cp c           ; the last step?
  jr nz,.nrop    ; no
  ld a,(RGCOND)  ; a condition?
  or a           ; Z if not
  ret

.nrop:
  ld a,c         ; the step
  ld hl,RGPAR    ; its parent
  call rgIdx
  ld a,(hl)      ; the parent
  call rgOp      ; its operation
  cp RG_NOT      ; NOT?
  ret z
  cp RG_IDIV     ; \?
  ret z
  cp RG_MOD      ; MOD?
  ret z
  cp RG_ELEM     ; a subscript?
  ret z
  cp RG_E2       ; one of two?
  ret z
  cp RG_AND      ; AND, OR, XOR?
  jr c,.nrno     ; below
  cp RG_XOR+1    ; above?
  jr nc,.nrno
  cp a           ; Z: narrowed
  ret

.nrno:
  or a           ; NZ: an operation
  ret

; Carry when step A may not fit a word.
; A literal always does. A and HL
; change.

rgFits:
  push af        ; kept
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr z,.ftc      ; always fits
  pop af         ; the step
  call rgFct     ; its descriptor
  ld a,(hl)      ; its low byte
  and $3F        ; the width
  bit 6,(hl)     ; signed?
  jr nz,.fts
  cp 16          ; to 15 bits fits
  ccf            ; carry if not
  ret            ; done

.fts:
  cp 17          ; to 16 bits fits
  ccf            ; carry if not
  ret            ; done

.ftc:
  pop af         ; drop it
  or a           ; fits
  ret            ; done

; NZ when step A checks itself. A and
; HL change.

rgChk:
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 7,(hl)     ; checked?
  ret            ; NZ if so

; Emit the records in order, with the
; value in HL, or C:HL for a wide one,
; and earlier ones pushed.
; A load or literal just before a
; binary step is its right operand,
; which the step takes as LD DE or an
; immediate. Main registers change.

rgEmit:
  xor a          ; nothing yet
  ld (RGLIVE),a  ; nothing in HL
  ld (RGI),a     ; from step 0

.emlp:
  ld a,(RGCOUNT)    ; the count
  ld hl,RGI      ; the step
  cp (hl)        ; all done?
  ret z          ; all done
  ld a,(hl)      ; this step
  call rgOp      ; its operation
  cp RG_NEG      ; a value?
  jr nc,.emop    ; no: an operation
  ld a,(RGI)     ; this step
  inc a          ; the next
  call rgOp      ; its operation
  cp RG_ADD      ; before a binary step?
  jr nc,.emnx    ; a right operand
  ld a,(RGLIVE)  ; a value before?
  or a           ; a value in HL?
  jr z,.emv      ; no
  call rgPush    ; kept

.emv:
  ld a,1         ; now one
  ld (RGLIVE),a  ; in HL
  ld a,(RGI)     ; this step
  call rgOp      ; its operation
  cp RG_LOAD     ; a load?
  jr z,.emld     ; yes
  ld a,(RGI)     ; this step
  call rgValA    ; DE = its value
  ld a,$21       ; LD HL,n
  call emitW     ; LD HL,n
  jr .emnx       ; done

.emld:
  ld a,(RGI)     ; this step
  call rgCell    ; DE = its cell
  ld a,$2A       ; LD HL,(cell)
  call emitW     ; LD HL,(cell)

.emnx:
  call rgPost    ; widened or checked
  call rgPostL   ; truths and jumps
  ld hl,RGI      ; the step
  inc (hl)       ; the next step
  jr .emlp       ; and on

.emop:
  ld b,a         ; the operation
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 6,(hl)     ; wide?
  ld a,b         ; the operation
  jr z,.emhl     ; no
  call rgEmWd    ; in C:HL
  jr .emnx       ; done

.emhl:
  cp RG_IFDV     ; / rounded down?
  jr z,.emfd
  cp RG_NOT      ; NOT?
  jr z,.emlg
  cp RG_REL      ; a relation or logic?
  jr c,.emar     ; no

.emlg:
  call rgEmLg    ; emitted
  jr .emnx       ; done

; / rounded down by 2^k is an
; arithmetic shift, as \ by 2^k is
; without its bias; by anything else,
; I16DIV.

.emfd:
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr nz,.emfdr   ; no
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgValA    ; its value
  call rgLog2    ; a power of two?
  jp nc,.emdsh   ; yes: shifts

.emfdr:
  ld a,RG_IFDV   ; I16DIV's
  jr .emlg

.emar:
  cp RG_ADD      ; +?
  jr z,.emas
  cp RG_SUB      ; -?
  jr z,.emas
  cp RG_MUL      ; *?
  jp z,.emmul
  cp RG_IDIV     ; \?
  jp z,.emdiv

; Negation, and when checked, LD A,H,
; XOR 80H, OR L and JP Z to the hook:
; only -32768 negates to 8000h.

  call rgNegt    ; a negation
  ld a,(RGI)     ; this step
  call rgChk     ; checked?
  jr z,.emnx     ; no
  rst $18        ; the check
  DB 4,$7C,$EE,$80,$B5
  ld a,$CA       ; JP Z,hook
  call rgHook    ; to the hook
  jr .emnx       ; done

; + and -. A constant is added in
; place, a load is LD DE,(cell), and a
; value computed after the left one is
; POP DE, with EX DE,HL for -. Then
; ADD HL,DE, or OR A and ADC or SBC,
; with JP PE to the hook when checked.

.emas:
  ld (RGOPER),a  ; kept
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_CONST    ; a constant?
  jr z,.emac
  cp RG_LOAD     ; a load?
  jr nz,.empop   ; no: computed
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgCell    ; DE = its cell
  ld a,$ED       ; the prefix
  rst $08        ; emitted
  ld a,$5B       ; LD DE,(cell)
  call emitW     ; LD DE,(cell)
  jr .emaso      ; the operation

.empop:
  ld a,$D1       ; POP DE
  rst $08        ; emitted
  ld a,(RGOPER)  ; the operation
  cp RG_SUB      ; -?
  jr nz,.emaso   ; no
  ld a,$EB       ; EX DE,HL
  rst $08        ; emitted

.emaso:
  ld a,(RGOPER)  ; the operation
  cp RG_SUB      ; -?
  jr z,.emsb     ; yes
  ld a,(RGI)     ; this step
  call rgChk     ; checked?
  jr nz,.emadc   ; yes
  ld a,$19       ; ADD HL,DE
  rst $08        ; emitted
  jp .emnx       ; done

.emadc:
  rst $18        ; emitted
  DB 3,$B7,$ED,$5A  ; OR A: ADC HL,DE
  jr .empe       ; then the jump

.emsb:
  rst $18        ; emitted
  DB 3,$B7,$ED,$52  ; OR A: SBC HL,DE
  ld a,(RGI)     ; this step
  call rgChk     ; checked?
  jp z,.emnx     ; no

.empe:
  ld a,$EA       ; JP PE,hook
  call rgHook    ; to the hook
  jp .emnx       ; done

; A constant: checked, LD DE,c and the
; ADC. Between two bytes, H zero, INC
; L or DEC L, or LD A,L with ADD A,n
; or SUB n and LD L,A. Else rgAddTo.

.emac:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = the constant
  ld a,(RGOPER)  ; the operation
  cp RG_SUB      ; -?
  call z,rgNegW  ; - C is + -C
  ld a,(RGI)     ; this step
  call rgChk     ; checked?
  jr z,.emau     ; no
  ld a,$11       ; LD DE,c
  call emitW     ; LD DE,c
  jr .emadc      ; and the ADC

.emau:
  ld a,(RGI)     ; this step
  sub 2          ; the left
  call rgUByte   ; the left a byte?
  jr nz,.emat    ; no
  ld a,(RGI)     ; this step
  call rgUByte   ; and the sum?
  jr nz,.emat    ; no
  ld a,e         ; its low byte
  bit 7,d        ; negative?
  jr nz,.embn    ; yes
  cp 3           ; 1 or 2?
  jr nc,.emba    ; 3 or more
  ld b,a         ; times
  ld hl,TbIncL   ; INC L
  jr .emrp       ; emitted

.emba:
  ld a,$7D       ; LD A,L
  rst $08        ; emitted
  ld a,$C6       ; ADD A,n

.embo:
  rst $08        ; emitted
  ld a,e         ; the constant
  rst $08        ; emitted
  ld a,$6F       ; LD L,A
  rst $08        ; emitted
  jp .emnx       ; done

.embn:
  neg            ; its size
  cp 3           ; 3 or more?
  jr nc,.embs    ; yes
  ld b,a         ; times
  ld hl,TbDecL   ; DEC L

.emrp:
  call rgRepT    ; emitted
  jp .emnx       ; done

.embs:
  ld e,a         ; its size
  ld a,$7D       ; LD A,L
  rst $08        ; emitted
  ld a,$D6       ; SUB n
  jr .embo       ; then the rest

.emat:
  call rgAddTo   ; modulo 2^16
  jp .emnx       ; done

; * by a constant: LD HL,0 for zero.
; Checked, by -2^k or 2^k: negate for a
; negative one, then LD A,H, ADD A,2^
; (7-k), CP 2^(8-k), JP NC to the hook
; and k ADD HL,HL. Else rgMulBy.

.emmul:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_CONST    ; by a constant?
  jr z,.emmk     ; yes

; By a value: the right one into DE and
; CALL I16MUL, which traps a product
; past a word.

  call intHooks  ; the conversions
  ld c,0         ; no EX after POP
  call rgDeR     ; DE = the right
  ld de,I6_MUL   ; I16MUL
  call i16Call   ; CALL it
  jp .emnx       ; done

.emmk:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = the constant
  ld a,d         ; its high byte
  or e           ; zero?
  jr nz,.emm1    ; no
  ld a,$21       ; LD HL,0
  call emitW     ; LD HL,0
  jp .emnx       ; done

.emm1:
  ld a,(RGI)     ; this step
  call rgChk     ; checked?
  jr nz,.emmc    ; yes
  call rgMulBy   ; unchecked
  jp .emnx       ; done

.emmc:
  bit 7,d        ; negative?
  jr z,.emmp     ; no
  call rgNegt    ; negated
  call rgNegW    ; its size

.emmp:
  call rgLog2    ; B = k
  ld a,$7C       ; LD A,H
  rst $08        ; emitted
  ld a,$C6       ; ADD A,n
  rst $08        ; emitted
  ld a,7         ; the window
  sub b          ; 7 - k
  call rgPow2    ; 2^(7-k)
  rst $08        ; emitted
  ld a,$FE       ; CP n
  rst $08        ; emitted
  ld a,8         ; its size
  sub b          ; 8 - k
  call rgPow2    ; 2^(8-k)
  rst $08        ; emitted
  ld a,$D2       ; JP NC,hook
  push bc        ; kept
  call rgHook    ; to the hook
  pop bc         ; back
  ld hl,TbAddHL  ; ADD HL,HL
  jp .emrp       ; k times

; \ by 2^k. A dividend never negative
; shifts in zeros: k SRL L for 8 bits,
; LD L,H and LD H,0 for 8 of them,
; else SRL H, RR L. One that may be
; negative first has BIT 7,H, JR Z and
; a bias of 2^k - 1, then LD L,H, LD
; A,H, RLA, SBC A,A, LD H,A for 8
; shifts, SRA L when it fits 8 bits
; signed, else SRA H, RR L.

.emdiv:
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr nz,.emdrt   ; no: I16IDV
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgValA    ; its value
  call rgLog2    ; a power of two?
  jr nc,.emdsh   ; yes: shifts

.emdrt:
  ld de,I6_IDV   ; I16IDV
  call rgEmRt    ; emitted
  jp .emnx       ; done

.emdsh:
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgValA    ; its value
  call rgLog2    ; B = k
  inc b          ; k zero?
  dec b          ; by 1?
  jp z,.emnx     ; by 1: nothing
  ld a,(RGI)     ; this step
  sub 2          ; the dividend
  call rgFct     ; its descriptor
  ld c,(hl)      ; the dividend's
  ld a,c         ; its width
  and $3F        ; its width
  bit 6,c        ; signed?
  jr nz,.eds     ; yes
  cp 9           ; a byte?
  jr nc,.edw     ; over 8 bits
  ld a,b         ; k
  cp 8           ; 8 or more?
  ld hl,TbSrlL   ; SRL L
  jp c,.emrp     ; k times
  rst $18        ; else L = 0
  DB 2,$2E,0     ; LD L,0
  jp .emnx       ; done

.edw:
  ld a,b         ; k
  cp 8           ; 8 or more?
  ld hl,TbSrlHL  ; SRL H: RR L
  jp c,.emrp     ; k times
  rst $18        ; a byte down
  DB 3,$6C,$26,0    ; LD L,H: LD H,0
  ld a,b         ; k
  sub 8          ; the shifts left
  ld b,a         ; less 8
  ld hl,TbSrlL   ; SRL L
  jp .emrp       ; k - 8 times

.eds:
  push af        ; its width
  push bc        ; kept
  ld a,(RGI)     ; this step
  call rgOp      ; / rounded down?
  cp RG_IFDV     ; then no bias
  jr z,.edsh
  rst $18        ; the test
  DB 3,$CB,$7C,$28  ; BIT 7,H: JR Z
  ld de,1        ; one

.edb:
  sla e          ; doubled
  rl d           ; its high byte
  djnz .edb      ; k times
  dec de         ; the bias
  ld a,d         ; its high byte
  or a           ; zero?
  jr nz,.edbw    ; no: big
  ld a,e         ; its low byte
  cp 4           ; 4 or more?
  jr nc,.edbw    ; yes
  rst $08        ; JR past A INC HL
  ld b,a         ; times
  ld hl,TbIncHL  ; INC HL
  call rgRepT    ; emitted
  jr .edsh       ; then shifts

.edbw:
  ld a,4         ; JR past 4 bytes
  rst $08        ; emitted
  ld a,$11       ; LD DE,bias
  call emitW     ; emitted
  ld a,$19       ; ADD HL,DE
  rst $08        ; emitted

.edsh:
  pop bc         ; B = k
  pop af         ; the width
  ld c,a         ; its width
  ld a,b         ; k
  cp 8           ; 8 or more?
  jr c,.eds2     ; no
  rst $18        ; a byte down
  DB 5,$6C,$7C,$17,$9F,$67
  ld a,b         ; k
  sub 8          ; the shifts left
  ld b,a         ; less 8
  ld hl,TbSraL   ; SRA L
  jp .emrp       ; k - 8 times

.eds2:
  ld a,c         ; its width
  cp 9           ; 8 bits signed?
  ld hl,TbSraL   ; SRA L
  jp c,.emrp     ; to 8 bits
  ld hl,TbSraHL  ; SRA H: RR L
  jp .emrp       ; k times

; Emit the negation of HL: XOR A, SUB
; L, LD L,A, SBC A,A, SUB H, LD H,A.

rgNegt:
  rst $18        ; emitted
  DB 6,$AF,$95,$6F,$9F,$94,$67
  ret            ; done

; Emit JP with condition opcode A to
; the ILLEGAL QUANTITY hook.

rgHook:
  ld de,(NOUTERR)   ; its address
  jp emitW       ; after the opcode

; DE = the cell of the scalar recorded
; at A, bound now that the form is
; admitted. Main registers change.

rgCell:
  call rgRec     ; its record
  inc hl         ; its word
  ld a,(hl)      ; the low byte
  inc hl         ; the high
  ld h,(hl)      ; HL = its name
  ld l,a         ; the name's source
  call nameKey   ; DE, A its kind
  jp vCell       ; DE = the cell

; Z when step A's descriptor is never
; negative and fits 8 bits. A and HL
; change.

rgUByte:
  call rgFct     ; its descriptor
  ld a,(hl)      ; its low byte
  and $7F        ; width and sign
  cp 9           ; 9 or more?
  ccf            ; carry if not
  sbc a,a        ; 00h if to 8 bits
  ret            ; Z: a byte

; Add DE to HL modulo 2^16: nothing for
; 0, LD A,H, ADD A,n, LD H,A for a
; multiple of 256, INC HL or DEC HL to
; three times, else LD DE,n, ADD HL,DE.
; Main registers but DE change.

rgAddTo:
  ld a,d         ; the high byte
  or e           ; zero?
  ret z          ; zero
  ld a,e         ; the low byte
  or a           ; zero?
  jr nz,.at2     ; no
  rst $18        ; emitted
  DB 2,$7C,$C6   ; LD A,H: ADD A,n
  ld a,d         ; the high byte
  rst $08        ; emitted
  ld a,$67       ; LD H,A
  rst $08        ; emitted
  ret            ; done

.at2:
  ld hl,3        ; three
  add hl,de      ; -3 to 3 is 0 to 6
  ld a,h         ; the high byte
  or a           ; zero?
  jr nz,.atw     ; no
  ld a,l         ; the low byte
  cp 7           ; -3 to 3?
  jr nc,.atw     ; no
  sub 3          ; the constant
  jr c,.atd      ; negative
  ld b,a         ; times
  ld hl,TbIncHL  ; INC HL
  jr rgRepT      ; emitted

.atd:
  neg            ; times
  ld b,a         ; times
  ld hl,TbDecHL  ; DEC HL
  jr rgRepT      ; emitted

.atw:
  ld a,$11       ; LD DE,n
  call emitW     ; emitted
  ld a,$19       ; ADD HL,DE
  rst $08        ; emitted
  ret            ; done

; Emit the sequence at HL, a count and
; its bytes, B times. Main registers
; change.

rgRepT:
  inc b          ; test B
  dec b          ; zero?
  ret z          ; nothing

.rtlp:
  push bc        ; the count
  push hl        ; the sequence
  ld b,(hl)      ; its length
  inc hl         ; its bytes
  call emitHb    ; emitted
  pop hl         ; the sequence
  pop bc         ; the count
  djnz .rtlp     ; B times
  ret            ; done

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
  push bc        ; kept
  ld b,a         ; the power
  ld a,1         ; one
  inc b          ; plus one

.p2lp:
  dec b          ; one less
  jr z,.p2x      ; done
  add a,a        ; doubled
  jr .p2lp       ; and on

.p2x:
  pop bc         ; back
  ret            ; A = 2^A

; HL times DE modulo 2^16: negate for a
; negative DE, then for 2^k, k ADD
; HL,HL, LD H,L and LD L,0 for 8 of
; them; else LD D,H, LD E,L and an ADD
; HL,HL for each bit after the top, with
; ADD HL,DE for each one bit. Main
; registers change.

rgMulBy:
  bit 7,d        ; negative?
  jr z,.mb1      ; no
  call rgNegt    ; negated
  call rgNegW    ; its size
  ld b,15        ; 2^15
  jr c,.mbp      ; 8000h is 2^15

.mb1:
  call rgLog2    ; B = k
  jr c,.mbsa     ; not a power

.mbp:
  ld a,b         ; k
  cp 8           ; 8 or more?
  jr c,.mbs      ; no
  rst $18        ; a byte up
  DB 3,$65,$2E,0    ; LD H,L: LD L,0
  ld a,b         ; k
  sub 8          ; the shifts left
  ld b,a         ; less 8

.mbs:
  ld hl,TbAddHL  ; ADD HL,HL
  jp rgRepT      ; k times

.mbsa:
  rst $18        ; emitted
  DB 2,$54,$5D   ; LD D,H: LD E,L
  ld b,16        ; bits

.mbt:
  dec b          ; one fewer
  sla e          ; shift DE
  rl d           ; past the top bit
  jr nc,.mbt     ; until the top

.mbl:
  inc b          ; bits left
  dec b          ; zero?
  ret z          ; done
  ld a,$29       ; ADD HL,HL
  rst $08        ; emitted
  sla e          ; the next bit
  rl d           ; the next bit
  jr nc,.mbn     ; clear
  ld a,$19       ; ADD HL,DE
  rst $08        ; emitted

.mbn:
  dec b          ; one fewer
  jr .mbl        ; and on
