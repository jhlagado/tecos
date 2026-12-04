; BAZ's expressions. A value is in an
; evaluation slot, five bytes as the
; runtime has them: a tag, 0 for a
; number and 1 for a string, then an
; f32 or a string's descriptor. The
; slots are the runtime's arena, from
; VStk up to context word 8, so the
; string collector sees them. Operators
; take BAZC's priorities, from the
; compiler's XPPTAB, and each operation
; is the runtime call BAZC's code makes,
; so a value comes out the same under
; both. A number's cell is four bytes
; for each slot from VarBase, a
; string's three from StrBase.

; Evaluate the expression at HL into a
; new slot. Return HL after it and DE at
; the slot's payload. Main registers
; change.

expr:
  ld a,2         ; words preferred
  ld (LastTag),a
  ld c,0         ; any priority

; As expr, taking operators of priority
; C or above only.

exprP:
  push bc        ; the least priority
  call primary   ; the first operand

exLoop:
  call opPeek    ; A priority, E op
  pop bc
  push bc
  or a           ; no operator?
  jr z,exDone
  cp c           ; below the least?
  jr c,exDone
  push de        ; the operator
  ld c,a
  inc c          ; tighter on the right
  ld a,d         ; its bytes
  call skipN     ; past it
  call exprP     ; the right operand
  pop de         ; the operator
  call apply     ; left op right
  jr exLoop

exDone:
  pop bc

; DE = the top slot's payload. Only DE
; changes.

topPay:
  ld de,(RT_CTX+8)
  dec de         ; back four bytes
  dec de
  dec de
  dec de
  ret

; A = the top slot's tag. Only AF
; changes.

topTag:
  push hl
  ld hl,(RT_CTX+8)
  ld a,l
  sub 5          ; back five bytes
  ld l,a
  jr nc,ttHave
  dec h

ttHave:
  ld a,(hl)      ; the tag
  pop hl
  ret

; Step HL forward A bytes. Only HL and
; A change.

skipN:
  or a           ; none left?
  ret z
  inc hl
  dec a
  jr skipN

; The operator at HL, without taking it:
; A its priority, or 0 for none, E its
; operation and D its bytes. Relations
; join, as < and = in <=, into a mask:
; E is E0h plus 1 for >, 2 for = and 4
; for <. A sign twice is SYNTAX. Only
; AF, BC and DE change.

opPeek:
  ld a,(hl)      ; the next byte
  ld e,a
  ld d,1         ; one byte
  cp $B1         ; below > ?
  jr c,opTable
  cp $B4         ; >, = or < ?
  jr nc,opTable
  push hl
  ld e,$E0       ; a relation mask

opRLoop:
  sub $B1        ; 0, 1 or 2
  ld b,1         ; > is bit 0
  jr z,opRBit
  ld b,2         ; = is bit 1
  dec a
  jr z,opRBit
  ld b,4         ; < is bit 2

opRBit:
  ld a,e
  and b          ; seen already?
  jp nz,synErr
  ld a,e
  or b           ; add the sign
  ld e,a
  inc hl
  ld a,(hl)      ; another sign?
  cp $B1
  jr c,opRDone
  cp $B4
  jr nc,opRDone
  inc d          ; one more byte
  jr opRLoop

opRDone:
  pop hl
  ld a,100       ; relations' priority
  ret

; Look the operator up: \ is 5Ch, +
; to OR are AAh to B0h in a row, XOR
; DCh and MOD DDh. A byte below AAh but
; \, as the ends of a statement or an
; expression are, is found at once.

opTable:
  cp $AA         ; below + ?
  jr c,opTLow
  cp $B1         ; past OR?
  jr nc,opTHigh
  push hl
  sub $AA        ; 0 to 6
  ld l,a
  ld h,0
  ld bc,OpPri
  add hl,bc
  ld a,(hl)      ; its priority
  pop hl
  ret

opTLow:
  cp $5C         ; \ ?
  ld a,122       ; its priority
  ret z
  xor a          ; not an operator
  ret

opTHigh:
  cp $DC         ; XOR?
  ld a,60
  ret z
  ld a,e
  cp $DD         ; MOD?
  ld a,121
  ret z
  xor a          ; not an operator
  ret

; Apply operation E to the two slots at
; the top: the result replaces the
; left one and the right is freed. Two
; strings take + and the relations,
; two numbers every operator, and a mix
; is TYPE MISMATCH. The runtime calls
; are BAZC's. Main registers change,
; but HL.

apply:
  push hl        ; the source
  ld b,e         ; the operation
  ld hl,(RT_CTX+8)
  ld de,-5
  add hl,de      ; the right slot
  ld (RT_CTX+8),hl
  ld c,(hl)      ; its tag
  inc hl
  ex de,hl       ; DE = its payload
  ld hl,-6
  add hl,de      ; the left's tag
  ld a,(hl)
  inc hl         ; HL = its payload
  cp c           ; the same types?
  jr nz,apMix
  cp 2           ; two words?
  jr z,apWord
  or a           ; numbers?
  jr z,apNum
  ld a,b
  cp $E0         ; a relation?
  jr nc,apSCmp
  cp $AA         ; + joins
  jp nz,typeErr
  call ST_CAT    ; the left joined
  pop hl
  ret

apSCmp:
  and 7          ; the mask
  call ST_CMP    ; -1 or 0, tagged
  pop hl
  ret

; A word and an f32 go to WD_OP, as two
; words do. A string with a number is
; TYPE MISMATCH.

apMix:
  cp 1           ; a string left?
  jp z,typeErr
  ld a,c
  cp 1           ; or right?
  jp z,typeErr

; The runtime's WD_OP works a word
; operation as compiled code does: in
; words when both are words and the
; result fits, else the f32 way. / and
; ^ are always f32.

apWord:
  ld a,b
  cp $AD         ; /
  jr z,aptOf
  cp $AE         ; ^
  jr z,aptOf
  call WD_OP     ; carry: by zero
  jp c,DHOOK
  ld a,2         ; most likely a word
  ld (LastTag),a
  pop hl
  ret

; Make both f32, then as two numbers.

aptOf:
  call WD_F32    ; the left
  ex de,hl
  call WD_F32    ; the right
  ex de,hl

apNum:
  xor a          ; an f32 comes out
  ld (LastTag),a
  ld a,b
  cp $E0         ; a relation?
  jr nc,apRel
  cp $AA         ; below + ?
  jr c,apIdm
  cp $AE         ; + - * / ?
  jr c,apbIn
  jr z,appOw     ; ^
  cp 175         ; AND, AFh
  ld a,1
  jr z,apLog
  ld a,b
  cp $B0         ; OR
  ld a,2
  jr z,apLog
  ld a,b
  cp $DC         ; XOR
  ld a,3
  jr z,apLog
  ld a,b
  cp $DD         ; MOD
  ld a,1
  jr z,apDiv

; \ is the rest, 5Ch.

apIdm:
  xor a          ; \ divides

apDiv:
  call F32IDM    ; carry: by zero
  jp c,DHOOK
  pop hl
  ret

apbIn:
  sub $AA        ; 0 to 3
  call F32BIN
  pop hl
  ret

apRel:
  and 7          ; the mask
  call F32CMP    ; -1 or 0
  pop hl
  ret

apLog:
  call F32LOG    ; AND, OR or XOR
  pop hl
  ret

appOw:
  call MF_POW    ; HL to the power DE
  pop hl
  ret

; One operand at HL into a new slot: a
; constant, a variable, a bracket, a
; sign or NOT and its operand, or a
; function. Return HL after it. Main
; registers change.

primary:
  ld a,(hl)      ; what it starts with
  cp BZINT       ; a whole number
  jp z,print16
  cp BZNUM       ; a number as text
  jp z,prText
  cp BZF32       ; one worked out
  jp z,prF32
  cp BZSTR       ; a string
  jp z,prStr
  cp BZVAR       ; an f32 variable
  jp z,prVar
  cp BZVAR+1     ; an integer one
  jp z,priVar
  cp BZVAR+2     ; a string one
  jp z,prsVar
  cp BZVAR+6     ; an array
  jp c,prArr
  cp '('         ; a bracket
  jp z,prbrack
  cp $AB         ; minus
  jp z,prMinus
  cp $AA         ; plus
  jp z,prPlus
  cp $A8         ; NOT
  jp z,prNot
  cp $D0         ; a negative &H
  jp z,prNegC
  cp $B4         ; SGN
  jp z,prfunc
  cp $B5         ; INT
  jp z,prfunc
  cp $B6         ; ABS
  jp z,prfunc
  cp $BA         ; SQR to ATN, with
  jr c,prNoMf    ; RND among them
  cp $C2
  jp c,prMath
  jp z,prpeek    ; PEEK
  cp $CB         ; LEN to MID$
  jp c,prsFn

prNoMf:
  cp $B8         ; FRE
  jp z,prFre
  cp $B9         ; POS
  jp z,prPos
  cp $CE         ; INP
  jp z,prInp
  cp $A5         ; FN
  jp z,prFn
  cp 222         ; HEX$, DEh
  jp z,prHex
  cp $DB         ; VARPTR
  jp z,prvPtr
  cp $D9         ; REG
  jp z,prReg
  cp $D3         ; ERR
  jp z,prErr
  cp $D4         ; ERL
  jp z,preRl
  cp $D1         ; STRING$
  jp z,prStg
  cp $CD         ; INKEY$
  jp z,prKey
  cp $80         ; another keyword
  jp nc,notImpl
  jp synErr      ; nothing else

; A whole number: its word in a new
; slot, tagged a word, or an f32 when
; the value before it is an f32, as in
; K + 1, which would only make it f32
; later.

print16:
  inc hl         ; the word
  ld a,(LastTag)
  or a           ; after an f32?
  jr z,pri16F
  call newWord   ; DE = the slot
  ldi            ; copied
  ldi
  ret

pri16F:
  call newNum    ; DE = the slot
  push hl
  call I16F32    ; exactly
  pop hl
  inc hl         ; past the word
  inc hl
  ret

; A number kept as text, read by the
; decimal parser BAZC reads it with.
; Its value is then written over the
; text and its marker made 0Eh, so it
; is worked out once.

prText:
  inc hl
  ld b,(hl)      ; its length
  inc hl
  call newNum    ; DE = the slot
  push hl
  push bc
  push de        ; the value's place
  ld c,3         ; tokens and TABs
  call F32DEC    ; the value
  pop hl         ; HL = the value
  pop bc
  pop de         ; DE = the text
  push de
  push bc
  ld bc,4
  ldir           ; over the text
  pop bc
  pop hl         ; the text
  dec hl
  dec hl         ; its marker
  ld (hl),BZF32  ; now worked out
  inc hl
  inc hl
  ld c,b
  ld b,0
  add hl,bc      ; past the text
  ret

; A number worked out: the f32 after
; 0Eh and the length, then the rest of
; the text it was.

prF32:
  inc hl
  ld a,(hl)      ; the length
  inc hl
  push af
  call newNum    ; DE = the slot
  ldi
  ldi
  ldi
  ldi            ; the value
  pop af
  sub 4          ; the rest
  ld c,a
  ld b,0
  add hl,bc      ; past it
  ret

; A string in the program: a descriptor
; for its bytes where they lie, which
; never move.

prStr:
  inc hl         ; its length
  call newStr    ; DE = the slot
  ld a,(hl)
  ld (de),a      ; the length
  ld c,a
  inc hl         ; its bytes
  inc de
  ld a,l
  ld (de),a      ; their address
  inc de
  ld a,h
  ld (de),a
  ld b,0
  add hl,bc      ; past the bytes
  ret

; An f32 variable: its cell copied.

prVar:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  call newNum    ; DE = a slot
  ld bc,4
  ldir           ; the value
  pop hl
  ret

; An integer variable: its word.

priVar:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld a,(LastTag)
  or a           ; after an f32?
  jr z,privf
  call newWord   ; DE = a slot
  ldi            ; the word
  ldi
  pop hl
  ret

privf:
  call newNum    ; DE = a slot
  call I16F32    ; exactly
  pop hl
  ret

; A string variable: its descriptor.

prsVar:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call strCell   ; HL = its cell
  call newStr    ; DE = a slot
  ld bc,3
  ldir           ; the descriptor
  pop hl
  ret

; An array's element: the subscripts,
; then the array module's AR_GET, as
; BAZC's code calls it, which loads the
; element into the first subscript's
; slot. An integer element is copied
; there as a word, from AR_ADR.

prArr:
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  call subS      ; B, DE = the first
  pop af
  ex (sp),hl     ; HL = the cell
  push af
  push de        ; the first slot
  call elSize    ; C = the size
  ld a,c
  cp 2           ; an integer?
  jr z,praInt
  call AR_GET    ; into the first
  jr praGot

praInt:
  call AR_ADR    ; HL = the element
  pop de
  push de
  ldi            ; its word
  ldi

praGot:
  pop de
  pop af         ; the kind
  ld hl,4
  add hl,de      ; past the first
  ld (RT_CTX+8),hl
  ex de,hl
  dec hl         ; its tag
  ld (hl),0      ; 0, an f32
  or a
  jr z,praOk
  ld (hl),2      ; 2, a word
  dec a
  jr z,praOk
  ld (hl),1      ; 1, a string

; The last made, for print16.

praOk:
  ld a,(hl)
  ld (LastTag),a

  pop hl         ; the source
  ret

; The size of an element of kind A, 0
; to 2, in C: 4 for an f32, 2 for an
; integer and 3 for a string. Only AF
; and C change.

elSize:
  ld c,4         ; an f32
  or a
  ret z
  ld c,2         ; an integer
  dec a
  ret z
  inc c          ; 3, a string
  ret

; The bracketed subscripts at HL into
; new slots, each floored to a word by
; AR_SUB. Return B their count, DE the
; first's payload and HL after ). Main
; registers change.

subS:
  ld a,(hl)
  cp '('         ; the bracket
  jp nz,synErr
  ld b,0         ; none yet

subLoop:
  inc hl         ; past ( or ,
  push bc
  rst $08        ; DE = the subscript
  call topTag
  cp 2           ; a word?
  jr nz,subF32
  inc de
  ld a,(de)      ; its high byte
  dec de
  rla            ; not negative:
  jr nc,subWord  ; as it is

subF32:
  rst $10        ; a number
  push hl
  ex de,hl
  call AR_SUB    ; a word, in place
  pop hl

subWord:
  pop bc
  inc b          ; one more
  ld a,(hl)
  cp ','         ; another?
  jr z,subLoop
  call close     ; the ) after them
  push hl
  call topPay    ; DE = the last
  ex de,hl
  ld de,-5       ; back a slot
  ld a,b         ; the count

subBack:
  dec a          ; at the first?
  jr z,subDone
  add hl,de      ; back one
  jr subBack

subDone:
  ex de,hl       ; DE = the first
  pop hl
  ret

; A bracketed expression.

prbrack:
  inc hl         ; past (
  rst $08        ; inside it

; Expect ) at HL and step past it.

close:
  ld a,(hl)
  cp ')'         ; closed?
  jp nz,synErr
  inc hl         ; past )
  ret

; Minus and its operand, which binds
; above every operator but ^, so -2^2
; is -4.

prMinus:
  inc hl         ; past -
  ld c,125       ; unary minus
  call exprP     ; DE = the operand
  call numWord   ; a number
  push hl
  ex de,hl       ; HL = it
  call WD_NEG    ; a word or an f32
  pop hl
  ret

prPlus:
  inc hl         ; past +
  ld c,125
  call exprP
  jp numWord     ; a number

; NOT and its operand, below the
; relations, so NOT A=B is NOT (A=B).

prNot:
  inc hl         ; past NOT
  ld c,90        ; NOT's priority
  call exprP     ; DE = the operand
  call numWord   ; a number
  push hl
  ex de,hl       ; HL = it
  call WD_NOT    ; a word or an f32
  pop hl
  ret

; D0h: a negative &H constant, one
; value.

prNegC:
  inc hl         ; past the mark
  call primary   ; its size
  call topPay    ; DE = it
  rst $10        ; an f32
  xor a          ; negate

; Apply unary operation A to slot DE.

prUna:
  push hl
  ex de,hl       ; HL = the slot
  call F32UNA
  pop hl
  ret

; SGN, INT and ABS, with their bracket.

prfunc:
  ld b,a         ; the function
  call fnArg     ; DE = a number
  ld a,b
  cp $B5         ; INT
  jr z,prFloor
  cp $B4         ; SGN is 2
  ld a,2
  jr z,prUna
  ld a,1         ; ABS is 1
  jr prUna

prFloor:
  push hl
  ex de,hl       ; HL = the slot
  call F32FLO    ; floored
  pop hl
  ret

; SQR, RND, LOG, EXP, COS, SIN, TAN and
; ATN: the argument in brackets, then
; the maths module's MF_FN, or RND's
; module, with A the function's number
; from 0, as BAZC's code calls them.

prMath:
  sub $BA        ; 0 to 7
  ld b,a
  call fnArg     ; DE = a number
  push hl
  ex de,hl       ; HL = the slot
  ld a,b
  cp 1           ; RND?
  jr z,prRnd
  call MF_FN     ; the function
  pop hl
  ret

prRnd:
  call RN_FN     ; A is 1
  pop hl
  ret

; The bracketed number of a function:
; return DE at it, HL after ). B
; survives. Main registers change.

fnArg:
  inc hl         ; past the token
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  push bc
  call prbrack   ; DE = the argument
  pop bc

