; BAZ's expressions. A value is in an
; evaluation slot, five bytes as the
; runtime has them: a tag, 0 for a
; number and 1 for a string, then an
; f32 or a string's descriptor. The
; slots are the runtime's arena, from
; VSTK up to context word 8, so the
; string collector sees them. Operators
; take BAZA's priorities, from the
; compiler's XPPTAB, and each operation
; is the runtime call BAZA's code makes,
; so a value comes out the same under
; both. A number's cell is four bytes
; for each slot from VARBASE, a
; string's three from STRBASE.

; Evaluate the expression at HL into a
; new slot. Return HL after it and DE at
; the slot's payload. Main registers
; change.

EXPR:
  ld a,2         ; words preferred
  ld (LASTTAG),a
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

; DE = the top slot's payload. Only DE
; changes.

TOPPAY:
  ld de,(RT_CTX+8)
  dec de         ; back four bytes
  dec de
  dec de
  dec de
  ret

; A = the top slot's tag. Only AF
; changes.

TOPTAG:
  push hl
  ld hl,(RT_CTX+8)
  ld a,l
  sub 5          ; back five bytes
  ld l,a
  jr nc,TTHAVE
  dec h

TTHAVE:
  ld a,(hl)      ; the tag
  pop hl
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

; Look the operator up: \ is 5Ch, +
; to OR are AAh to B0h in a row, XOR
; DCh and MOD DDh. A byte below AAh but
; \, as the ends of a statement or an
; expression are, is found at once.

OPTABLE:
  cp $AA         ; below + ?
  jr c,OPTLOW
  cp $B1         ; past OR?
  jr nc,OPTHIGH
  push hl
  sub $AA        ; 0 to 6
  ld l,a
  ld h,0
  ld bc,OPPRI
  add hl,bc
  ld a,(hl)      ; its priority
  pop hl
  ret

OPTLOW:
  cp $5C         ; \ ?
  ld a,122       ; its priority
  ret z
  xor a          ; not an operator
  ret

OPTHIGH:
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
; are BAZA's. Main registers change,
; but HL.

APPLY:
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
  jr nz,APMIX
  cp 2           ; two words?
  jp z,APINT
  or a           ; numbers?
  jr z,APNUM
  ld a,b
  cp $E0         ; a relation?
  jr nc,APSCMP
  cp $AA         ; + joins
  jp nz,TYPEERR
  call ST_CAT    ; the left joined
  pop hl
  ret

APSCMP:
  and 7          ; the mask
  call ST_CMP    ; -1 or 0, tagged
  pop hl
  ret

; A word and an f32 are both made f32.
; A string with a number is TYPE
; MISMATCH.

APMIX:
  cp 1           ; a string left?
  jp z,TYPEERR
  ld a,c
  cp 1           ; or right?
  jp z,TYPEERR

; Make both f32, then as two numbers.
; APINT comes here when words will not
; do, so the result is the f32 one.

APTOF:
  call SLOTF32   ; the left
  ex de,hl
  call SLOTF32   ; the right
  ex de,hl

APNUM:
  xor a          ; an f32 comes out
  ld (LASTTAG),a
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
  jp z,PRINT16
  cp BZNUM       ; a number as text
  jp z,PRTEXT
  cp BZSTR       ; a string
  jp z,PRSTR
  cp BZVAR       ; an f32 variable
  jp z,PRVAR
  cp BZVAR+1     ; an integer one
  jp z,PRIVAR
  cp BZVAR+2     ; a string one
  jp z,PRSVAR
  cp BZVAR+6     ; an array
  jp c,PRARR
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
  jp z,PRPEEK    ; PEEK
  cp $CB         ; LEN to MID$
  jp c,PRSFN

PRNOMF:
  cp $B8         ; FRE
  jp z,PRFRE
  cp $B9         ; POS
  jp z,PRPOS
  cp $CE         ; INP
  jp z,PRINP
  cp $A5         ; FN
  jp z,PRFN
  cp 222         ; HEX$, DEh
  jp z,PRHEX
  cp $DB         ; VARPTR
  jp z,PRVPTR
  cp $D9         ; REG
  jp z,PRREG
  cp $D3         ; ERR
  jp z,PRERR
  cp $D4         ; ERL
  jp z,PRERL
  cp $D1         ; STRING$
  jp z,PRSTG
  cp $CD         ; INKEY$
  jp z,PRKEY
  cp $80         ; another keyword
  jp nc,NOTIMPL
  jp SYNERR      ; nothing else

; A whole number: its word in a new
; slot, tagged a word, or an f32 when
; the value before it is an f32, as in
; K + 1, which would only make it f32
; later.

PRINT16:
  inc hl         ; the word
  ld a,(LASTTAG)
  or a           ; after an f32?
  jr z,PRI16F
  call NEWWORD   ; DE = the slot
  ldi            ; copied
  ldi
  ret

PRI16F:
  call NEWNUM    ; DE = the slot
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
  call NEWNUM    ; DE = the slot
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

; A string in the program: a descriptor
; for its bytes where they lie, which
; never move.

PRSTR:
  inc hl         ; its length
  call NEWSTR    ; DE = the slot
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

PRVAR:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  call NEWNUM    ; DE = a slot
  ld bc,4
  ldir           ; the value
  pop hl
  ret

; An integer variable: its word.

PRIVAR:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld a,(LASTTAG)
  or a           ; after an f32?
  jr z,PRIVF
  call NEWWORD   ; DE = a slot
  ldi            ; the word
  ldi
  pop hl
  ret

PRIVF:
  call NEWNUM    ; DE = a slot
  call I16F32    ; exactly
  pop hl
  ret

; A string variable: its descriptor.

PRSVAR:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call STRCELL   ; HL = its cell
  call NEWSTR    ; DE = a slot
  ld bc,3
  ldir           ; the descriptor
  pop hl
  ret

; An array's element: the subscripts,
; then the array module's AR_GET, as
; BAZA's code calls it, which loads the
; element into the first subscript's
; slot. An integer element is copied
; there as a word, from AR_ADR.

PRARR:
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
  call SUBS      ; B, DE = the first
  pop af
  ex (sp),hl     ; HL = the cell
  push af
  push de        ; the first slot
  call ELSIZE    ; C = the size
  ld a,c
  cp 2           ; an integer?
  jr z,PRAINT
  call AR_GET    ; into the first
  jr PRAGOT

PRAINT:
  call AR_ADR    ; HL = the element
  pop de
  push de
  ldi            ; its word
  ldi

PRAGOT:
  pop de
  pop af         ; the kind
  ld hl,4
  add hl,de      ; past the first
  ld (RT_CTX+8),hl
  ex de,hl
  dec hl         ; its tag
  ld (hl),0      ; 0, an f32
  or a
  jr z,PRAOK
  ld (hl),2      ; 2, a word
  dec a
  jr z,PRAOK
  ld (hl),1      ; 1, a string

; The last made, for PRINT16.

PRAOK:
  ld a,(hl)
  ld (LASTTAG),a

  pop hl         ; the source
  ret

; The size of an element of kind A, 0
; to 2, in C: 4 for an f32, 2 for an
; integer and 3 for a string. Only AF
; and C change.

ELSIZE:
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

SUBS:
  ld a,(hl)
  cp '('         ; the bracket
  jp nz,SYNERR
  ld b,0         ; none yet

SUBLOOP:
  inc hl         ; past ( or ,
  push bc
  rst $08        ; DE = the subscript
  call TOPTAG
  cp 2           ; a word?
  jr nz,SUBF32
  inc de
  ld a,(de)      ; its high byte
  dec de
  rla            ; not negative:
  jr nc,SUBWORD  ; as it is

SUBF32:
  rst $10        ; a number
  push hl
  ex de,hl
  call AR_SUB    ; a word, in place
  pop hl

SUBWORD:
  pop bc
  inc b          ; one more
  ld a,(hl)
  cp ','         ; another?
  jr z,SUBLOOP
  call CLOSE     ; the ) after them
  push hl
  call TOPPAY    ; DE = the last
  ex de,hl
  ld de,-5       ; back a slot
  ld a,b         ; the count

SUBBACK:
  dec a          ; at the first?
  jr z,SUBDONE
  add hl,de      ; back one
  jr SUBBACK

SUBDONE:
  ex de,hl       ; DE = the first
  pop hl
  ret

; A bracketed expression.

PRBRACK:
  inc hl         ; past (
  rst $08        ; inside it

; Expect ) at HL and step past it.

CLOSE:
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
  call TOPTAG
  cp 2           ; a word?
  jr nz,PRMF32
  call INEG      ; negated, unless
  ret nc         ; it is -32768

PRMF32:
  rst $10        ; a number
  xor a          ; negate
  jr PRUNA

PRPLUS:
  inc hl         ; past +
  ld c,125
  call EXPRP
  jp NUMWORD     ; a number

; NOT and its operand, below the
; relations, so NOT A=B is NOT (A=B).

PRNOT:
  inc hl         ; past NOT
  ld c,90        ; NOT's priority
  call EXPRP     ; DE = the operand
  call TOPTAG
  cp 2           ; a word?
  jp z,INOT      ; its bits turned
  rst $10        ; a number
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
  call TOPPAY    ; DE = it
  rst $10        ; an f32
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
  call FNARG     ; DE = a number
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
  call FNARG     ; DE = a number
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

; The bracketed number of a function:
; return DE at it, HL after ). B
; survives. Main registers change.

FNARG:
  inc hl         ; past the token
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  push bc
  call PRBRACK   ; DE = the argument
  pop bc

; The top slot must be a number, DE at
; it. A word is made an f32 in place.
; Only AF changes.

NUMTOP:
  call TOPTAG
  or a           ; an f32?
  ret z
  cp 2           ; a word?
  jp nz,TYPEERR

; Make the top slot an f32 if it is a
; word. Returns A zero. Only AF
; changes.

TOPF32:
  push de
  push hl
  call TOPPAY    ; DE = its payload
  ex de,hl
  call SLOTF32   ; made f32
  pop hl
  pop de
  xor a          ; A zero
  ret

; The top slot must be a number, an f32
; or a word, left as it is. Only AF
; changes.

NUMWORD:
  call TOPTAG
  or a           ; an f32?
  ret z
  cp 2           ; a word?
  ret z
  jp TYPEERR

; A = the top slot's tag, 0 or 1, a word
; made an f32 first. Only AF changes.

NUMTAG:
  call TOPTAG
  cp 2           ; a word?
  ret nz
  jr TOPF32

; Make the slot whose payload is at HL
; an f32 if it is a word. Only AF
; changes.

SLOTF32:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  ret nz
  push bc        ; kept
  push de
  push hl
  dec hl
  ld (hl),0      ; an f32 now
  inc hl
  ld d,h
  ld e,l         ; in place
  call I16F32    ; exactly
  pop hl
  pop de
  pop bc
  ret

; The top slot must be a string. Only
; AF changes.

STRTOP:
  call TOPTAG
  dec a          ; a string?
  ret z
  jp TYPEERR

; LEN, STR$, VAL, ASC, CHR$, LEFT$,
; RIGHT$ and MID$, C3h to CAh, as BAZA's
; code calls the string module.

PRSFN:
  ld b,a         ; the function
  inc hl
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  inc hl
  push bc
  rst $08        ; DE = the first
  pop bc
  ld a,b
  cp $C8         ; LEFT$ to MID$
  jp nc,PRSUB
  call CLOSE     ; one argument
  ld a,b
  cp $C3         ; LEN
  jr z,PRLEN
  cp $C6         ; ASC
  jr z,PRASC
  cp $C4         ; STR$
  jr z,PRSTRS
  cp $C5         ; VAL
  jr z,PRVAL

; CHR$: a checked byte, then the string.

  call NUMWORD   ; a number
  call CHKBYTE   ; 0 to 255
  push hl
  ex de,hl       ; HL = the slot
  call ST_CHR
  pop hl
  jr TAGSTR      ; now a string

PRLEN:
  call STRTOP
  push hl
  ex de,hl
  call ST_LEN    ; its length
  pop hl
  jr TAGNUM      ; now a number

PRASC:
  call STRTOP
  push hl
  ex de,hl
  call ST_ASC    ; its first byte
  pop hl
  jr TAGNUM

; STR$: the number as PRINT writes it,
; less the space after, made a string.

PRSTRS:
  rst $10
  push hl
  push de        ; the slot
  ex de,hl
  call F32FMT    ; HL text, B length
  pop de
  call ST_MAKE   ; into the slot
  pop hl
  jr TAGSTR

; VAL: the string's bytes parsed, with
; plain ASCII signs.

PRVAL:
  call STRTOP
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
; TAGSTR a string. Only AF changes.

TAGNUM:
  xor a          ; 0, a number
  jr TAGSET

TAGSTR:
  ld a,1         ; 1, a string

TAGSET:
  push hl
  push af
  ld hl,(RT_CTX+8)
  ld a,l
  sub 5          ; the top's tag
  ld l,a
  jr nc,TSHAVE
  dec h

TSHAVE:
  pop af
  ld (hl),a      ; set
  pop hl
  ret

; LEFT$, RIGHT$ and MID$: the string,
; then one or two checked bytes, each
; in the next slot, then ST_SUB with A
; 0, 1, 2 or 3, as BAZA's code has it.

PRSUB:
  call STRTOP
  ld a,(hl)
  cp ','         ; its count follows
  jp nz,SYNERR
  inc hl
  push bc
  rst $08        ; DE = the count
  call NUMWORD   ; a number
  call CHKBYTE
  pop bc
  ld c,1         ; one count so far
  ld a,(hl)
  cp ','         ; a second?
  jr nz,PRSONE
  ld a,b
  cp $CA         ; only MID$ has one
  jp nz,SYNERR
  inc hl
  push bc
  rst $08        ; DE = the length
  call NUMWORD   ; a number
  call CHKBYTE
  pop bc
  inc c          ; two counts

PRSONE:
  call CLOSE
  push hl
  push bc
  ld a,b
  sub $C8        ; 0, 1 or 2
  cp 2           ; MID$?
  jr nz,PRSOP
  ld a,c
  cp 2           ; with a length: 2
  ld a,2
  jr z,PRSOP
  inc a          ; without: 3

PRSOP:
  push af
  ld hl,(RT_CTX+8)
  ld de,-5       ; back a slot
  add hl,de
  dec c          ; one count?
  jr z,PRSSTR
  add hl,de      ; past two slots

PRSSTR:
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
  call nz,DROPSLOT
  rst $20        ; the counts freed
  pop hl
  ret

; STRING$(count, character): the count a
; checked byte, the character one too
; or a string. ST_SUB's neighbour
; ST_STG makes it in the count's slot.

PRSTG:
  inc hl         ; past STRING$
  ld a,(hl)      ; what follows
  cp '('         ; its bracket
  jp nz,SYNERR
  inc hl
  rst $08        ; DE = the count
  call NUMWORD   ; a number
  call CHKBYTE   ; 0 to 255
  ld a,(hl)
  cp ','         ; then the other
  jp nz,SYNERR
  inc hl         ; past ,
  push de        ; the count's slot
  rst $08        ; DE = the character
  call NUMTAG
  or a           ; a number?
  push af
  call z,CHKBYTE
  call CLOSE
  pop af         ; its tag
  pop bc         ; the count's slot
  push hl
  ld h,b
  ld l,c         ; HL = the count
  call ST_STG    ; A 0 number, 1 text
  rst $20        ; the character
  pop hl
  jp TAGSTR

; INKEY$: the next key, or "".

PRKEY:
  inc hl         ; past INKEY$
  call NEWSTR    ; DE = the slot
  push hl
  call ST_KEY
  pop hl
  ret

; Make the number in the slot at DE a
; checked byte: a word as it is, an f32
; by F32I16 in place, then ILLEGAL
; QUANTITY unless its high
; byte is 0, as BAZA's code does. DE
; and HL survive.

CHKBYTE:
  dec de
  ld a,(de)      ; its tag
  inc de
  cp 2           ; a word already?
  jr z,CHKWORD
  push hl
  push de
  ld h,d
  ld l,e         ; in place
  call F32I16
  pop de
  pop hl

CHKWORD:
  inc de
  ld a,(de)      ; the high byte
  dec de
  or a           ; above 255?
  ret z
  jp QHOOK       ; ILLEGAL QUANTITY

; Take a new slot, a number's or with
; NEWSTR a string's: DE = its payload,
; context word 8 past it. Too many is
; OUT OF MEMORY. Only AF and DE change.

NEWNUM:
  xor a          ; tag 0
  jr NEWSLOT

NEWSTR:
  ld a,1         ; tag 1
  jr NEWSLOT

NEWWORD:
  ld a,2         ; tag 2, a word

; Take a new slot tagged A.

NEWSLOT:
  ld de,(RT_CTX+8)
  push hl
  ld hl,VSTKEND
  or a           ; clear borrow
  sbc hl,de      ; room for one?
  pop hl
  jp z,OUTMEM    ; no room
  ld (de),a      ; the tag
  ld (LASTTAG),a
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
; A, or with STRCELL the string cell.
; Only AF and HL change.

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

STRCELL:
  push de
  ld l,a         ; the slot
  ld h,0
  ld d,h
  ld e,l
  add hl,hl      ; times three
  add hl,de
  ld de,(STRBASE)
  add hl,de      ; its cell
  pop de
  ret

; Free the top slot. Only AF and DE
; change.

DROPSLOT:
  ld de,(RT_CTX+8)
  push hl
  ld hl,-5       ; back five bytes
  add hl,de
  ld (RT_CTX+8),hl
  pop hl
  ret

; The priorities of + - * / ^ AND and
; OR, AAh to B0h.

OPPRI:    DB    119,119,123,123
          DB    127,80,70
LASTTAG:  DB    0
VARBASE:  DW    0
STRBASE:  DW    0
VSTK:     DS    160
VSTKEND:
