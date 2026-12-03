; Range analysis for compound integer
; expressions: the BAZC port of
; tools/range-pipeline.mjs, without its
; interval guard. PIPE.ASM has the
; parser record a value in reverse
; Polish order; when every step is an
; integer, the recording is rewritten,
; each step given a range descriptor and
; code chosen from those ranges.

; A record is an operation byte and a
; word: a literal's value, or for a
; load the source of its name. The
; workspace and RG_MAX are in WORK.ASM.

; Values first, then the unary
; operations, then the binary ones from
; RG_ADD, which the emitter relies on.
; A relation's word is its mask: 1
; greater, 2 equal, 4 less.

RG_LOAD   EQU   1
RG_CONST  EQU   2
RG_NEG    EQU   3
RG_NOT    EQU   4
RG_ADD    EQU   5
RG_SUB    EQU   6
RG_MUL    EQU   7
RG_IDIV   EQU   8
RG_REL    EQU   9
RG_AND    EQU   10
RG_OR     EQU   11
RG_XOR    EQU   12

; An element comes after the binary
; operations, so a leaf just before it
; is its operand, taken by the step as
; a binary step takes its right one,
; but it has one operand. Its word is
; the array's cell.

RG_ELEM   EQU   13
RG_MOD    EQU   14

; / at the root of an integer store,
; with integer operands: rounded down,
; as the store rounds the f32 quotient.

RG_IFDV   EQU   15

; Any other element, of an f32 array or
; of more than one subscript, is RG_ELG
; plus 16 times its kind, 0 for f32 or
; 1 for an integer, plus its subscript
; count, and its word the array's cell.
; Two integer subscripts, RG_E2, are
; also integer code's: AR_TWO's.

RG_ELG    EQU   $40
RG_E2     EQU   RG_ELG+$12

; The f32 steps: an f32 variable, its
; word the source of its name, a literal
; that is not a word, its word its
; number in RGPOOL's f32 bytes, and /.

RG_FVAR   EQU   16
RG_FLIT   EQU   17
RG_FDIV   EQU   18

; A function of one f32, its word the
; token: SGN, INT, ABS, SQR to ATN.
; Then ^.

RG_FFUN   EQU   19
RG_FPOW   EQU   20

; Strings: a variable, its word the
; source of its name; a literal, its
; word the source of its opening quote;
; +; a relation, its word the mask;
; INKEY$; and a function of strings or
; to a string, its word the token and,
; in the high byte, its argument count.

RG_SVAR   EQU   21
RG_SLIT   EQU   22
RG_SCAT   EQU   23
RG_SREL   EQU   24
RG_SKEY   EQU   25
RG_SFN    EQU   26

; FN, its word the function's cell: one
; number to a number.

RG_FN     EQU   27

; REG's register, its word the address
; of its word in the support block.

RG_REG    EQU   28


; A descriptor's low byte is the width
; in bits 0-5, 40h when the value may
; be negative and 80h for a whole
; number. Its high byte has 1 for a
; power of two and 80h when the step
; checks for ILLEGAL QUANTITY.

; The parser's value callback while
; recording, entered by JP from xpAtom
; with HL and B at the value. A
; numeric literal, an integer or f32
; scalar or an integer element is
; recorded, status 0 with HL and B
; after it. A literal too large is
; status 4, OVERFLOW; anything else is
; status 2, which stops the parse.

rgAtom:
  ld a,(hl)      ; its first byte
  cp 34          ; a string literal?
  jr z,.slit
  cp $CD         ; INKEY$?
  jr z,.skey
  cp $D3         ; ERR?
  jr z,.serr
  cp $D4         ; ERL?
  jr z,.serr
  cp $A5         ; FN opens as an
  jp z,xpAFn     ; array does
  cp $D9         ; REG?
  jp z,rgReg
  cp $C4         ; STR$ is a function
  jr z,.dcl      ; here, not STR$(V%)
  call nlMark    ; A = 0: a literal
  or a           ; a literal?
  jr nz,.name
  call xpATail   ; keep the tail
  call nlWord    ; DE = 0 to 32767
  jr c,.flit     ; else its f32 bytes
  ld a,RG_CONST  ; a literal record
  jr .put        ; record it

.name:
  cp 2           ; not a literal?
  jr nz,.ovr     ; too large
  push hl        ; the name's source
  call nameKey   ; A = its kind
  jr c,.nop      ; not a name
  or a           ; an f32?
  jr z,.fvar
  dec a          ; an integer?
  jr nz,.svar    ; no: a string
  ld a,(hl)      ; after the name
  cp '('         ; an element?
  jp z,.elem
  pop de         ; DE = its source
  push de        ; kept
  call xpATail   ; keep the tail
  pop de         ; its source again
  ld a,RG_LOAD   ; a load record

.put:
  call rgAdd     ; record it
  jp xpAtomOk    ; status 0

.nop:
  pop de         ; drop the source

.no:
  jp xpAunsUp    ; status 2

; A string literal, INKEY$, or a string
; scalar or element.

.slit:
  push hl        ; the quote
  call qLit      ; HL after it
  call xpATail   ; keep the tail
  pop de         ; its source
  ld a,RG_SLIT   ; a string literal
  jr .put

.skey:
  push hl        ; the token
  inc hl         ; past it
  call xpATail   ; keep the tail
  pop de         ; its source
  ld a,RG_SKEY   ; INKEY$
  jr .put

; ERR and ERL: functions of no
; arguments, RG_SFN.

.serr:
  ld e,a         ; the token
  ld d,0         ; no arguments
  push de
  inc hl         ; past it
  call xpATail   ; keep the tail
  pop de         ; the word
  ld a,RG_SFN    ; a function
  jr .put

.dcl:
  ld a,6         ; declined
  jp xpCbRet

.ovr:
  ld a,4         ; OVERFLOW
  jp xpCbRet

.svar:
  ld a,(hl)      ; after the name
  cp '('         ; an element?
  ld a,2         ; of a string array
  jr z,.elk
  pop de         ; DE = its source
  push de        ; kept
  call xpATail   ; keep the tail
  pop de         ; its source again
  ld a,RG_SVAR   ; a string variable
  jr .put

; An f32 scalar.

.fvar:
  ld a,(hl)      ; after the name
  cp '('         ; an element?
  ld a,0         ; of an f32 array
  jr z,.elk
  pop de         ; DE = its source
  push de        ; kept
  call xpATail   ; keep the tail
  pop de         ; its source again
  ld a,RG_FVAR   ; an f32 load
  jr .put

; A literal that is not a word: its f32
; bytes, from NlValue, go to RGPOOL,
; eight at most, and its word is their
; number.

.flit:
  ld a,(RGK)     ; literals so far
  cp 8           ; room?
  jp nc,cplxErr  ; else too complex
  ld e,a         ; its number
  inc a
  ld (RGK),a     ; one more
  ld a,e         ; its number
  add a,a        ; 4 bytes each
  add a,a
  ld hl,RGPOOL   ; its place
  call rgIdx
  push de        ; its number
  ex de,hl       ; DE = its place
  ld hl,NlValue  ; the f32 bytes
  ld bc,4
  ldir           ; kept
  pop de         ; its number
  ld d,0
  ld a,RG_FLIT   ; an f32 literal
  jp .put

; An element of a numeric array opens
; its bracket as xpAOpen does, DE its
; name's key, A its kind, with the
; array module and the conversions
; selected. rgArr records it.

.elem:
  ld a,1         ; an integer array

.elk:
  ld (XPAKIND),a    ; its kind
  pop af         ; drop the source
  push de        ; its key
  push hl        ; at the bracket
  call setArr    ; the array module
  ld a,64+8+4    ; conversions, floor
  call xpSelect  ; and slots
  pop hl         ; at the bracket
  pop de         ; its key
  jp xpAOpen     ; status 5

; The operation callback while
; recording, entered by JP from
; xpReduce with the operator in XPGOP.
; Negation, NOT, + - * / ^ \ MOD, a
; relation, AND, OR, XOR and the
; functions of one f32 are recorded,
; status 0, and anything else is 2. An
; operand of the wrong type is TYPE
; MISMATCH.

rgRed:
  ld a,(XPGOP)   ; the operator
  cp $D0         ; negation?
  call z,rgNeg8  ; of 32768: -32768
  ret z          ; recorded so
  call rgTops    ; B, C: the types
  ld a,(XPGOP)   ; the operator
  cp $E1         ; a relation?
  jr c,.rcat     ; no
  and 7          ; its mask
  ld e,a         ; as the word
  ld d,0         ; its high byte
  ld a,c         ; the right's type
  cp b           ; the left's?
  jp nz,typErr   ; mixed: TYPE MISMATCH
  or a           ; two strings?
  ld a,RG_REL    ; numbers
  jr z,.rput
  ld a,RG_SREL   ; strings
  jr .rput

.rcat:
  cp $AA         ; +?
  jr nz,.rnum    ; no
  ld a,c         ; the right's type
  and b          ; and the left's
  ld a,RG_SCAT   ; two strings
  jr nz,.rput

.rnum:
  ld a,c         ; the top a string?
  or a
  jp nz,typErr   ; TYPE MISMATCH
  ld a,(XPGOP)   ; the operator
  cp $D0         ; unary: the top one
  jr z,.rf0      ; alone
  cp $A8         ; NOT
  jr z,.rf0
  cp $B4         ; functions of one
  jr c,.rbin
  cp $C2
  jr c,.rf0

.rbin:
  ld a,b         ; the left a string?
  or a
  jp nz,typErr   ; TYPE MISMATCH
  ld a,(XPGOP)   ; the operator

.rf0:
  cp $B4         ; SGN to ABS?
  jr c,.rtab
  cp $B7
  jr c,.rfun     ; yes
  cp $BA         ; SQR to ATN?
  jr c,.rtab
  cp $C2
  jr nc,.rtab    ; no

.rfun:
  ld e,a         ; the token
  ld d,0         ; as the word
  ld a,RG_FFUN   ; a function
  jr .rput

.rtab:
  ld hl,RgOps    ; its records
  ld b,12        ; operators

.rloop:
  cp (hl)        ; this one?
  inc hl         ; past its ID
  jr z,.rhit
  inc hl         ; past its record
  djnz .rloop    ; the next pair
  jr .rno        ; none of them

.rhit:
  ld a,(hl)      ; its record

.rput:
  call rgAdd     ; append it
  jp xpCbOk      ; status 0

.rno:
  jp xpAunsUp    ; status 2

RgOps:    DB    $D0,RG_NEG,$A8,RG_NOT
  DB $AA,RG_ADD,$AB,RG_SUB,$AC,RG_MUL
  DB $5C,RG_IDIV,175,RG_AND,$B0,RG_OR
  DB $DC,RG_XOR,$DD,RG_MOD,$AD,RG_FDIV
  DB $AE,RG_FPOW

; Append record A with word DE, carry
; clear. RGRECS full is FORMULA TOO
; COMPLEX. Main registers but DE change.

rgAdd:
  ld c,a         ; the operation
  ld a,(RGCOUNT)    ; records so far
  cp RG_MAX      ; full?
  jp nc,cplxErr  ; too complex
  inc a          ; one more
  ld (RGCOUNT),a    ; one more
  dec a          ; its index
  call rgRec     ; HL = the new one
  ld (hl),c      ; the operation
  inc hl         ; its word
  ld (hl),e      ; its word
  inc hl         ; then its high
  ld (hl),d
  or a           ; carry clear
  ret

; HL = record A. BC and DE survive; A
; changes.

rgRec:
  ld l,a         ; the index
  add a,a        ; twice
  add a,l        ; 3 bytes each
  ld hl,RGRECS   ; the records
  jr rgIdx       ; plus 3A

; HL = descriptor A. BC and DE
; survive; A changes.

rgFct:
  add a,a        ; 2 bytes each
  ld hl,RGFACT   ; the descriptors
  jr rgIdx       ; plus 2A

; A = START of step A, with HL at it,
; through rgStAd. BC and DE survive.

rgStA:
  call rgStAd    ; its place
  ld a,(hl)      ; where it starts
  ret

; HL = step A's place in RGSTART.
; BC and DE survive; A changes.

rgStAd:
  ld hl,RGSTART  ; the starts
  jr rgIdx       ; plus A

; HL += A. A changes.

rgIdx:
  add a,l        ; the low byte
  ld l,a
  ret nc         ; no carry: done
  inc h          ; carry into H
  ret

; A = the operation of record A, 0 past
; the last, and HL at the record. BC
; and DE survive.

rgOp:
  push bc        ; kept
  ld b,a         ; the index
  call rgRec     ; HL at it
  ld a,(RGCOUNT)    ; the count
  sub b          ; records from it
  ld a,0         ; past the last
  jr c,.opx      ; past the last
  jr z,.opx      ; just past it
  ld a,(hl)      ; its operation

.opx:
  pop bc         ; back
  ret

; DE = the word of record A. HL
; changes.

rgValA:
  call rgRec     ; HL at it
  inc hl         ; its word
  ld e,(hl)      ; its low byte
  inc hl         ; its high byte
  ld d,(hl)
  ret

; Fill RGSTART for the records: a load
; or literal starts itself, negation,
; NOT and an element where the operand
; does, and a binary
; operation where its left one does,
; which ends just before its right
; one's start. Main registers change.

rgStarts:
  ld c,0         ; the step

.slp:
  ld a,(RGCOUNT)    ; the count
  cp c           ; all done?
  ret z          ; all done
  ld a,c         ; this step
  call rgRec     ; its record
  ld e,(hl)      ; its operation
  ld b,c         ; a value starts itself
  ld a,e         ; its operation
  cp RG_NEG      ; a value?
  jr c,.sput
  ld a,c         ; the step before
  dec a
  call rgStA     ; its last operand's
  ld b,a         ; its start
  ld a,e         ; the operation
  cp RG_ADD      ; unary?
  jr c,.sput     ; the operand's
  cp RG_ELEM     ; an element?
  jr z,.sput     ; the operand's
  ld a,b         ; the right's start
  dec a          ; the left one's end
  call rgStA     ; where left starts
  ld b,a         ; for this step

.sput:
  ld a,c         ; this step
  call rgStAd    ; its place
  ld (hl),b      ; its start
  inc c          ; the next
  jr .slp        ; and on

; The subscript callback while
; recording, entered by JP from
; xpSubCv: a subscript needs nothing.

rgSub:
  jp xpCbOk      ; status 0

; Apply the keyhole rules until none
; fits, in tools/range-pipeline.mjs's
; order: at each position from the
; first, each window rule, and when
; none fits, a leading constant moves
; right. Main registers change.

rgRewr:
  ld c,0         ; the position

.rwpos:
  ld a,(RGCOUNT)    ; the count
  cp c           ; past the last?
  jr z,.rword    ; no window rule
  ld a,c         ; this position
  push bc        ; kept
  call rgTry     ; carry: changed
  pop bc         ; back
  jr c,rgRewr    ; start again
  inc c          ; the next one
  jr .rwpos      ; and on

.rword:
  call rgReord   ; carry: changed
  jr c,rgRewr    ; changed: again
  ret

; Copy the four records from position
; A, zeros past the last, to RGW. Main
; registers change.

rgWin:
  ld (RGPOS),a   ; the position
  ld hl,RGW      ; the window
  ld b,12        ; bytes

.wclr:
  ld (hl),0      ; cleared
  inc hl         ; the next byte
  djnz .wclr
  ld a,(RGPOS)   ; the position
  ld b,a         ; into B
  ld a,(RGCOUNT)    ; the count
  sub b          ; records left
  cp 4           ; four or more?
  jr c,.wn       ; fewer left
  ld a,4         ; at most four

.wn:
  ld c,a         ; records
  add a,a        ; twice
  add a,c        ; their bytes
  ld c,a         ; bytes
  ld b,0         ; high byte zero
  ld a,(RGPOS)   ; the position
  call rgRec     ; HL at it
  ld de,RGW      ; the window
  ldir           ; the window
  ret

; Try the window rules at position A.
; Carry when one rewrote the records.
; Main registers change.