; The top slot must be a number, DE at
; it. A word is made an f32 in place.
; Only AF changes.

numTop:
  call topTag
  or a           ; an f32?
  ret z
  cp 2           ; a word?
  jp nz,typeErr

; Make the top slot an f32 if it is a
; word. Returns A zero. Only AF
; changes.

topF32:
  push de
  push hl
  call topPay    ; DE = its payload
  ex de,hl
  call WD_F32    ; made f32
  pop hl
  pop de
  xor a          ; A zero
  ret

; The top slot must be a number, an f32
; or a word, left as it is. Only AF
; changes.

numWord:
  call topTag
  or a           ; an f32?
  ret z
  cp 2           ; a word?
  ret z
  jp typeErr

; A = the top slot's tag, 0 or 1, a word
; made an f32 first. Only AF changes.

numTag:
  call topTag
  cp 2           ; a word?
  ret nz
  jr topF32

; The top slot must be a string. Only
; AF changes.

strTop:
  call topTag
  dec a          ; a string?
  ret z
  jp typeErr

; LEN, STR$, VAL, ASC, CHR$, LEFT$,
; RIGHT$ and MID$, C3h to CAh, as BAZC's
; code calls the string module.

prsFn:
  ld b,a         ; the function
  inc hl
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  inc hl
  push bc
  rst $08        ; DE = the first
  pop bc
  ld a,b
  cp $C8         ; LEFT$ to MID$
  jp nc,prSub
  call close     ; one argument
  ld a,b
  cp $C3         ; LEN
  jr z,prLen
  cp $C6         ; ASC
  jr z,prAsc
  cp $C4         ; STR$
  jr z,prStrS
  cp $C5         ; VAL
  jr z,prVal

; CHR$: a checked byte, then the string.

  call numWord   ; a number
  call chkByte   ; 0 to 255
  push hl
  ex de,hl       ; HL = the slot
  call ST_CHR
  pop hl
  jr tagStr      ; now a string

prLen:
  call strTop
  push hl
  ex de,hl
  call ST_LEN    ; its length
  pop hl
  jr tagNum      ; now a number

prAsc:
  call strTop
  push hl
  ex de,hl
  call ST_ASC    ; its first byte
  pop hl
  jr tagNum

; STR$: the number as PRINT writes it,
; less the space after, made a string.

prStrS:
  rst $10
  push hl
  push de        ; the slot
  ex de,hl
  call F32FMT    ; HL text, B length
  pop de
  call ST_MAKE   ; into the slot
  pop hl
  jr tagStr

; VAL: the string's bytes parsed, with
; plain ASCII signs.

prVal:
  call strTop
  push hl
  ld a,(de)      ; the length
  ld b,a         ; its length
  inc de
  ld a,(de)
  ld l,a         ; its address
  inc de
  ld a,(de)
  ld h,a         ; its bytes
  dec de
  dec de         ; the slot again
  ld c,0         ; ASCII signs
  call F32DEC
  pop hl

; Tag the top slot a number, or with
; tagStr a string. Only AF changes.

tagNum:
  xor a          ; 0, a number
  jr tagSet

tagStr:
  ld a,1         ; 1, a string

tagSet:
  push hl
  push af
  ld hl,(RT_CTX+8)
  ld a,l
  sub 5          ; the top's tag
  ld l,a
  jr nc,tsHave
  dec h

tsHave:
  pop af
  ld (hl),a      ; set
  pop hl
  ret

; LEFT$, RIGHT$ and MID$: the string,
; then one or two checked bytes, each
; in the next slot, then ST_SUB with A
; 0, 1, 2 or 3, as BAZC's code has it.

prSub:
  call strTop
  ld a,(hl)
  cp ','         ; its count follows
  jp nz,synErr
  inc hl
  push bc
  rst $08        ; DE = the count
  call numWord   ; a number
  call chkByte
  pop bc
  ld c,1         ; one count so far
  ld a,(hl)
  cp ','         ; a second?
  jr nz,prsOne
  ld a,b
  cp $CA         ; only MID$ has one
  jp nz,synErr
  inc hl
  push bc
  rst $08        ; DE = the length
  call numWord   ; a number
  call chkByte
  pop bc
  inc c          ; two counts

prsOne:
  call close
  push hl
  push bc
  ld a,b
  sub $C8        ; 0, 1 or 2
  cp 2           ; MID$?
  jr nz,prsOp
  ld a,c
  cp 2           ; with a length: 2
  ld a,2
  jr z,prsOp
  inc a          ; without: 3

prsOp:
  push af
  ld hl,(RT_CTX+8)
  ld de,-5       ; back a slot
  add hl,de
  dec c          ; one count?
  jr z,prsStr
  add hl,de      ; past two slots

prsStr:
  add hl,de      ; the string's slot
  inc hl         ; its payload
  ld d,h         ; DE = HL
  ld e,l
  inc de         ; the next payload
  inc de         ; five bytes on
  inc de
  inc de
  inc de
  pop af         ; the operation
  push hl
  call ST_SUB    ; the result there
  pop de         ; the string's
  pop bc
  dec c          ; two counts?
  call nz,dropSlot
  rst $20        ; the counts freed
  pop hl
  ret

; STRING$(count, character): the count a
; checked byte, the character one too
; or a string. ST_SUB's neighbour
; ST_STG makes it in the count's slot.

prStg:
  inc hl         ; past STRING$
  ld a,(hl)      ; what follows
  cp '('         ; its bracket
  jp nz,synErr
  inc hl
  rst $08        ; DE = the count
  call numWord   ; a number
  call chkByte   ; 0 to 255
  ld a,(hl)
  cp ','         ; then the other
  jp nz,synErr
  inc hl         ; past ,
  push de        ; the count's slot
  rst $08        ; DE = the character
  call numTag
  or a           ; a number?
  push af
  call z,chkByte
  call close
  pop af         ; its tag
  pop bc         ; the count's slot
  push hl
  ld h,b
  ld l,c         ; HL = the count
  call ST_STG    ; A 0 number, 1 text
  rst $20        ; the character
  pop hl
  jp tagStr

; INKEY$: the next key, or "".

prKey:
  inc hl         ; past INKEY$
  call newStr    ; DE = the slot
  push hl
  call ST_KEY
  pop hl
  ret

; Make the number in the slot at DE a
; checked byte: a word as it is, an f32
; by F32I16 in place, then ILLEGAL
; QUANTITY unless its high
; byte is 0, as BAZC's code does. DE
; and HL survive.

chkByte:
  dec de
  ld a,(de)      ; its tag
  inc de
  cp 2           ; a word already?
  jr z,chkWord
  push hl
  push de
  ld h,d
  ld l,e         ; in place
  call F32I16
  pop de
  pop hl

chkWord:
  inc de
  ld a,(de)      ; the high byte
  dec de
  or a           ; above 255?
  ret z
  jp QHOOK       ; ILLEGAL QUANTITY

; Take a new slot, a number's or with
; newStr a string's: DE = its payload,
; context word 8 past it. Too many is
; OUT OF MEMORY. Only AF and DE change.

newNum:
  xor a          ; tag 0
  jr newSlot

newStr:
  ld a,1         ; tag 1
  jr newSlot

newWord:
  ld a,2         ; tag 2, a word

; Take a new slot tagged A.

newSlot:
  ld de,(RT_CTX+8)
  push hl
  ld hl,VStkEnd
  or a           ; clear borrow
  sbc hl,de      ; room for one?
  pop hl
  jp z,outMem    ; no room
  ld (de),a      ; the tag
  ld (LastTag),a
  inc de         ; the payload
  push de
  inc de         ; four bytes
  inc de
  inc de
  inc de
  ld (RT_CTX+8),de
  pop de         ; the payload
  ret

; HL = the f32 or integer cell of slot
; A, or with strCell the string cell.
; Only AF and HL change.

varCell:
  push de
  ld l,a         ; the slot
  ld h,0
  add hl,hl      ; times four
  add hl,hl
  ld de,(VarBase)
  add hl,de      ; its cell
  pop de
  ret

strCell:
  push de
  ld l,a         ; the slot
  ld h,0
  ld d,h
  ld e,l
  add hl,hl      ; times three
  add hl,de
  ld de,(StrBase)
  add hl,de      ; its cell
  pop de
  ret

; Free the top slot. Only AF and DE
; change.

dropSlot:
  ld de,(RT_CTX+8)
  push hl
  ld hl,-5       ; back five bytes
  add hl,de
  ld (RT_CTX+8),hl
  pop hl
  ret

; The priorities of + - * / ^ AND and
; OR, AAh to B0h.

OpPri:    DB    119,119,123,123
          DB    127,80,70
LastTag:  DB    0
VarBase:  DW    0
StrBase:  DW    0
VStk:     DS    160
VStkEnd:
