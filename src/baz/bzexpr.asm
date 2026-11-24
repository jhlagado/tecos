; BAZ's numeric expressions. A value is
; an f32 in a 4-byte slot on VSTK, the
; next free slot at VSP. Operators take
; BAZA's priorities, from the
; compiler's XPPTAB, and each operation
; is the runtime call BAZA's code makes,
; so a value comes out the same under
; both. A variable's cell is four bytes
; for each slot from VARBASE: an f32, or
; an integer's word.

; Evaluate the expression at HL into a
; new slot. Return HL after it and DE at
; the slot. Main registers change.

EXPR:
  ld c,0         ; any priority

; As EXPR, taking operators of priority
; C or above only.

EXPRP:
  push bc        ; the least priority
  call PRIMARY   ; the first operand

EXLOOP:
  call OPPEEK    ; A priority, E op
  pop bc
  push bc
  or a           ; no operator?
  jr z,EXDONE
  cp c           ; below the least?
  jr c,EXDONE
  push de        ; the operator
  ld c,a
  inc c          ; tighter on the right
  ld a,d         ; its bytes
  call SKIPN     ; past it
  call EXPRP     ; the right operand
  pop de         ; the operator
  call APPLY     ; left op right
  jr EXLOOP

EXDONE:
  pop bc
  ld de,(VSP)    ; past the result
  dec de
  dec de
  dec de
  dec de         ; DE = the result
  ret

; Step HL forward A bytes. Only HL and
; A change.

SKIPN:
  or a           ; none left?
  ret z
  inc hl
  dec a
  jr SKIPN

; The operator at HL, without taking it:
; A its priority, or 0 for none, E its
; operation and D its bytes. Relations
; join, as < and = in <=, into a mask:
; E is E0h plus 1 for >, 2 for = and 4
; for <. A sign twice is SYNTAX. Only
; AF, BC and DE change.

OPPEEK:
  ld a,(hl)      ; the next byte
  ld e,a
  ld d,1         ; one byte
  cp $B1         ; below > ?
  jr c,OPTABLE
  cp $B4         ; >, = or < ?
  jr nc,OPTABLE
  push hl
  ld e,$E0       ; a relation mask

OPRLOOP:
  sub $B1        ; 0, 1 or 2
  ld b,1         ; > is bit 0
  jr z,OPRBIT
  ld b,2         ; = is bit 1
  dec a
  jr z,OPRBIT
  ld b,4         ; < is bit 2

OPRBIT:
  ld a,e
  and b          ; seen already?
  jp nz,SYNERR
  ld a,e
  or b           ; add the sign
  ld e,a
  inc hl
  ld a,(hl)      ; another sign?
  cp $B1
  jr c,OPRDONE
  cp $B4
  jr nc,OPRDONE
  inc d          ; one more byte
  jr OPRLOOP

OPRDONE:
  pop hl
  ld a,100       ; relations' priority
  ret

; Look the operator up in OPTAB.

OPTABLE:
  push hl
  ld hl,OPTAB
  ld b,OPTABN    ; the operators

OPTLOOP:
  cp (hl)        ; this one?
  inc hl
  jr z,OPTHIT
  inc hl         ; past its priority
  djnz OPTLOOP
  pop hl
  xor a          ; not an operator
  ret

OPTHIT:
  ld a,(hl)      ; its priority
  pop hl
  ret

; Apply operation E to the two slots at
; the top: the result replaces the
; left one and the right is freed. The
; runtime calls are BAZA's. Main
; registers change, but HL.

