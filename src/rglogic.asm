; Range analysis, continued: relations,
; NOT, AND, OR and XOR, and an IF's
; condition. A truth value, -1 or 0,
; lives in A as FFh or 00h while
; relations and logic combine it: PUSH
; AF and POP DE bring the left one to
; D. A condition jumps to the IF's
; false branch: its relation on the
; flags, an AND of two truths one test
; at a time. Descriptor bit 11 marks a
; step whose truth is in A, and bit 10
; one in the condition's jump mode.

; Fill RGPAR with each step's parent,
; from a stack of steps on the CPU
; stack, which RGT saves. Main
; registers change.

rgParent:
  ld (RGT),sp    ; the stack
  ld c,0         ; the step

.prlp:
  ld a,(RGCOUNT)    ; the count
  cp c           ; all done?
  jr z,.prx      ; done
  ld a,c         ; this step
  call rgOp      ; its operation
  cp RG_NEG      ; a value?
  jr c,.prv      ; yes
  cp RG_ADD      ; unary?
  jr c,.pru      ; one operand
  cp RG_ELEM     ; an element?
  jr z,.pru      ; one operand
  pop de         ; E = the right
  call .prset    ; its parent

.pru:
  pop de         ; the operand
  call .prset    ; its parent

.prv:
  push bc        ; C on the stack
  inc c          ; the next
  jr .prlp       ; and on

.prx:
  ld sp,(RGT)    ; the stack back
  ret

.prset:
  ld a,e         ; the operand
  ld hl,RGPAR    ; its parent's
  call rgIdx     ; place
  ld (hl),c      ; this step
  ret

; NZ when step A's parent takes it as
; a truth in A: bit 11, but not a
; relation, whose operands are words.
; BC and DE survive; A and HL change.

rgTakA:
  ld hl,RGPAR    ; the parents
  call rgIdx     ; step A's
  ld a,(hl)      ; its parent
  push af        ; kept
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 3,(hl)     ; a truth in A?
  jr z,.tkx      ; no: Z
  pop af         ; the parent
  call rgOp      ; its operation
  cp RG_REL      ; Z for a relation
  jr z,.tkz
  or a           ; else NZ
  ret

.tkx:
  pop af         ; drop it
  cp a           ; Z
  ret

.tkz:
  cp a           ; Z
  ret

; Mark the truths in A and the jumps.
; A relation, NOT, AND, OR or XOR whose
; value is -1 to 0 has bit 11. An IF's
; condition is in jump mode, bit 10,
; and an AND in jump mode passes it to
; two such operands when the right one
; has no check that a jump could skip;
; that AND emits nothing. A relation in
; jump mode jumps instead. Neither
; keeps bit 11. Main registers change.

rgMark:
  ld c,0         ; the step

.mklp:
  ld a,(RGCOUNT)    ; the count
  cp c           ; all done?
  jr z,.mkj      ; then the jumps
  ld a,c         ; this step
  call rgTop     ; a truth operation?
  jr nz,.mknx    ; no
  ld a,c         ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  set 3,(hl)     ; truth in A

.mknx:
  inc c          ; the next
  jr .mklp       ; and on

.mkj:
  ld a,(RGCOND)  ; a condition?
  or a           ; else no jumps
  ret z
  dec c          ; the condition
  ld a,c         ; its step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  set 2,(hl)     ; jump mode
  inc c          ; from the top

.mkdn:
  dec c          ; the step below
  ld a,c         ; this step
  cp $FF         ; all done?
  ret z          ; done
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 2,(hl)     ; jump mode?
  jr z,.mkdn     ; no
  ld a,c         ; this step
  call rgOp      ; its operation
  cp RG_REL      ; a relation?
  jr z,.mkrel    ; jumps itself
  cp RG_AND      ; AND?
  jr nz,.mkdn    ; no
  ld a,c         ; this step
  dec a          ; the right
  call rgTop     ; a truth operation?
  jr nz,.mkdn    ; no
  ld a,c         ; this step
  dec a          ; the right
  call rgStA     ; its start
  ld b,a         ; kept
  dec a          ; the left
  call rgTop     ; a truth operation?
  jr nz,.mkdn    ; no
  call .mkchk    ; a check on the right?
  jr nz,.mkdn    ; then no
  ld a,b         ; the right's start
  dec a          ; the left
  call .mkjs     ; jump mode
  ld a,c         ; this step
  dec a          ; the right
  call .mkjs     ; jump mode

.mkrel:
  ld a,c         ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  res 3,(hl)     ; no truth in A
  jr .mkdn       ; and on

.mkjs:
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  set 2,(hl)     ; jump mode
  ret

; NZ when a step from B to C - 1, the
; right operand, can fail: it checks
; for ILLEGAL QUANTITY, bit 15 or bit
; 12, or it is an element, whose
; subscript AR_ONE checks. B and C
; survive.

.mkchk:
  ld a,b         ; its first step

.mkcl:
  cp c           ; past it?
  jr z,.mkc0     ; none checks
  push af        ; kept
  call rgOp      ; its operation
  cp RG_ELEM     ; an element?
  jr z,.mkel     ; yes
  cp RG_E2       ; of two?
  jr nz,.mknf    ; no

.mkel:
  pop de         ; drop the step
  or a           ; NZ: it can fail
  ret

.mknf:
  pop af         ; the step
  push af        ; kept
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  ld a,(hl)      ; its marks
  and $90        ; checked?
  pop de         ; D = the step
  ret nz         ; checked
  ld a,d         ; the step
  inc a          ; the next
  jr .mkcl

.mkc0:
  xor a          ; Z: none
  ret

; Carry when step A is a relation of a
; value that may not fit a word. Main
; registers change.

rgRelW:
  ld c,a         ; the step
  call rgOp      ; its operation
  cp RG_REL      ; a relation?
  jr z,.rwr      ; yes
  or a           ; no carry
  ret

.rwr:
  ld a,c         ; the step
  dec a          ; the right
  push af        ; kept
  call rgFits    ; may it not fit?
  pop bc         ; B = the right
  ret c          ; then refused
  ld a,b         ; the right
  call rgStA     ; its start
  dec a          ; the left
  jp rgFits      ; carry if not

; Z when step A is a relation, NOT,
; AND, OR or XOR whose value is -1 to
; 0. BC and DE survive; A and HL
; change.

rgTop:
  push af        ; the step
  call rgOp      ; its operation
  cp RG_NOT      ; NOT?
  jr z,.tpt      ; a truth operation
  cp RG_REL      ; REL to XOR?
  jr c,.tpn      ; below
  cp RG_XOR+1    ; past XOR?
  jr nc,.tpn     ; above

.tpt:
  pop af         ; the step
  call rgFct     ; its descriptor
  ld a,(hl)      ; its low byte
  and $7F        ; width and sign
  cp $41         ; one signed bit?
  ret            ; Z: -1 to 0

.tpn:
  pop af         ; drop it
  or 1           ; NZ
  ret

; Nothing when the value before step
; RGI is in jump mode, which leaves no
; value; PUSH AF when it is a truth in
; A for its parent; else PUSH HL, and
; PUSH BC for a wide one. Main
; registers change.

rgPush:
  ld a,(RGI)     ; this step
  dec a          ; the value before

; The same for the value at step A.

rgPushA:
  push af        ; the step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 2,(hl)     ; jump mode?
  pop bc         ; B = the step
  ret nz         ; then it left nothing
  push bc        ; the step
  ld a,b         ; the step
  call rgTakA    ; its parent takes A?
  pop bc         ; B = the step
  ld a,$F5       ; PUSH AF
  jr nz,.pha     ; yes
  ld a,$E5       ; PUSH HL
  push bc        ; the step
  rst $08        ; emitted
  pop af         ; A = the step
  jp rgPushC     ; and BC if wide

.pha:
  rst $08        ; PUSH AF
  ret

; Emit relation, NOT, AND, OR, XOR, an
; element, MOD or / rounded down, step
; RGI, operation A. Main registers
; change.

rgEmLg:
  cp RG_ELEM     ; an element?
  jp z,rgEmEl
  cp RG_E2       ; of two?
  jp z,rgEmE2
  cp RG_MOD      ; MOD?
  jp z,rgEmMod
  cp RG_IFDV     ; / rounded down?
  ld de,I6_DIV   ; I16DIV
  jp z,rgEmRt
  cp RG_REL      ; a relation?
  jp z,.elrel
  cp RG_NOT      ; NOT?
  jr nz,.ellog
  call rgMrk     ; its marks
  bit 3,a        ; a truth in A?
  ld a,$2F       ; CPL
  jr nz,.elnt1   ; just CPL
  rst $18        ; a word's bits
  DB 6,$7C,$2F,$67,$7D,$2F,$6F
  ret

.elnt1:
  rst $08        ; CPL
  ret

; AND, OR or XOR: nothing in jump mode
; with its left in jump mode. A truth
; in A takes the right one in A: a
; literal as LD A,FFh or XOR A, a load
; as LD HL,(cell) and LD A,L between
; PUSH AF and POP DE, a computed one
; with POP DE; then AND D, OR D or XOR
; D. A word goes byte by byte.

.ellog:
  sub RG_AND     ; 0 AND, 1 OR, 2 XOR
  ld (RGOPER),a  ; kept
  call rgMrk     ; its marks
  bit 3,a        ; a truth in A?
  jr nz,.ela     ; yes
  bit 2,a        ; jump mode?
  jr z,.elw      ; no
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgStA     ; its start
  dec a          ; the left
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 2,(hl)     ; the left jumps?
  ret nz         ; then nothing here

; Byte by byte: LD A,H, op, LD H,A, LD
; A,L, op, LD L,A, with an immediate
; for a literal, else with D and E.

.elw:
  call .elrt     ; the right's operation
  cp RG_CONST    ; a literal?
  jr nz,.elw2    ; no
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = it
  ld hl,LgImm    ; the immediates
  call .elop     ; A = this one's
  ld b,a         ; kept
  ld a,$7C       ; LD A,H
  rst $08
  ld a,b         ; op n
  rst $08
  ld a,d         ; the high byte
  rst $08
  rst $18        ; LD H,A: LD A,L
  DB 2,$67,$7D
  ld a,b         ; op n
  rst $08
  ld a,e         ; the low byte
  rst $08
  ld a,$6F       ; LD L,A
  rst $08
  ret

.elw2:
  call .elde     ; DE = the right
  ld a,$7C       ; LD A,H
  rst $08
  ld hl,LgD      ; op D
  call .elop     ; A = this one's
  rst $08
  rst $18        ; LD H,A: LD A,L
  DB 2,$67,$7D
  ld hl,LgE      ; op E
  call .elop     ; A = this one's
  rst $08
  ld a,$6F       ; LD L,A
  rst $08
  ret

.ela:
  call .elrt     ; the right's operation
  cp RG_CONST    ; a literal?
  jr z,.elac     ; yes
  cp RG_LOAD     ; a load?
  jr z,.elal     ; yes
  ld a,$D1       ; POP DE
  rst $08
  jr .elad       ; then op D

.elac:
  ld a,$F5       ; PUSH AF
  rst $08
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = it
  ld a,d         ; zero?
  or e
  ld a,175       ; XOR A, AFh
  jr z,.elac1    ; zero
  rst $18        ; LD A,FFh
  DB 2,$3E,$FF
  jr .elpd       ; then POP DE

.elac1:
  rst $08        ; XOR A
  jr .elpd       ; then POP DE

.elal:
  ld a,$F5       ; PUSH AF
  rst $08
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgCell    ; DE = its cell
  ld a,$2A       ; LD HL,(cell)
  call emitW     ; emitted
  ld a,$7D       ; LD A,L
  rst $08

.elpd:
  ld a,$D1       ; POP DE
  rst $08

.elad:
  ld hl,LgD      ; op D
  call .elop     ; A = this one's
  rst $08
  ret

; A = the right operand's operation.

.elrt:
  ld a,(RGI)     ; this step
  dec a          ; the right
  jp rgOp        ; its operation

; A = byte RGOPER of the table at HL.

.elop:
  ld a,(RGOPER)  ; 0, 1 or 2
  jp rgIdxA      ; its byte

; The right operand into DE: LD
; DE,(cell) for a load, LD DE,n for a
; literal, else POP DE, and EX DE,HL
; when A is not zero. Main registers
; change.

.elde:
  ld c,0         ; no EX DE,HL

.elde2:
  jp rgDeR       ; the right into DE

; A relation: the left in HL, the right
; in DE, swapped for > and <=. = and
; <> are OR A, SBC HL,DE, then in jump
; mode JP NZ or JP Z to the false
; branch, else LD A,H, OR L, SUB 1,
; SBC A,A, with CPL for <>. An order
; turns both sign bits, LD A,H, XOR
; 80h, LD H,A and the same for D, a
; literal's at compile time, then OR
; A, SBC HL,DE: carry is less. Jump
; mode is JP NC or JP C, else SBC A,A,
; with CPL for >= and <=.

.elrel:
  ld a,(RGI)     ; this step
  call rgRec     ; its record
  inc hl         ; its mask
  ld a,(hl)      ; 1 to 6
  ld (RGOPER),a  ; kept
  cp 2           ; = or <>?
  jr z,.elnk     ; no sign to turn
  cp 5
  jr z,.elnk
  call .elrt     ; the right
  cp RG_CONST    ; a literal?
  jr nz,.elnk    ; no

; An order with a literal: LD DE with
; its sign bit turned already, then
; for < and >= the left's sign, LD
; A,H, XOR 80h, LD H,A; for > and <=,
; EX DE,HL and the left's in D. Then OR
; A, SBC HL,DE.

  ld a,(RGI)     ; this step
  dec a          ; the literal
  call rgValA    ; DE = it
  ld a,d         ; its sign bit
  xor $80        ; turned
  ld d,a
  ld a,$11       ; LD DE,n
  call emitW     ; emitted
  ld a,(RGOPER)  ; the mask
  cp 1           ; > or <=?
  jr z,.elks
  cp 6
  jr z,.elks
  rst $18        ; the left's sign
  DB 7,$7C,$EE,$80,$67,$B7,$ED,$52
  jr .elord      ; then the jump

.elks:
  rst $18        ; swapped, D's sign
  DB 8,$EB,$7A,$EE,$80,$57,$B7,$ED,$52
  jr .elord      ; then the jump

.elnk:
  ld a,(RGOPER)  ; the mask
  cp 1           ; > or <= swap
  jr z,.elsw
  cp 6
  jr z,.elsw
  ld c,1         ; EX DE,HL after POP
  call .elde2    ; DE = the right
  jr .elcmp

.elsw:
  ld c,0         ; no EX after POP
  call .elde2    ; DE = the right
  call .elrt     ; a leaf on the right?
  cp RG_NEG      ; carry: a leaf
  jr nc,.elcmp   ; no
  ld a,$EB       ; EX DE,HL
  rst $08        ; swapped

.elcmp:
  ld a,(RGOPER)  ; the mask
  cp 2           ; =?
  jr z,.eleq
  cp 5           ; <>?
  jr z,.eleq
  rst $18        ; turn both signs
  DB 11,$7C,$EE,$80,$67,$7A,$EE,$80
  DB $57,$B7,$ED,$52

.elord:
  call rgMrk     ; its marks
  bit 2,a        ; jump mode?
  ld a,(RGOPER)  ; the mask
  jr z,.elsbc    ; no
  cp 4           ; < or >?
  ld b,$D2       ; JP NC
  jr z,.eljp
  cp 1
  jr z,.eljp
  ld b,$DA       ; JP C

.eljp:
  ld a,b         ; the jump
  ld de,(RGF)    ; the false branch
  jp emitW       ; emitted

.elsbc:
  ld b,a         ; the mask
  ld a,$9F       ; SBC A,A
  rst $08
  ld a,b         ; the mask
  cp 4           ; < or >: as it is
  ret z
  cp 1
  ret z
  ld a,$2F       ; CPL
  rst $08
  ret

.eleq:
  rst $18        ; OR A: SBC HL,DE
  DB 3,$B7,$ED,$52
  call rgMrk     ; its marks
  bit 2,a        ; jump mode?
  ld a,(RGOPER)  ; the mask
  jr z,.eleqa    ; no
  cp 2           ; =?
  ld b,$C2       ; JP NZ
  jr z,.eljp
  ld b,$CA       ; JP Z
  jr .eljp

.eleqa:
  rst $18        ; LD A,H: OR L: SUB 1
  DB 5,$7C,$B5,$D6,1,$9F
  ld a,(RGOPER)  ; the mask
  cp 5           ; <>?
  ret nz
  ld a,$2F       ; CPL
  rst $08
  ret

LgImm:    DB    $E6,$F6,$EE
LgD:      DB    $A2,$B2,$AA
LgE:      DB    $A3,$B3,$AB

; Emit element step RGI: the subscript
; in DE, LD HL,cell and CALL AR_ONE,
; which checks it and returns the
; element's address, then LD A,(HL),
; INC HL, LD H,(HL), LD L,A. A literal
; or load subscript, which no value
; start emitted, is LD DE,n or LD
; DE,(cell), after the PUSH for any
; value before it; a computed one is
; EX DE,HL. Main registers change.

rgEmEl:
  ld a,(RGI)     ; this step
  dec a          ; its subscript
  call rgOp      ; its operation
  cp RG_NEG      ; a leaf?
  jr nc,.eecp    ; no: computed
  ld a,(RGLIVE)  ; a value before?
  or a
  jr z,.eel1     ; no
  ld a,(RGI)     ; this step
  sub 2          ; the value before
  call rgPushA   ; kept

.eel1:
  ld a,1         ; a value now
  ld (RGLIVE),a  ; in HL
  ld a,(RGI)     ; this step
  dec a          ; its subscript
  call rgOp      ; its operation
  cp RG_LOAD     ; a load?
  jr z,.eeld     ; yes
  ld a,(RGI)     ; this step
  dec a          ; its subscript
  call rgValA    ; DE = the literal
  ld a,$11       ; LD DE,n
  call emitW     ; emitted
  jr .eecl       ; then the call

.eeld:
  ld a,(RGI)     ; this step
  dec a          ; its subscript
  call rgCell    ; DE = its cell
  ld a,$ED       ; the prefix
  rst $08
  ld a,$5B       ; LD DE,(cell)
  call emitW     ; emitted
  jr .eecl       ; then the call

.eecp:
  ld a,$EB       ; EX DE,HL
  rst $08

.eecl:
  ld a,(RGI)     ; this step
  call rgValA    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW     ; emitted
  ld hl,(NOUTARR)   ; the array module
  ld de,AR_ONE   ; its entry
  call callRel   ; CALL AR_ONE
  rst $18        ; the element's value
  DB 4,$7E,$23,$66,$6F
  ret

; Emit element step RGI of two
; subscripts: the first in HL, the
; second in DE, as rgDeR leaves them,
; then LD B,D, LD C,E, EX DE,HL, LD
; HL,cell and CALL AR_TWO, which checks
; them and returns the element's
; address. Then its value, LD A,(HL),
; INC HL, LD H,(HL), LD L,A, unless the
; step is the root and RGADR is set,
; when the address is the value: an
; assignment's target. Main registers
; change.

rgEmE2:
  ld c,1         ; EX after POP
  call rgDeR     ; HL first, DE second
  rst $18        ; BC = the second,
  DB 3,$42,$4B,$EB  ; DE = the first
  ld a,(RGI)     ; this step
  call rgValA    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW     ; emitted
  ld hl,(NOUTARR)   ; the array module
  ld de,AR_TWO   ; its entry
  call callRel   ; CALL AR_TWO
  ld a,(RGADR)   ; a target's address?
  or a
  jr z,.e2val    ; no: its value
  ld a,(RGCOUNT)    ; the root?
  dec a
  ld hl,RGI
  cp (hl)
  ret z          ; the address

.e2val:
  rst $18        ; the element's value
  DB 4,$7E,$23,$66,$6F
  ret

; The right operand of step RGI into
; DE: LD DE,(cell) for a load, LD DE,n
; for a literal, else POP DE, and EX
; DE,HL when C is not zero. Main
; registers change.

rgDeR:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_LOAD     ; a load?
  jr z,.dldl
  cp RG_CONST    ; a literal?
  jr z,.dldc
  ld a,$D1       ; POP DE
  rst $08
  ld a,c         ; EX DE,HL too?
  or a
  ret z          ; no
  ld a,$EB       ; EX DE,HL
  rst $08
  ret

.dldl:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgCell    ; DE = its cell
  ld a,$ED       ; the prefix
  rst $08
  ld a,$5B       ; LD DE,(cell)
  jp emitW

.dldc:
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgValA    ; DE = it
  ld a,$11       ; LD DE,n
  jp emitW

; \, MOD or / of step RGI by the
; runtime's routine at offset DE: the
; right one into DE, then LD A,D, OR E
; and JP Z to the DIVISION BY ZERO hook
; unless it is a literal, then CALL the
; routine, which traps a quotient of
; 32768 itself. Main registers change.

rgEmRt:
  push de        ; the routine
  call intHooks  ; the conversions
  ld c,1         ; EX after POP
  call rgDeR     ; DE = the divisor
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr z,.rtc      ; no zero test
  ld a,1         ; brings the hook
  ld (MODIDIV),a
  rst $18        ; LD A,D: OR E
  DB 2,$7A,$B3
  ld a,$CA       ; JP Z,hook
  ld de,(NOUTDIV)   ; the hook
  call emitW     ; emitted

.rtc:
  pop de         ; the routine
  jp i16Call     ; CALL it

; MOD of step RGI: by 2^k inline, by
; anything else I16MOD. MOD 1 is LD
; HL,0. A dividend never negative takes
; the bits under 2^k, LD A,L, AND m and
; LD L,A then LD H,0, or LD A,H, AND m
; and LD H,A. Else the result keeps the
; dividend's sign: when it is negative
; and the bits under 2^k are not zero,
; the bits above are set. Main
; registers change.

rgEmMod:
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgOp      ; its operation
  cp RG_CONST    ; a literal?
  jr nz,.mprt    ; no
  ld a,(RGI)     ; this step
  dec a          ; the divisor
  call rgValA    ; DE = it
  call rgLog2    ; a power of two?
  jr nc,.mpw     ; yes

.mprt:
  ld de,I6_MOD   ; I16MOD
  jp rgEmRt

.mpw:
  dec de         ; the mask
  ld a,d         ; zero?
  or e
  jr nz,.mpm     ; no
  ld a,$21       ; MOD 1: LD HL,0
  jp emitW

.mpm:
  ld a,(RGI)     ; this step
  sub 2          ; the dividend
  call rgFct     ; its descriptor
  bit 6,(hl)     ; may be negative?
  jr nz,.mps     ; yes
  ld a,d         ; past a byte?
  or a
  jr nz,.mpuh    ; yes
  ld a,e         ; 8 bits?
  inc a
  jr z,.mpu8     ; L as it is
  call .mpand    ; LD A,L: AND m
  ld a,$6F       ; LD L,A
  rst $08

.mpu8:
  rst $18        ; LD H,0
  DB 2,$26,0
  ret

.mpuh:
  ld a,$7C       ; LD A,H
  rst $08
  ld a,$E6       ; AND m high
  rst $08
  ld a,d
  rst $08
  ld a,$67       ; LD H,A
  rst $08
  ret

; LD A,L, AND m, with E the mask.

.mpand:
  ld a,$7D       ; LD A,L
  rst $08
  ld a,$E6       ; AND m
  rst $08
  ld a,e
  rst $08
  ret

.mps:
  ld a,d         ; past a byte?
  or a
  jr nz,.mpsh    ; yes
  ld a,e         ; 8 bits?
  inc a
  jr z,.mps8
  call .mpand    ; LD A,L: AND m
  rst $18        ; LD L,A: BIT 7,H
  DB 9,$6F,$CB,$7C,$26,0,$28,7,$B7,$28
  rst $18        ; JR Z: OR not m
  DB 2,4,$F6
  ld a,e         ; not m
  cpl
  rst $08
  rst $18        ; LD L,A: DEC H
  DB 2,$6F,$25
  ret

; MOD 256: BIT 7,H, LD H,0, JR Z, LD
; A,L, OR A, JR Z, DEC H.

.mps8:
  rst $18
  DB 10,$CB,$7C,$26,0,$28,5,$7D,$B7
  DB $28,1
  ld a,$25       ; DEC H
  rst $08
  ret

; Past a byte: LD A,H, AND m, BIT 7,H,
; LD H,A, JR Z, OR L, JR Z, LD A,H, OR
; not m, LD H,A.

.mpsh:
  ld a,$7C       ; LD A,H
  rst $08
  ld a,$E6       ; AND m high
  rst $08
  ld a,d
  rst $08
  rst $18        ; BIT 7,H: LD H,A
  DB 9,$CB,$7C,$67,$28,7,$B5,$28,4,$7C
  ld a,$F6       ; OR not m high
  rst $08
  ld a,d
  cpl
  rst $08
  ld a,$67       ; LD H,A
  rst $08
  ret

; A = the marks of step RGI, its
; descriptor's high byte. HL changes.

rgMrk:
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  ld a,(hl)      ; its marks
  ret

; A = the byte at HL + A. HL changes.

rgIdxA:
  call rgIdx     ; HL += A
  ld a,(hl)      ; its byte
  ret

; After step RGI, for truths and jumps.
; In jump mode, a relation has jumped
; and an AND passing it on does
; nothing; a truth in A is tested, OR
; A unless AND, OR or XOR has set Z,
; and any other value is tested as a
; word, LD A,H and OR L, or for a truth
; LD A,L and OR A; then JP Z to the
; false branch. A truth in A whose
; parent does not take one becomes a
; word, LD L,A and LD H,A. A value
; whose parent takes a truth in A, but
; a literal or load it takes itself,
; goes to A, LD A,L. Main registers
; change.

rgPostL:
  ld a,(RGI)     ; this step
  call rgOp      ; its operation
  cp RG_NEG      ; a leaf?
  jr nc,.plop    ; no
  ld a,(RGI)     ; this step
  inc a          ; the next
  call rgOp      ; its operation
  cp RG_ADD      ; a binary step's
  ret nc         ; right one: nothing

.plop:
  call rgMrk     ; its marks
  ld c,a         ; kept
  bit 2,c        ; jump mode?
  jr z,.plnj     ; no
  ld a,(RGI)     ; this step
  call rgOp      ; its operation
  cp RG_REL      ; jumped already
  ret z
  ld b,a         ; the operation
  bit 3,c        ; a truth in A?
  jr z,.plw      ; no
  sub RG_AND     ; AND, OR or XOR
  cp 3           ; set Z?
  jr c,.pljz     ; yes
  ld a,$B7       ; OR A
  rst $08
  jr .pljz

.plw:
  ld a,b         ; the operation
  cp RG_AND      ; an AND
  jr nz,.plw2
  ld a,(RGI)     ; this step
  dec a          ; the right
  call rgStA     ; its start
  dec a          ; the left
  call rgFct     ; its descriptor
  inc hl         ; the high byte
  bit 2,(hl)     ; passing jumps on?
  ret nz         ; then nothing

.plw2:
  ld a,(RGI)     ; this step
  call rgFct     ; its descriptor
  ld a,(hl)      ; its low byte
  and $7F        ; a truth?
  cp $41
  jr nz,.plhl    ; no
  rst $18        ; LD A,L: OR A
  DB 2,$7D,$B7
  jr .pljz

.plhl:
  rst $18        ; LD A,H: OR L
  DB 2,$7C,$B5

.pljz:
  ld a,$CA       ; JP Z
  ld de,(RGF)    ; the false branch
  jp emitW

.plnj:
  ld a,(RGCOUNT)    ; the count
  dec a          ; the last step?
  ld hl,RGI
  cp (hl)
  ld b,0         ; no parent takes A
  jr z,.plpa     ; the root
  ld a,(hl)      ; this step
  push bc        ; C = its marks
  call rgTakA    ; its parent takes A?
  pop bc
  jr z,.plpa     ; no
  inc b          ; yes

.plpa:
  bit 3,c        ; a truth in A?
  jr z,.plv      ; no
  inc b          ; the parent
  dec b          ; takes it?
  ret nz         ; yes
  rst $18        ; LD L,A: LD H,A
  DB 2,$6F,$67
  ret

.plv:
  inc b          ; the parent
  dec b          ; takes A?
  ret z          ; no
  ld a,$7D       ; LD A,L
  rst $08
  ret