rgTry:
  call rgWin     ; the window
  ld a,(RGW)     ; the first step
  cp RG_NEG      ; a negation?
  jr z,.tnn
  cp RG_REL      ; a relation?
  jr z,.trn
  cp RG_CONST    ; the rest start with
  jr nz,.tno     ; a constant
  ld de,(RGW+1)  ; its value
  ld a,(RGW+3)   ; the next step
  cp RG_NEG      ; C NEG?
  jr z,.tfn
  cp RG_CONST    ; C C op?
  jr z,.tfold
  cp RG_ADD      ; C +?
  jr z,.tadd
  cp RG_SUB      ; C -?
  jp z,.tsub
  cp RG_MUL      ; C *?
  jp z,.tmul
  cp RG_IDIV     ; C \?
  jp z,.tdiv

.tno:
  or a           ; no change
  ret

; NEG NEG cancels.

.tnn:
  ld a,(RGW+3)   ; the second step
  cp RG_NEG      ; a second?
  jr nz,.tno

.tdrop:
  ld bc,2*256    ; two out, none in
  jp rgSplice    ; drop them

; REL NOT is the opposite relation,
; whose mask is 7 less this one's.

.trn:
  ld a,(RGW+3)   ; the next step
  cp RG_NOT      ; NOT?
  jr nz,.tno
  ld a,(RGW+1)   ; the mask
  cpl            ; 7 less it, as
  and 7          ; masks are 1 to 6
  ld e,a         ; the new mask
  ld d,0         ; its high byte
  ld a,RG_REL    ; a relation
  ld (RGNEW),a   ; its record
  ld (RGNEW+1),de   ; its mask
  ld bc,2*256+1  ; two out, one in
  jp rgSplice    ; replace them

; C NEG is -C, when that is a word.

.tfn:
  call rgNegW    ; DE = -C
  jr c,.tno      ; -32768
  ld bc,2*256+1  ; two out, one in

; RGNEW's first record is constant DE.
; Replace B records at RGPOS by C from
; RGNEW.

.put1:
  ld a,RG_CONST  ; a constant
  ld (RGNEW),a   ; its record
  ld (RGNEW+1),de   ; its value
  jp rgSplice    ; replace them

; C C op is one constant, when the
; result is a word and a \ divides by a
; positive power of two.

.tfold:
  ld a,(RGW+6)   ; the operation
  ld hl,(RGW+4)  ; the right one
  ex de,hl       ; HL = left, DE = right
  call rgArith   ; fold them
  jr c,.tno      ; not a word
  ex de,hl       ; DE = the result
  ld bc,3*256+1  ; three out, one in
  jr .put1       ; write it

; C + drops a zero, else merges.

.tadd:
  ld a,d         ; C is zero?
  or e           ; + 0?
  jr z,.tdrop
  ld a,RG_ADD    ; merge additions

; C op C op is one C op for + and *,
; and for \, whose divisors multiply,
; when the result is a word. A is op.

.tmrg:
  ld hl,RGW+9    ; the fourth step
  cp (hl)        ; the same op again?
  jr nz,.tno
  ld b,a         ; the operation
  ld a,(RGW+6)   ; the third step
  cp RG_CONST    ; after a constant?
  jr nz,.tno
  ld hl,(RGW+7)  ; the second one
  ld a,b         ; the operation
  cp RG_IDIV     ; a quotient?
  jr nz,.tmg2
  bit 7,h        ; a positive divisor?
  jr nz,.tno     ; negative
  ld a,h         ; zero?
  or l
  jr z,.tno      ; zero divisor
  ld a,RG_MUL    ; divisors multiply

.tmg2:
  push bc        ; kept
  call rgArith   ; HL = the merged one
  pop bc         ; back
  jp c,.tno      ; past a word
  ex de,hl       ; DE = the result
  ld a,b         ; the operation
  ld (RGNEW+3),a    ; its operation
  ld bc,4*256+2  ; four out, two in
  jr .put1       ; write them

; C - drops a zero, else is -C +.

.tsub:
  ld a,d         ; C is zero?
  or e           ; - 0?
  jp z,.tdrop
  call rgNegW    ; DE = -C
  jp c,.tno      ; -32768
  ld a,RG_ADD    ; becomes +
  ld (RGNEW+3),a    ; the second record
  ld bc,2*256+2  ; two out, two in
  jr .put1       ; write them

; C * drops a one, makes -1 a negation
; and else merges.

.tmul:
  ld a,d         ; the high byte
  or a           ; zero?
  jr nz,.tmn     ; not one
  ld a,e         ; the low byte
  dec a          ; * 1?
  jp z,.tdrop    ; drop * 1

.tmn:
  ld a,d         ; FFFFh when -1
  and e
  inc a          ; * -1?
  ld a,RG_MUL    ; else merge
  jr nz,.tmrg
  ld a,RG_NEG    ; a negation
  ld (RGNEW),a   ; its record
  ld bc,2*256+1  ; a negation
  jp rgSplice    ; replace them

; C \ merges when C is positive.

.tdiv:
  bit 7,d        ; negative?
  jp nz,.tno
  ld a,d         ; zero?
  or e
  jp z,.tno
  ld a,RG_IDIV   ; merge quotients
  jr .tmrg       ; as for + and *

; HL = HL op DE for record operation
; A, + - * or \ by a power of two.
; Carry when the result is not a word,
; or for any other operation. Main
; registers change.

rgArith:
  cp RG_ADD      ; +?
  jr z,.aadd
  cp RG_SUB      ; -?
  jr z,.asub
  cp RG_MUL      ; *?
  jr z,.amul
  cp RG_IDIV
  scf            ; nothing else folds
  ret nz
  call rgLog2    ; B = its power
  ret c          ; not a power
  jp rgTrunc     ; HL \ 2^B

.aadd:
  or a           ; no carry in
  adc hl,de      ; sets overflow
  jr .aov        ; check it

.asub:
  or a           ; no borrow in
  sbc hl,de      ; sets overflow

.aov:
  scf            ; past a word
  ret pe         ; past a word
  ccf            ; a word
  ret

.amul:
  push de        ; the right
  ex de,hl       ; DE = the left
  ld hl,RGT      ; as 32 bits
  call rgExt     ; RGT = the left
  pop de         ; the right
  ld hl,RGT      ; the product
  call rgMul4    ; times the right
  ret c          ; past 24 bits
  ld hl,RGT      ; the product
  call rgFitW    ; a word?
  scf            ; not a word
  ret nz
  ld hl,(RGT)    ; the product
  or a           ; carry clear
  ret

; Replace B records at RGPOS with C
; from RGNEW, C no more than B. Return
; carry: the records changed. Main
; registers change.

rgSplice:
  push bc        ; the counts
  ld a,(RGPOS)   ; the position
  add a,c        ; where the tail goes
  call rgRec     ; HL at it
  ex de,hl       ; DE: the target
  pop bc         ; the counts
  push bc        ; kept
  ld a,(RGPOS)   ; the position
  add a,b        ; the tail's first
  ld c,a         ; the tail's index
  call rgRec     ; HL at the tail
  ld a,(RGCOUNT)    ; the count
  sub c          ; records in the tail
  ld c,a         ; records
  add a,a        ; twice
  add a,c        ; their bytes
  jr z,.spnew    ; no tail
  ld c,a         ; bytes
  ld b,0         ; high byte zero
  ldir           ; the tail moves down

.spnew:
  pop bc         ; the counts
  ld a,(RGCOUNT)    ; the count
  sub b          ; less those out
  add a,c        ; plus those in
  ld (RGCOUNT),a    ; the new count
  ld a,c         ; the new records
  or a           ; new records?
  jr z,.spdone   ; none
  ld b,a         ; records
  add a,a        ; twice
  add a,b        ; their bytes
  ld c,a         ; bytes
  ld b,0         ; high byte zero
  ld a,(RGPOS)   ; the position
  call rgRec     ; HL at it
  ex de,hl       ; DE: the target
  ld hl,RGNEW    ; the new records
  ldir           ; put them in

.spdone:
  scf            ; changed
  ret

; Move a constant left operand of +, *,
; AND, OR or XOR after its right one,
; a value with no effects, unless that
; ends in a constant, and a load after
; one that is computed. Carry when one
; moved. Main registers change.

rgReord:
  call rgStarts  ; where steps start
  ld c,0         ; the step

.rolp:
  ld a,(RGCOUNT)    ; the count
  cp c           ; all done?
  jr z,.rono     ; nothing moved
  ld a,c         ; this step
  call rgRec     ; its record
  ld a,(hl)      ; its operation
  cp RG_ADD      ; +?
  jr z,.rochk
  cp RG_MUL      ; *?
  jr z,.rochk
  cp RG_AND      ; AND, OR, XOR?
  jr c,.ronx     ; not those
  cp RG_XOR+1    ; past XOR?
  jr nc,.ronx    ; none

.rochk:
  ld a,c         ; this step
  dec a          ; the step before
  call rgStA     ; the right one's start
  or a           ; at the start?
  jr z,.ronx     ; no left one
  dec a          ; the left one's end
  ld e,a         ; kept
  call rgStA     ; its start
  cp e           ; a single record?
  jr nz,.ronx    ; not one record
  ld a,e         ; the left one
  call rgOp      ; its operation
  cp RG_CONST    ; a constant?
  jr z,.rocn     ; yes
  ld a,e         ; a load: the right
  add a,2        ; one record?
  cp c           ; a leaf?
  jr z,.ronx     ; then it stays
  jr .rorot      ; else it moves

.rocn:
  ld a,c         ; this step
  dec a          ; the step before
  call rgOp      ; its operation
  cp RG_CONST    ; the right one ends
  jr z,.ronx     ; in a constant

; Swap the constant forward, one record
; at a time, to just before the step.

.rorot:
  ld a,e         ; the constant's
  push bc        ; kept
  push de        ; kept
  call rgSwap    ; one place on
  pop de         ; back
  pop bc         ; back
  inc e          ; it moved
  ld a,e         ; its place
  inc a          ; and the next
  cp c           ; before the step?
  jr c,.rorot
  scf            ; changed
  ret

.ronx:
  inc c          ; the next step
  jr .rolp       ; and on

.rono:
  or a           ; nothing moved
  ret

; Records A and A + 1 change places.
; Main registers change.

rgSwap:
  call rgRec     ; HL at it
  ld d,h         ; DE = HL
  ld e,l
  inc de         ; the next
  inc de         ; record
  inc de         ; the next one
  ld b,3         ; its bytes

.swlp:
  ld a,(de)      ; the next's byte
  ld c,(hl)      ; this one's
  ld (hl),a      ; swap a byte
  ld a,c         ; this one's
  ld (de),a      ; goes on
  inc hl         ; the next byte
  inc de         ; of each
  djnz .swlp
  ret

; DE = -DE, carry when DE was -32768,
; whose negation is not a word. A
; changes.

rgNegW:
  xor a          ; zero
  sub e          ; 0 - E
  ld e,a         ; the low byte
  sbc a,a        ; the borrow
  sub d          ; 0 - D - borrow
  ld d,a         ; negated
  xor $80        ; 8000h?
  or e           ; 8000h?
  ret nz         ; carry clear
  scf            ; -32768
  ret

; B = k when DE is 2^k, 1 to 16384.
; Otherwise carry. A changes.

rgLog2:
  ld a,d         ; the high byte
  or e           ; zero?
  scf            ; carry: no power
  ret z          ; zero
  bit 7,d        ; the sign
  scf            ; carry: negative
  ret nz         ; negative
  push de        ; kept
  ld b,0         ; the count

.l2lp:
  srl d          ; halve it
  rr e           ; a bit out
  jr c,.l2bit    ; the lowest one
  inc b          ; one more
  jr .l2lp       ; and on

.l2bit:
  ld a,d         ; the rest
  or e           ; any other?
  pop de         ; back
  scf            ; more bits
  ret nz
  ccf            ; a power of two
  ret

; HL = HL \ 2^B, truncated toward zero
; as \ does: a negative HL first gains
; 2^B - 1. Carry clear. AF and B
; change.

rgTrunc:
  or a           ; carry clear
  inc b          ; test B
  dec b          ; by 1?
  ret z          ; B is 0
  bit 7,h        ; negative?
  jr z,.trsh     ; not negative
  push de        ; kept
  push bc        ; B kept
  ld de,1        ; one

.trb:
  sla e          ; doubled
  rl d           ; DE = 2^B
  djnz .trb      ; B times
  pop bc         ; back
  dec de         ; 2^B - 1
  add hl,de      ; the bias
  pop de         ; back

.trsh:
  sra h          ; halved
  rr l           ; the low byte
  djnz .trsh     ; B times
  or a           ; carry clear
  ret
