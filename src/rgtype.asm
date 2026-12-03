; Range analysis, continued: the types
; of recorded values, from the records
; themselves, and the string functions'
; records. A value's type is its root
; record's: a string step, a string
; element or a function to a string is
; a string; anything else a number.

; The types of the top two values, 1 a
; string and 0 a number: C the last
; one's and B the one before, 0 when
; there is none. A, DE and HL change.

rgTops:
  ld bc,0        ; none yet
  ld a,(RGCOUNT)    ; any?
  or a
  ret z
  dec a          ; the last root
  push af
  call rgType    ; its type
  ld c,a
  pop af         ; the last root
  push bc        ; C kept
  call rgFirst   ; its start
  pop bc
  or a           ; the first?
  ret z          ; then no other
  dec a          ; the root before
  call rgType    ; its type
  ld b,a
  ret

; NZ unless the top A values are all
; numbers. A, BC, DE and HL change.

rgNums:
  ld b,a         ; the count
  ld a,(RGCOUNT)    ; the last root
  dec a

.nmlp:
  push bc        ; the count
  push af        ; this root
  call rgType    ; a string?
  ld c,a
  pop af         ; this root
  push af
  ld a,c
  or a
  jr nz,.nmno    ; yes
  pop af         ; this root
  call rgFirst   ; its start
  dec a          ; the root before
  pop bc         ; the count
  djnz .nmlp
  xor a          ; Z: all numbers
  ret

.nmno:
  pop bc         ; drop them, NZ
  pop bc         ; kept in F
  ret            ; NZ

; A = 1 when the value whose root is
; record A is a string, else 0. HL
; changes.

rgType:
  call rgOp      ; its operation
  cp RG_SVAR     ; a string step?
  jr c,.tynum    ; no
  cp RG_SREL     ; a relation's number
  jr z,.tynum
  cp RG_FN       ; FN's and REG's
  jr z,.tynum
  cp RG_REG
  jr z,.tynum
  cp RG_SFN      ; a function?
  jr nz,.tystr   ; other string steps
  inc hl         ; its token
  ld a,(hl)
  cp $C4         ; STR$
  jr z,.tyis
  cp $C7         ; CHR$ to MID$
  jr c,.tynum    ; else a number
  cp $CB
  jr c,.tyis
  cp $D1         ; STRING$
  jr z,.tyis
  cp 222         ; HEX$
  jr z,.tyis
  jr .tynum      ; the rest numbers

.tystr:
  cp RG_ELG      ; an element?
  jr c,.tyis     ; no: a string
  and $30        ; its kind
  cp $20         ; a string's?
  jr nz,.tynum

.tyis:
  ld a,1         ; a string
  ret

.tynum:
  xor a          ; a number
  ret

; A = the first record of the value
; whose root is record A, from the
; operands each record takes. B, C, DE
; and HL change.

rgFirst:
  ld c,a         ; the record
  ld b,1         ; values still owed

.stlp:
  ld a,c         ; its operands
  call rgArity
  add a,b        ; owed, less the one
  dec a          ; it makes
  ld b,a
  ld a,c         ; the start so far
  ret z          ; all found
  dec c          ; the one before
  jr .stlp

; A = the operands record A takes. DE
; and HL change.

rgArity:
  call rgOp      ; its operation
  ld e,a         ; kept
  cp RG_ELG      ; an element?
  jr c,.arn      ; no
  and $0F        ; its count
  ret

.arn:
  cp RG_SFN      ; a function?
  jr nz,.ar1
  inc hl         ; its count
  inc hl
  ld a,(hl)
  ret

.ar1:
  ld hl,RgOpers  ; by its operation
  ld d,0
  add hl,de      ; E the operation
  ld a,(hl)      ; its operands
  ret

; The operands each operation takes,
; from 0: leaves none, NEG, NOT, ELEM
; and a function of one f32 one, and
; the rest two.

RgOpers:  DB    0,0,0,1,1,2,2,2,2,2
  DB 2,2,2,1,2,2,0,0,2,1,2,0,0,2,2,0
  DB 0,1,0


; REG("name") while recording, with HL
; at the token: a word register is the
; word in the support block, RG_REG; a
; byte one that word AND 255, and the
; carry the flags' AND 1. Status 0.

rgReg:
  call regArg    ; C, B: where, what
  push bc
  ld a,c         ; its address
  call csAddr
  ld a,RG_REG    ; its word
  call rgAdd
  pop bc
  ld a,b         ; a word?
  dec a
  jp z,xpAtomOk  ; done
  ld e,a         ; FFh a byte's mask,
  ld d,0         ; 1 the carry's
  ld a,RG_CONST
  call rgAdd
  ld a,RG_AND    ; AND it
  call rgAdd
  jp xpAtomOk    ; status 0

; FN's closing bracket while recording,
; its cell in XPARCEL: a number
; argument is recorded, RG_FN, and a
; string is TYPE MISMATCH.

rgFn:
  call rgTops    ; C = its type
  ld a,c
  or a           ; a number?
  jp nz,typErr   ; else TYPE MISMATCH
  ld de,(XPARCEL)   ; its cell
  ld a,RG_FN
  call rgAdd     ; recorded
  jp xpCbOk      ; status 0

; The callback at a function's closing
; bracket while recording, the token
; pushed, XPARN its arguments: LEN to
; MID$ by XpSfTab's rules, STRING$,
; HEX$, PEEK, INP, POS, FRE and VARPTR
; of a variable or element are
; recorded, RG_SFN. A wrong count is
; SYNTAX, status 1, a wrong type TYPE
; MISMATCH, and any other function
; status 2.

rgSFn:
  pop af         ; the function
  ld e,a         ; the token
  ld a,(XPARN)   ; the count
  ld d,a
  ld a,e
  cp $D1         ; STRING$?
  jr z,.sfstg
  cp 222         ; HEX$?
  jp z,.sfhex
  cp $DB         ; VARPTR?
  jr z,.sfvp
  call inSet     ; PEEK or INP?
  DB 2,$C2,$CE
  jr z,.sfhex    ; one number
  call inSet     ; POS or FRE?
  DB 2,$B9,$B8
  jr z,.sfone    ; one of either type
  sub $C3        ; LEN to MID$?
  cp 8
  jp nc,xpAunsUp    ; no: status 2
  push de        ; token and count
  ld c,a         ; XpSfTab's row
  ld b,0
  ld hl,XpSfTab
  add hl,bc
  add hl,bc
  ld c,(hl)      ; the string bits
  inc hl
  ld a,d         ; the count
  cp (hl)        ; too few?
  jr c,.sfno
  ld b,(hl)      ; the least
  ld a,e
  cp $CA         ; MID$ takes one more
  jr nz,.sfmx
  inc b

.sfmx:
  ld a,b         ; the most
  cp d           ; too many?
  jr c,.sfno
  ld b,d         ; each argument's type
  call rgArgTy   ; against C's bits
  jp nz,typErr   ; a wrong one
  pop de         ; token and count

.sfput:
  ld a,RG_SFN    ; recorded
  call rgAdd
  jp xpCbOk      ; status 0

.sfno:
  pop de         ; drop them
  jp xpCbsyn     ; status 1, SYNTAX

; STRING$(n, c or c$): n a number.

.sfstg:
  ld a,d         ; two?
  cp 2
  jp nz,xpCbsyn  ; else SYNTAX
  push de
  call rgTops    ; B = n's type
  pop de
  ld a,b
  or a           ; a number?
  jp nz,typErr   ; else TYPE MISMATCH
  jr .sfput

; VARPTR: one argument, a variable or
; an element.

.sfvp:
  ld a,d         ; one?
  dec a
  jp nz,xpCbsyn  ; else SYNTAX
  push de
  ld a,(RGCOUNT)    ; its root
  dec a
  call rgOp
  pop de
  cp RG_LOAD     ; an integer,
  jr z,.sfput
  cp RG_FVAR     ; an f32 or
  jr z,.sfput
  cp RG_SVAR     ; a string variable
  jr z,.sfput
  cp RG_ELEM     ; or an element
  jr z,.sfput
  cp RG_ELG
  jr nc,.sfput
  jp xpCbsyn     ; else SYNTAX

; HEX$, PEEK and INP: one number. POS
; and FRE: one argument of either type,
; which they ignore.

.sfhex:
  ld a,d         ; one?
  dec a
  jp nz,xpCbsyn  ; else SYNTAX
  push de
  call rgTops    ; C = its type
  pop de
  ld a,c
  or a           ; a number?
  jp nz,typErr   ; else TYPE MISMATCH
  jr .sfput

.sfone:
  ld a,d         ; one?
  dec a
  jp nz,xpCbsyn  ; else SYNTAX
  jr .sfput

; Z when the top B values' types match
; C's bits, bit k for argument k, 1 a
; string, the last argument at the top.
; A, BC, DE and HL change.

rgArgTy:
  ld a,c         ; the bits, shifted
  ld e,b         ; so that bit B - 1
  dec e          ; is in bit 0, the
  jr z,.atgo     ; top's

.atsh:
  rrca           ; 8 bits at most
  dec e
  jr nz,.atsh

.atgo:
  ld c,a         ; the expected bits
  ld a,(RGCOUNT)    ; the top root
  dec a

.atlp:
  push bc
  push af
  call rgType    ; this one's type
  pop de         ; D = this root
  pop bc
  xor c          ; against bit 0
  and 1
  ret nz         ; no match
  ld a,c         ; the next bit down
  rlca
  ld c,a
  ld a,d         ; this root
  push bc
  call rgFirst   ; its start
  pop bc
  dec a          ; the root before
  djnz .atlp
  xor a          ; Z: all match
  ret

; With Z, from rgRed: when the last
; record is an f32 literal, negate it
; there: 32768, which is not a word,
; becomes the word -32768, and any
; other has its sign flipped, exactly.
; Then return status 0 to the parser,
; dropping our return; else NZ. Main
; registers change.

rgNeg8:
  ld a,(RGCOUNT)    ; the last record
  dec a
  call rgOp      ; its operation
  cp RG_FLIT     ; an f32 literal?
  ret nz         ; no
  push hl        ; its record
  inc hl         ; its word, its
  ld a,(hl)      ; number in RGPOOL
  add a,a        ; 4 bytes each
  add a,a
  ld hl,RGPOOL   ; its f32 bytes
  call rgIdx
  ld a,(hl)      ; 00 00 00 47 is
  inc hl         ; 32768
  or (hl)
  inc hl
  or (hl)
  inc hl
  jr nz,.n8no    ; a low bit set
  ld a,(hl)      ; the top byte
  cp $47         ; 2^15?
  jr nz,.n8no
  pop hl         ; its record
  ld (hl),RG_CONST  ; a word now,
  inc hl         ; 8000h
  ld (hl),0
  inc hl
  ld (hl),$80
  pop af         ; our return
  jp xpCbOk      ; status 0

.n8no:
  ld a,(hl)      ; its sign flipped
  xor $80
  ld (hl),a
  pop hl         ; drop the record
  pop af         ; our return
  jp xpCbOk      ; status 0

; The array callback while recording,
; entered by JP from xpArray: an
; element record, its word the cell in
; XPARCEL, RG_ELEM for an integer array
; with one subscript, else RG_ELG's.

rgArr:
  ld a,(XPARN)   ; the subscripts
  call rgNums    ; numbers?
  jp nz,typErr   ; no: TYPE MISMATCH
  ld de,(XPARCEL)   ; its cell
  ld a,(XPARN)   ; subscripts
  ld c,a         ; kept
  cp 16          ; 15 at most
  jp nc,xpAunsUp    ; else status 2
  ld a,(XPARKND)    ; its kind
  dec a          ; an integer's?
  jr nz,.ag      ; no: RG_ELG's
  ld a,c         ; one subscript?
  cp 1
  ld a,RG_ELEM   ; an integer element
  jr z,.ag2      ; the range pipeline's

.ag:
  ld a,(XPARKND)    ; 0 f32, 1 integer,
  add a,a        ; 2 string: bits 4-5
  add a,a
  add a,a
  add a,a
  or c           ; the count
  or RG_ELG      ; an element

.ag2:
  call rgAdd     ; record it
  jp xpCbOk      ; status 0