APPLY:
  push hl        ; the source
  ld b,e         ; the operation
  ld hl,(VSP)
  dec hl
  dec hl
  dec hl
  dec hl         ; the right slot
  ld (VSP),hl    ; freed
  ex de,hl       ; DE = it
  ld hl,-4
  add hl,de      ; HL = the left
  ld a,b
  cp $E0         ; a relation?
  jr nc,APREL
  cp $AA         ; below + ?
  jr c,APIDM
  cp $AE         ; + - * / ?
  jr c,APBIN
  jr z,APPOW     ; ^
  cp 175         ; AND, AFh
  ld a,1
  jr z,APLOG
  ld a,b
  cp $B0         ; OR
  ld a,2
  jr z,APLOG
  ld a,b
  cp $DC         ; XOR
  ld a,3
  jr z,APLOG
  ld a,b
  cp $DD         ; MOD
  ld a,1
  jr z,APDIV

; \ is the rest, 5Ch.

APIDM:
  xor a          ; \ divides

APDIV:
  call F32IDM    ; carry: by zero
  jp c,DHOOK
  pop hl
  ret

APBIN:
  sub $AA        ; 0 to 3
  call F32BIN
  pop hl
  ret

APREL:
  and 7          ; the mask
  call F32CMP    ; -1 or 0
  pop hl
  ret

APLOG:
  call F32LOG    ; AND, OR or XOR
  pop hl
  ret

APPOW:
  call MF_POW    ; HL to the power DE
  pop hl
  ret

; One operand at HL into a new slot: a
; constant, a variable, a bracket, a
; sign or NOT and its operand, or a
; function. Return HL after it. Main
; registers change.

PRIMARY:
  ld a,(hl)      ; what it starts with
  cp BZINT       ; a whole number
  jr z,PRINT16
  cp BZNUM       ; a number as text
  jr z,PRTEXT
  cp BZVAR       ; an f32 variable
  jr z,PRVAR
  cp BZVAR+1     ; an integer one
  jr z,PRIVAR
  cp '('         ; a bracket
  jp z,PRBRACK
  cp $AB         ; minus
  jp z,PRMINUS
  cp $AA         ; plus
  jp z,PRPLUS
  cp $A8         ; NOT
  jp z,PRNOT
  cp $D0         ; a negative &H
  jp z,PRNEGC
  cp $B4         ; SGN
  jp z,PRFUNC
  cp $B5         ; INT
  jp z,PRFUNC
  cp $B6         ; ABS
  jp z,PRFUNC
  cp $BA         ; SQR to ATN, with
  jr c,PRNOMF    ; RND among them
  cp $C2
  jp c,PRMATH

PRNOMF:
  cp BZSTR       ; a string: later
  jp z,NOTIMPL
  cp BZVAR+2
  jp z,NOTIMPL
  cp $80         ; another keyword
  jp nc,NOTIMPL
  jp SYNERR      ; nothing else

; A whole number: its word becomes an
; f32 in a new slot.

PRINT16:
  inc hl         ; the word
  call NEWSLOT   ; DE = the slot
  push hl
  call I16F32    ; exactly
  pop hl
  inc hl         ; past the word
  inc hl
  ret

; A number kept as text, read by the
; decimal parser BAZA reads it with.

PRTEXT:
  inc hl
  ld b,(hl)      ; its length
  inc hl
  push hl
  push bc
  call NEWSLOT   ; DE = the slot
  pop bc
  pop hl
  push hl
  push bc
  ld c,3         ; tokens and TABs
  call F32DEC    ; the value
  pop bc
  pop hl
  ld c,b
  ld b,0
  add hl,bc      ; past the text
  ret

; An f32 variable: its cell copied.

PRVAR:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call VARCELL   ; HL = its cell
  call NEWSLOT   ; DE = a slot
  ld bc,4
  ldir           ; the value
  pop hl
  ret

; An integer variable: its word as an
; f32.

PRIVAR:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call VARCELL   ; HL = its cell
  call NEWSLOT   ; DE = a slot
  call I16F32    ; exactly
  pop hl
  ret

; A bracketed expression.

PRBRACK:
  inc hl         ; past (
  call EXPR      ; inside it
  ld a,(hl)
  cp ')'         ; closed?
  jp nz,SYNERR
  inc hl         ; past )
  ret

; Minus and its operand, which binds
; above every operator but ^, so -2^2
; is -4.

PRMINUS:
  inc hl         ; past -
  ld c,125       ; unary minus
  call EXPRP     ; DE = the operand
  xor a          ; negate
  jr PRUNA

PRPLUS:
  inc hl         ; past +
  ld c,125
  jp EXPRP       ; as it is

; NOT and its operand, below the
; relations, so NOT A=B is NOT (A=B).

PRNOT:
  inc hl         ; past NOT
  ld c,90        ; NOT's priority
  call EXPRP     ; DE = the operand
  push hl
  ex de,hl       ; HL = it
  xor a          ; NOT
  call F32LOG
  pop hl
  ret

; D0h: a negative &H constant, one
; value.

PRNEGC:
  inc hl         ; past the mark
  call PRIMARY   ; its size
  ld de,(VSP)
  dec de
  dec de
  dec de
  dec de         ; DE = it
  xor a          ; negate

; Apply unary operation A to slot DE.

PRUNA:
  push hl
  ex de,hl       ; HL = the slot
  call F32UNA
  pop hl
  ret

; SGN, INT and ABS, with their bracket.

PRFUNC:
  ld b,a         ; the function
  inc hl
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  push bc
  call PRBRACK   ; DE = the argument
  pop bc
  ld a,b
  cp $B5         ; INT
  jr z,PRFLOOR
  cp $B4         ; SGN is 2
  ld a,2
  jr z,PRUNA
  ld a,1         ; ABS is 1
  jr PRUNA

PRFLOOR:
  push hl
  ex de,hl       ; HL = the slot
  call F32FLO    ; floored
  pop hl
  ret

; SQR, RND, LOG, EXP, COS, SIN, TAN and
; ATN: the argument in brackets, then
; the maths module's MF_FN, or RND's
; module, with A the function's number
; from 0, as BAZA's code calls them.

PRMATH:
  sub $BA        ; 0 to 7
  ld b,a
  inc hl
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  push bc
  call PRBRACK   ; DE = the argument
  pop bc
  push hl
  ex de,hl       ; HL = the slot
  ld a,b
  cp 1           ; RND?
  jr z,PRRND
  call MF_FN     ; the function
  pop hl
  ret

PRRND:
  call RN_FN     ; A is 1
  pop hl
  ret

; Take a new slot: DE = it, VSP past
; it. Too many is OUT OF MEMORY. Only
; AF and DE change.

NEWSLOT:
  ld de,(VSP)
  push hl
  ld hl,VSTKEND
  or a           ; clear borrow
  sbc hl,de      ; room for one?
  pop hl
  jp z,OUTMEM    ; no room
  push de
  inc de         ; four bytes
  inc de
  inc de
  inc de
  ld (VSP),de    ; the next free
  pop de         ; this one
  ret

; HL = the cell of slot A. Only AF and
; HL change.

VARCELL:
  push de
  ld l,a         ; the slot
  ld h,0
  add hl,hl      ; times four
  add hl,hl
  ld de,(VARBASE)
  add hl,de      ; its cell
  pop de
  ret

; Free the top slot. Only AF and DE
; change.

DROPSLOT:
  ld de,(VSP)
  dec de         ; back four bytes
  dec de
  dec de
  dec de
  ld (VSP),de    ; the slot freed
  ret

; Each operator and its priority: \,
; MOD, XOR, ^, AND, OR, * and /, then +
; and -.

OPTAB:    DB    $5C,122,$DD,121,$DC,60
          DB    $AE,127,175,80,$B0,70
          DB    $AC,123,$AD,123
          DB    $AA,119,$AB,119
OPTABN    EQU   ($-OPTAB)/2
VSP:      DW    VSTK
VARBASE:  DW    0
VSTK:     DS    128
VSTKEND:
