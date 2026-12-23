; Integer statements run as 16-bit
; words, the forms BAZC compiles as
; 16-bit code (INTCOMP.ASM), so the two
; agree. An assignment to an integer
; scalar or to an element of an integer
; array with one subscript, of one of
; the forms
;
;   V% = A% + B% - C% ...
;   V% = A% op B%
;
; with op one of * / \ MOD AND OR and
; XOR, and an IF whose condition is one
; relation between two sums. An operand
; is a whole number, 0 to 32767, an
; integer scalar or an element of an
; integer array with one subscript,
; itself a sum. The runtime's I16
; routines do * and the divisions, as
; BAZC's code calls them, and a result
; of op past -32768 or 32767 is ILLEGAL
; QUANTITY, as storing the f32 result
; is. A sum that passes a word on the
; way, or anything else, goes the f32
; way from the statement's start,
; unchanged: an operand's only effect
; is an array made on first use, which
; the f32 way would make too, and any
; error it raises is the one the f32
; way raises first.

; LET V% = value, entered from xLetV
; with HL at the integer scalar's token.
; Runs it and goes on, or jumps to
; xlKind with A the kind when it is not
; one of the forms.

xlIntF:
  push hl        ; the statement
  inc hl         ; past the token
  inc hl         ; and the slot
  ld a,(hl)
  cp $B2         ; =
  jr nz,xlINo
  inc hl
  call iValC     ; DE = the value
  jr c,xlINo
  ex (sp),hl     ; HL = the statement
  inc hl
  ld a,(hl)      ; the slot
  rst $18        ; HL = the cell
  ld (hl),e      ; stored
  inc hl
  ld (hl),d
  pop hl         ; the source
  rst $28        ; and on

xlINo:
  pop hl         ; the statement
  ld a,BZVAR+1   ; an integer scalar
  jp xlKind

; LET V%(s) = value, entered from xLetV
; with HL at the integer array's token.
; The element's address comes first, as
; in BAZC's code. Jumps to xlArrF with A
; the kind when it is not one of the
; forms.

xlAIntF:
  push hl        ; the statement
  call iAddr     ; DE = the element
  jr c,xlAINo
  ld a,(hl)
  cp $B2         ; =
  jr nz,xlAINo
  inc hl
  push de        ; the element
  call iValC     ; DE = the value
  jr c,xlAINp
  ex (sp),hl     ; HL = the element
  ld (hl),e      ; stored
  inc hl
  ld (hl),d
  pop hl         ; the source
  pop de         ; the statement
  rst $28        ; and on

xlAINp:
  pop de         ; the element

xlAINo:
  pop hl         ; the statement
  ld a,BZVAR+4   ; an integer array
  jp xlArrF

; IF with an integer condition, entered
; from runStmt with HL after IF. The
; sums are compared as signed words.
; Goes to xIfDec with A zero when the
; relation is false and HL at THEN or
; GOTO, or to xIfF32 with HL unchanged
; when the condition is not one of the
; forms.

xIfInt:
  push hl        ; the condition
  call iSum      ; DE = the left
  jr c,xIfINo
  push de
  call iRel      ; C = the relation
  jr c,xIfINp
  push bc
  call iSum      ; DE = the right
  jr c,xIfINq
  ld a,(hl)
  cp $A7         ; THEN next?
  jr z,xIfIGo
  cp $89         ; or GOTO?
  jr nz,xIfINq

xIfIGo:
  pop bc         ; the relation
  ex (sp),hl     ; HL = the left

; With the sign bits turned over, an
; unsigned SBC orders signed words:
; carry when left < right, zero when
; they are equal.

  ld a,h
  xor $80        ; the left's turned
  ld h,a
  ld a,d
  xor $80        ; the right's
  ld d,a
  or a
  sbc hl,de      ; compared
  ld b,2         ; = holds
  jr z,xIfIHave
  ld b,4         ; < holds
  jr c,xIfIHave
  ld b,1         ; > holds

xIfIHave:
  ld a,c         ; the relation
  and b          ; zero: false
  pop hl         ; at THEN or GOTO
  pop de         ; the start dropped
  jp xIfDec

xIfINq:
  pop bc

xIfINp:
  pop de

xIfINo:
  pop hl         ; the condition
  jp xIfF32

; The value at HL into DE: a sum, or two
; operands with op between them, then
; the statement's end. Carry when it is
; not one of the forms. op is applied
; only once the end is found. Returns
; HL after it. Main registers change.

iValC:
  push hl        ; the value
  call iSum      ; DE = a sum
  jr c,ivcOp
  call atEnd     ; then the end?
  jr nz,ivcOp
  pop af         ; the start dropped
  or a           ; carry clear
  ret

ivcOp:
  pop hl         ; the value
  call iOpnd     ; DE = the first
  ret c
  call iOper     ; an operator?
  scf
  ret nz
  inc hl         ; past it
  push de        ; the first
  push af        ; the operator
  call iOpnd     ; DE = the second
  jr c,ivcBad
  call atEnd     ; and the end?
  jr nz,ivcBad
  pop af
  ex (sp),hl     ; HL = the first
  call iApply    ; HL = HL op DE
  ex de,hl       ; DE = the value
  pop hl         ; the source
  or a           ; carry clear
  ret

ivcBad:
  pop af
  pop de
  scf            ; not one of them
  ret

; A sum at HL into DE: operands joined
; by + and -. Carry when an operand is
; not one of the forms or the sum passes
; a word. Returns HL after it. Main
; registers change.

iSum:
  call iOpnd     ; DE = the first
  ret c

isLoop:
  ld a,(hl)
  cp $AA         ; +
  jr z,isOp
  cp $AB         ; -
  jr z,isOp
  or a           ; carry clear
  ret

isOp:
  inc hl         ; past it
  push de        ; the sum so far
  push af        ; the operator
  call iOpnd     ; DE = the next
  jr c,isBad
  pop af
  ex (sp),hl     ; HL = the sum
  cp $AA         ; adding?
  jr nz,isSub
  or a
  adc hl,de      ; V on passing
  jr isChk

isSub:
  or a
  sbc hl,de      ; V on passing

isChk:
  ex de,hl       ; DE = the sum
  pop hl         ; the source
  jp po,isLoop   ; still a word
  scf            ; it passed one
  ret

isBad:
  pop af
  pop de
  scf            ; not one of them
  ret

; An operand at HL into DE: a whole
; number, an integer scalar or an
; element. Carry when it is none of
; them. Returns HL after it. Main
; registers change.

iOpnd:
  ld a,(hl)
  cp BZVAR+1     ; a scalar?
  jr z,iopVar
  cp BZINT       ; a whole number?
  jr z,iopNum
  call iAddr     ; DE = an element
  ret c
  ex de,hl
  ld a,(hl)      ; its word
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl       ; into DE
  ret

iopNum:
  inc hl
  ld e,(hl)      ; its word
  inc hl
  ld d,(hl)
  inc hl
  or a           ; carry clear
  ret

iopVar:
  inc hl
  ld a,(hl)      ; the slot
  inc hl
  push hl
  ld l,a         ; varCell, inline
  ld h,0
  add hl,hl      ; four bytes each
  add hl,hl
  ld de,(VarBase)
  add hl,de      ; HL = the cell
  ld e,(hl)      ; its word
  inc hl
  ld d,(hl)
  pop hl
  or a           ; carry clear
  ret

; The element of an integer array at HL,
; one subscript a sum: DE its address,
; from the array module's AR_ONE, as
; BAZC's code finds it. Carry when it is
; not one. Returns HL after it. Main
; registers change.

iAddr:
  ld a,(hl)
  cp BZVAR+4     ; an integer array?
  scf
  ret nz
  inc hl
  ld c,(hl)      ; its slot
  inc hl
  ld a,(hl)
  cp '('         ; a bracket next
  scf
  ret nz
  inc hl
  push bc        ; the slot
  call iSum      ; DE = the subscript
  pop bc
  ret c
  ld a,(hl)
  cp ')'         ; one only
  scf
  ret nz
  inc hl
  push hl        ; the source
  ld a,c
  rst $18        ; HL = the array's cell
  call AR_ONE    ; HL = the element
  ex de,hl       ; DE = it
  pop hl
  or a           ; carry clear
  ret

; Z when the byte at HL is one of the
; operators, A then the operator: \
; 5Ch, + to OR AAh to B0h but ^ AEh,
; XOR DCh and MOD DDh. Only AF changes.

iOper:
  ld a,(hl)
  cp $AA         ; below + ?
  jr c,ioLow
  cp $B1         ; past OR?
  jr nc,ioHigh
  cp $AE         ; ^ is not one
  jr z,ioNot
  cp a           ; Z: it is one
  ret

ioLow:
  cp $5C         ; \ ?
  ret

ioHigh:
  cp $DC         ; XOR?
  ret z
  cp $DD         ; MOD?
  ret

ioNot:
  or a           ; NZ
  ret

; The relation at HL into C: 1 for >, 2
; for = and 4 for <, joined. Carry when
; there is none, a sign comes twice or
; all three come. Returns HL after it.
; AF, B, C and HL change.

iRel:
  ld c,0         ; none yet

irLoop:
  ld a,(hl)
  sub $B1        ; from the > token
  cp 3           ; one of the three?
  jr nc,irDone
  inc a          ; 1, 2 or 3
  cp 3
  jr nz,irBit
  inc a          ; < is 4

irBit:
  ld b,a
  and c          ; seen already?
  scf
  ret nz
  ld a,b
  or c
  ld c,a         ; added
  inc hl
  jr irLoop

irDone:
  ld a,c
  or a           ; none?
  scf
  ret z
  cp 7           ; all three?
  scf
  ret z
  or a           ; carry clear
  ret

; HL = HL op DE, op in A. + and - set
; the overflow flag with ADC and SBC,
; which ADD does not. AF, BC and DE
; change.

iApply:
  cp $AA         ; +
  jr z,iaAdd
  cp $AB         ; -
  jr z,iaSub
  cp $AC         ; *
  jp z,I16MUL
  cp 175         ; AND
  jr z,iaBits
  cp $B0         ; OR
  jr z,iaOr
  cp $DC         ; XOR
  jr z,iaXor

; / \ and MOD: dividing by zero is
; DIVISION BY ZERO.

  ld c,a
  ld a,d
  or e           ; by zero?
  jp z,DHOOK
  ld a,c
  cp $AD         ; /
  jp z,I16DIV
  cp $5C         ; \
  jp z,I16IDV
  jp I16MOD      ; MOD

iaAdd:
  or a
  adc hl,de
  jp pe,QHOOK    ; past a word
  ret

iaSub:
  or a
  sbc hl,de
  jp pe,QHOOK    ; past a word
  ret

; AND, OR and XOR, byte by byte.

iaOr:
  ld a,h
  or d           ; the high bytes
  ld h,a
  ld a,l
  or e           ; the low
  ld l,a
  ret

iaXor:
  ld a,h
  xor d          ; the high bytes
  ld h,a
  ld a,l
  xor e          ; the low
  ld l,a
  ret

iaBits:
  ld a,h
  and d          ; the high bytes
  ld h,a
  ld a,l
  and e          ; the low
  ld l,a
  ret

; NEXT for the cell HL, or the newest
; loop when HL is zero, as the
; runtime's FORNEXT does it. When the
; newest frame is an integer loop's,
; for this cell or any, the step is
; added and the limit compared here, as
; FORNEXT adds and compares a word.
; Anything else, and a sum past a
; word, goes to FORNEXT, the variable
; unchanged. A loop still going jumps
; to its body. Main registers change.

xnFast:
  push hl        ; the cell or zero
  ex de,hl       ; DE = it
  ld hl,(RT_CTX+6)
  ld a,h
  or l           ; no frames?
  jp z,xnSlow
  ld a,(hl)
  cp 3           ; an integer loop?
  jp nz,xnSlow
  push hl        ; the frame
  inc hl
  inc hl
  inc hl         ; its variable
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = its cell
  ld a,d
  or e           ; any loop will do?
  jr z,xnThis
  ld a,c
  cp e           ; this variable's?
  jr nz,xnSlowF
  ld a,b
  cp d
  jr nz,xnSlowF

; The limit at +9 and the step at +13,
; both words.

xnThis:
  ld de,5
  add hl,de      ; +9
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the limit
  inc hl
  inc hl
  inc hl         ; +13
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the step
  push de        ; the limit
  push hl        ; the step
  ld a,(bc)      ; the variable
  ld e,a
  inc bc
  ld a,(bc)
  ld d,a         ; DE = its word
  dec bc
  ex de,hl       ; HL = it, DE = step
  or a
  adc hl,de      ; the sum
  jp pe,xnOvf    ; past a word
  ld a,l
  ld (bc),a      ; stored
  inc bc
  ld a,h
  ld (bc),a
  pop de         ; the step
  pop bc         ; the limit

; C = the sum against the limit, 0, 1
; or FFh, and B the step's sign: the
; loop is done when they agree.

  or a
  sbc hl,bc      ; sum - limit
  ld c,0         ; equal
  jr z,xnSign
  ld c,1         ; greater
  jp pe,xnFlip
  jp p,xnSign
  ld c,$FF       ; less
  jr xnSign

xnFlip:
  jp m,xnSign    ; greater after all
  ld c,$FF       ; less

xnSign:
  ld a,d
  or e           ; a zero step?
  ld b,0
  jr z,xnTest
  ld b,1         ; positive
  bit 7,d
  jr z,xnTest
  ld b,$FF       ; negative

xnTest:
  ld a,c
  cp b           ; done?
  pop hl         ; the frame
  pop de         ; the cell dropped
  jr z,xnDone

; Again: the arena ends after this
; frame, the FOR's line is current, and
; the body runs, the return dropped.

  push hl
  ld de,28       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  pop hl
  ld de,5
  add hl,de      ; the body at +5
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the body
  inc hl
  ld a,(hl)      ; the FOR's line
  ld (RT_CTX),a
  inc hl
  ld a,(hl)
  ld (RT_CTX+1),a
  pop hl         ; the return dropped
  ex de,hl
  jp (hl)        ; the next pass

; Done: the frame is freed.

xnDone:
  ld (CT_NEXT),hl
  inc hl         ; the link at +1
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the frame below
  ld (RT_CTX+6),de
  ret            ; on after the NEXT

xnOvf:
  pop hl         ; the step
  pop hl         ; the limit

xnSlowF:
  pop hl         ; the frame

xnSlow:
  pop hl         ; the cell or zero
  jp FORNEXT
