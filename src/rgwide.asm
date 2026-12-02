; Range analysis, continued: the wide
; region. A narrowed value that no one
; step can check is computed exactly in
; 24 bits, C:HL, and checked once: the
; sign of H extended must equal C.
; Modulo 2^24, + - * and negation are
; exact for a value inside 24 signed
; bits, whatever the steps between.
; Descriptor bit 14 marks a step that
; works in C:HL, bit 13 a value that
; fits and is widened for one, and bit
; 12 the 24-bit check.

; Admit step A as a wide region's
; root: within 24 signed bits, its
; steps marked by rgWdMk. Carry when it
; cannot be. Main registers change.

rgWide:
  push af        ; the step
  call rgFct     ; its descriptor
  ld a,(hl)      ; its low byte
  and $7F        ; width and sign
  cp 24          ; 24 bits unsigned?
  pop bc         ; B = the step
  scf            ; past 24 signed
  ret z          ; bits
  ld a,b         ; the step

; Mark step A wide and see to its
; operands. Only + - negation and *
; by 2^k or -2^k, k to 14, run wide.
; Carry when another would have to.
; Main registers change.

rgWdMk:
  ld c,a         ; the step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  set 6,(hl)     ; wide
  ld a,c         ; the step
  call rgOp      ; its operation
  cp RG_NEG      ; negation?
  jr z,.wkone    ; one operand
  cp RG_MUL      ; *?
  jr z,.wkmul
  cp RG_ADD      ; +?
  jr z,.wkbin
  cp RG_SUB      ; -?
  scf            ; nothing else
  ret nz         ; runs wide

; A load or literal right operand goes
; to A:DE at the step itself.

.wkbin:
  push bc        ; the step
  ld a,c         ; the step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_NEG      ; carry: a leaf
  ccf            ; no carry: a leaf
  jr nc,.wkl     ; a leaf: left
  ld a,c         ; the step
  dec a          ; the right
  call rgWdOp    ; seen to

.wkl:
  pop bc         ; the step
  ret c          ; cannot be wide
  ld a,c         ; the step
  dec a          ; the right
  call rgStA     ; its start
  dec a          ; the left's end
  jr rgWdOp      ; seen to

.wkmul:
  ld a,c         ; the step
  dec a          ; the constant
  call rgValA    ; DE = it
  ld a,d         ; its sign
  or a           ; carry clear
  call m,rgNegW  ; its size
  call nc,rgLog2    ; a power?
  ret c          ; not to 2^14
  ld a,c         ; the step
  sub 2          ; the left
  jr rgWdOp      ; seen to

.wkone:
  ld a,c         ; the step
  dec a          ; the operand

; Operand A of a wide step: wide too
; when it may not fit, else widened.
; Carry as rgWdMk. Main registers
; change.

rgWdOp:
  ld c,a         ; the operand
  call rgFits    ; may it not fit?
  ld a,c         ; the operand
  jr c,rgWdMk    ; then wide too
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  set 5,(hl)     ; widened
  or a           ; no carry
  ret            ; done

; Emit wide step RGI, operation A.
; + and - take their right operand in
; A:DE: a literal as LD DE,n and LD
; A,n, a load as LD DE,(cell), LD A,D,
; RLA, SBC A,A, and a computed one as
; EX DE,HL, LD A,C, POP BC, POP HL. Then
; ADD HL,DE, ADC A,C, LD C,A for +, and
; AND A, SBC HL,DE, LD E,A, LD A,C, SBC
; A,E, LD C,A for -. Main registers
; change.

rgEmWd:
  cp RG_NEG      ; negation?
  jp z,rgNeg24   ; in 24 bits
  cp RG_MUL      ; *?
  jr z,.ewmul
  ld (RGOPER),a  ; + or -
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr z,.ewc
  cp RG_LOAD     ; a load?
  jr z,.ewl
  rst $18        ; computed
  DB 4,$EB,$79,$C1,$E1
  jr .ewop       ; the operation

.ewl:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgCell    ; DE = its cell
  ld a,$ED       ; the prefix
  rst $08        ; emitted
  ld a,$5B       ; LD DE,(cell)
  call emitW     ; emitted
  rst $18        ; its sign
  DB 3,$7A,$17,$9F  ; LD A,D: RLA
  jr .ewop       ; the operation

.ewc:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = the literal
  ld a,$11       ; LD DE,n
  call emitW     ; emitted
  ld a,$3E       ; LD A,n
  rst $08        ; emitted
  ld a,d         ; its sign
  rla            ; into carry
  sbc a,a        ; 00h or FFh
  rst $08        ; emitted

.ewop:
  ld a,(RGOPER)  ; the operation
  cp RG_SUB      ; -?
  jr z,.ews      ; yes
  rst $18        ; +
  DB 3,$19,$89,$4F
  ret            ; done

.ews:
  rst $18        ; -
  DB 7,$A7,$ED,$52,$5F,$79,$9B,$4F
  ret            ; done

; * by 2^k or -2^k: LD C,H, LD H,L and
; LD L,0 for 8 of the shifts, then
; ADD HL,HL and RL C for each other,
; and negation for -2^k.

.ewmul:
  ld a,(RGI)     ; this step
  dec a          ; the constant
  call rgValA    ; DE = it
  push de        ; its sign
  ld a,d         ; its sign
  or a           ; negative?
  call m,rgNegW  ; its size
  call rgLog2    ; B = k
  ld a,b         ; k
  cp 8           ; 8 or more?
  jr c,.ewm1     ; no
  sub 8          ; the rest
  ld b,a         ; of them
  rst $18        ; a byte up
  DB 4,$4C,$65,$2E,0

.ewm1:
  ld hl,TbAddRl  ; ADD HL,HL: RL C
  call rgRepT    ; k times
  pop de         ; the constant
  bit 7,d        ; negative?
  ret z          ; no

; Emit the negation of C:HL: XOR A,
; SUB L, LD L,A, LD A,0, SBC A,H, LD
; H,A, LD A,0, SBC A,C, LD C,A.

rgNeg24:
  rst $18        ; emitted
  DB 11,$AF,$95,$6F,$3E,0,$9C
  DB $67,$3E,0,$99,$4F
  ret            ; done

TbAddRl:  DB    3,$29,$CB,$11

; After step RGI: LD A,H, RLA, SBC A,A
; and then LD C,A to widen it, or CP C
; and JP NZ to the hook to check it.
; Main registers change.

rgPost:
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  ld a,(hl)      ; its marks
  and $30        ; widened or checked?
  ret z          ; neither
  ld b,a         ; kept
  rst $18        ; H's sign
  DB 3,$7C,$17,$9F
  bit 5,b        ; widened?
  ld a,$4F       ; LD C,A
  jr nz,.pow     ; widened
  ld a,$B9       ; CP C
  rst $08        ; emitted
  ld a,$C2       ; JP NZ,hook
  jp rgHook      ; to the hook

.pow:
  rst $08        ; LD C,A
  ret            ; done

; PUSH BC after PUSH HL when the value
; there, from step RGI - 1, is in C:HL:
; wide and unchecked, or widened. Main
; registers change.

rgPushC:
  ld a,(RGI)     ; this step
  dec a          ; the value before
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  ld a,(hl)      ; its marks
  and $70        ; wide marks
  cp $40         ; wide, unchecked?
  jr z,.pcb      ; in C:HL
  and $20        ; widened?
  ret z          ; in HL alone

.pcb:
  ld a,$C5       ; PUSH BC
  rst $08        ; emitted
  ret            ; done
