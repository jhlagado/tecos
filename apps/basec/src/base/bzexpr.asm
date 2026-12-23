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
  or a           ; no operator?
  jr z,exDone
  cp c           ; below the least?
  jr c,exDone
  push bc        ; only for another op
  push de        ; the operator
  ld c,a
  inc c          ; tighter on the right
  ld b,d
advance:
  inc hl
  djnz advance
  call exprP     ; the right operand
  pop de         ; the operator
  call apply     ; left op right
  jr exLoop

exDone:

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

opPeek:
  ld a,(hl)      ; the next byte
  ld e,a
  ld d,1         ; one byte
  cp $AA
  jr c,opTLow
  cp $B1
  jr c,opTable
  cp $B4
  jr nc,opTHigh
  push hl
  call iRel
  jp c,synErr
  ld a,l
  pop hl
  sub l
  ld d,a
  ld a,c
  or $E0
  ld e,a
  ld a,100
  ret
opTable:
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
  cp c
  jr nz,apMix
  cp 2
  jr z,apWord
  or a
  jp z,apNum
  ld a,b
  cp $E0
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
  or c
  bit 0,a
  jp nz,typeErr
  ld a,b
  cp $AD
  jr z,aptOf
  cp $AE
  jr z,aptOf
  ld a,2
  ld (LastTag),a
  jr promote
apWord:
  ld a,b
  cp $AD
  jr z,aptOf
  cp $AE
  jr z,aptOf
  ld a,2
  ld (LastTag),a
  jp WD_OP
aptOf:
  xor a
  ld (LastTag),a
promote:
  call WD_F32
  ex de,hl
  call WD_F32
  ex de,hl
  jr apFloat
apNum:
  xor a
  ld (LastTag),a
apFloat:
  ld a,b
  cp $E0
  jr nc,apRel
  cp $AA         ; below + ?
  jr c,apIdm
  cp $AE         ; + - * / ?
  jr c,apbIn
  jr z,appOw     ; ^
  sub $AE
  cp 3
  jr c,apLog
  cp $2E
  ld a,3
  jr z,apLog
  ld a,1
  jr apDiv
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
  call MF_POW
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
  cp $B4
  jr c,prNoMf
  cp $B7
  jp c,prfunc
  cp $BA         ; SQR to ATN, with
  jr c,prNoMf    ; RND among them
  cp $C2
  jp c,prMath
  jp z,prpeek    ; PEEK
  cp $CB         ; LEN to MID$
  jp c,prsFn

prNoMf:
  cp $CE         ; INP
  jp z,prInp
  cp $D9         ; REG
  jp z,prReg
  cp $D1         ; STRING$
  jp z,prStg
  cp $CD         ; INKEY$
  jp z,prKey
  cp $B8
  jp z,prFre
  cp $B9
  jp z,prPos
  cp $A5
  jp z,prFn
  cp $DE         ; HEX$
  jp z,prHex
  cp $DB         ; VARPTR
  jp z,prvPtr
  cp $D3         ; ERR
  jp z,prErr
  cp $D4         ; ERL
  jp z,prErl
  cp $80         ; another keyword
  jp nc,notImpl
  jp synErr      ; nothing else

; A whole number: its word in a new
; slot, tagged a word, or an f32 when
; the value before it is an f32, as in
; K + 1, which would only make it f32
; later.

print16:
  inc hl
  ld d,h
  ld e,l
  inc hl
  inc hl
  push hl
  ex de,hl
  jp readInt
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
  inc hl
  call newStr
  ld a,(hl)
  ldi            ; length
  cp 3
  jr nc,prLong
  ex de,hl       ; inline text in DE
  ld (hl),e
  inc hl
  ld (hl),d
  ex de,hl

; Skip A inline bytes (zero to two).
litEnd:
  or a
  ret z
  inc hl
  dec a
  ret z
  inc hl
  ret
prLong:
  ldi
  ldi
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
readInt:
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

; Replace the subscript with the element.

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
  call elSize
  call AR_ADR
  pop de
  pop af         ; LDI keeps the kind
  push de
  ldi
  ldi
  cp 1           ; integer
  jr z,praGot
  ldi
  cp 2           ; string
  jr z,praGot
  ldi
praGot:
  pop de
  ld hl,4
  add hl,de      ; past the first
  ld (RT_CTX+8),hl
  ex de,hl
  dec hl         ; its tag
  or a
  jr z,praOk
  xor 3
praOk:
  ld (hl),a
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
  ld a,')'
expect:
  cp (hl)
  inc hl         ; preserve comparison
  ret z
  jp synErr
openP:
  ld a,'('
  jr expect
comma:
  ld a,','
  jr expect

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
  cp 1
  jr z,prRnd
  call MF_FN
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
  call openP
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
  ld a,(de)
  jp putByte
prAsc:
  call strTop
  ld a,(de)
  or a
  jp z,QHOOK
  inc de
  ld a,(de)
  ld c,a
  inc de
  ld a,(de)
  ld b,a
  ld a,(bc)
  jp prByte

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
; tagStr a string. Changes AF and DE.

tagNum:
  xor a          ; 0, a number
  jr tagSet

tagStr:
  ld a,1         ; 1, a string

tagSet:
  call topPay
  dec de
  ld (de),a
  ret

; LEFT$, RIGHT$ and MID$: the string,
; then one or two checked bytes, each
; in the next slot, then ST_SUB with A
; 0, 1, 2 or 3, as BAZC's code has it.

prSub:
  call strTop
  call comma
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
  call openP
  rst $08        ; DE = the count
  call numWord   ; a number
  call chkByte   ; 0 to 255
  call comma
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
  push hl
  ld hl,(RT_CTX+8)
  ld de,VStkEnd
  ld d,a
  ld a,l
  cp e
  jp z,outMem
  ld (hl),d
  ld a,d
  ld (LastTag),a
  inc hl
  ld d,h
  ld e,l
  inc hl
  inc hl
  inc hl
  inc hl
  ld (RT_CTX+8),hl
  pop hl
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
