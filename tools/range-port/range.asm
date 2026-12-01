; Range analysis for compound integer
; expressions: the BAZC port of
; tools/range-pipeline.mjs, without its
; interval guard. When intLet declines
; an integer scalar assignment, rngLet
; has the parser record the value in
; reverse Polish order, rewrites the
; recording, gives each step a range
; descriptor and emits code chosen from
; those ranges. A form it cannot prove
; goes to exprLet unchanged.

; A record is an operation byte and a
; word: a literal's value, or for a
; load the source of its name.

RG_LOAD   EQU   1
RG_CONST  EQU   2
RG_NEG    EQU   3
RG_ADD    EQU   4
RG_SUB    EQU   5
RG_MUL    EQU   6
RG_IDIV   EQU   7
RG_MAX    EQU   16

; The workspace, from RG_BASE, which the
; compiler places after its own state.
; RGON is nonzero while the parser
; records, RGCOUNT counts the records
; in RGRECS, three bytes each, and
; RGFACT holds a two-byte descriptor for
; each. RGSTART is where each step's
; value starts. RGA and RGB are two
; ranges, each a low and a high 32-bit
; bound. The rest is scratch.

RGON      EQU   RG_BASE
RGCOUNT   EQU   RGON+1
RGPOS     EQU   RGCOUNT+1
RGI       EQU   RGPOS+1
RGLIVE    EQU   RGI+1
RGCHKS    EQU   RGLIVE+1
RGPOW     EQU   RGCHKS+1
RGOPER    EQU   RGPOW+1
RGK       EQU   RGOPER+1
RGSG      EQU   RGK+1
RGC       EQU   RGSG+1
RGRECS    EQU   RGC+2
RGFACT    EQU   RGRECS+3*RG_MAX
RGSTART   EQU   RGFACT+2*RG_MAX
RGW       EQU   RGSTART+RG_MAX
RGNEW     EQU   RGW+12
RGA       EQU   RGNEW+6
RGB       EQU   RGA+8
RGT       EQU   RGB+8
RGP       EQU   RGT+4
RGM       EQU   RGP+4
RG_SIZE   EQU   RGM+4-RG_BASE

; A descriptor's low byte is the width
; in bits 0-5, 40h when the value may
; be negative and 80h for a whole
; number. Its high byte has 1 for a
; power of two and 80h when the step
; checks for ILLEGAL QUANTITY.

; Compile V% = value, with V%'s cell in
; TARGCELL and the value at XPSOURCE.
; Jumps to the next statement, or to
; exprLet with nothing emitted. Main
; registers change.

rngLet:
  ld a,1         ; record
  ld (RGON),a
  dec a
  ld (RGCOUNT),a    ; no records yet
  call xpSpan    ; HL, B = the value
  call xpParse   ; A = its status
  ld c,a
  xor a
  ld (RGON),a    ; recording off
  or c           ; accepted?
  jp nz,exprLet
  call spendSt   ; nothing after it?
  jp nz,exprLet
  push hl        ; the source cursor
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; the checks
  jr c,.back     ; not provable
  call rgEmit    ; the value in HL
  jp intStore    ; LD (target),HL

.back:
  pop hl         ; the cursor
  jp exprLet     ; the existing path

; The parser's value callback while
; recording, entered by JP from xpAtom
; with HL and B at the value. A word
; literal or an integer scalar is
; recorded, status 0 with HL and B
; after it. Anything else is status 2,
; which stops the parse.

rgAtom:
  ld a,(hl)
  call nlMark    ; A = 0: a literal
  or a
  jr nz,.name
  call xpATail   ; keep the tail
  call nlWord    ; DE = 0 to 32767
  jr c,.no
  ld a,RG_CONST
  jr .put

.name:
  cp 2           ; not a literal?
  jr nz,.no
  push hl        ; the name's source
  call nameKey   ; A = its kind
  pop de
  jr c,.no       ; not a name
  dec a          ; an integer?
  jr nz,.no
  ld a,(hl)
  cp '('         ; an element?
  jr z,.no
  push de
  call xpATail   ; keep the tail
  pop de
  ld a,RG_LOAD

.put:
  call rgAdd     ; record it
  jp nc,xpAtomOk    ; HL, B after it

.no:
  jp xpAunsUp    ; status 2

; The operation callback while
; recording, entered by JP from
; xpReduce with the operator in XPGOP.
; Negation, +, -, * and \ are recorded,
; status 0, and anything else is 2.

rgRed:
  ld a,(XPGOP)
  ld hl,RgOps
  ld b,5         ; operators

.rLoop:
  cp (hl)        ; this one?
  inc hl
  jr z,.rHit
  inc hl
  djnz .rLoop
  jr .rNo

.rHit:
  ld a,(hl)      ; its record
  call rgAdd
  jr c,.rNo      ; no room
  jp xpCbOk      ; status 0

.rNo:
  jp xpAunsUp    ; status 2

RgOps:    DB    $D0,3,$AA,4,$AB,5
  DB $AC,6,$5C,7

; Append record A with word DE. Carry
; when RGRECS is full. Main registers
; but DE change.

rgAdd:
  ld c,a         ; the operation
  ld a,(RGCOUNT)
  cp RG_MAX      ; full?
  ccf
  ret c
  inc a
  ld (RGCOUNT),a    ; one more
  dec a
  call rgRec     ; HL = the new one
  ld (hl),c
  inc hl
  ld (hl),e      ; its word
  inc hl
  ld (hl),d
  or a           ; carry clear
  ret

; HL = record A. BC and DE survive; A
; changes.

rgRec:
  ld l,a
  add a,a
  add a,l        ; 3 bytes each
  ld hl,RGRECS
  jr rgIdx

; HL = descriptor A. BC and DE
; survive; A changes.

rgFct:
  add a,a        ; 2 bytes each
  ld hl,RGFACT
  jr rgIdx

; A = START of step A, with HL at it,
; through rgStAd. BC and DE survive.

rgStA:
  call rgStAd
  ld a,(hl)      ; where it starts
  ret

; HL = step A's place in RGSTART.
; BC and DE survive; A changes.

rgStAd:
  ld hl,RGSTART
  jr rgIdx

; HL += A. A changes.

rgIdx:
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; A = the operation of record A, 0 past
; the last, and HL at the record. BC
; and DE survive.

rgOp:
  push bc
  ld b,a         ; the index
  call rgRec
  ld a,(RGCOUNT)
  sub b          ; records from it
  ld a,0         ; past the last
  jr c,.opX
  jr z,.opX
  ld a,(hl)      ; its operation

.opX:
  pop bc
  ret

; DE = the word of record A. HL
; changes.

rgValA:
  call rgRec
  inc hl
  ld e,(hl)      ; its low byte
  inc hl
  ld d,(hl)
  ret

; Fill RGSTART for the records: a load
; or literal starts itself, negation
; where its operand does, and a binary
; operation where its left one does,
; which ends just before its right
; one's start. Main registers change.

rgStarts:
  ld c,0         ; the step

.sLp:
  ld a,(RGCOUNT)
  cp c           ; all done?
  ret z
  ld a,c
  call rgRec
  ld e,(hl)      ; its operation
  ld b,c         ; a value starts itself
  ld a,e
  cp RG_NEG
  jr c,.sPut
  ld a,c
  dec a
  call rgStA     ; its last operand's
  ld b,a
  ld a,e
  cp RG_NEG
  jr z,.sPut     ; negation's own
  ld a,b
  dec a          ; the left one's end
  call rgStA
  ld b,a

.sPut:
  ld a,c
  call rgStAd
  ld (hl),b      ; its start
  inc c
  jr .sLp

; Apply the keyhole rules until none
; fits, in tools/range-pipeline.mjs's
; order: at each position from the
; first, each window rule, and when
; none fits, a leading constant moves
; right. Main registers change.

rgRewr:
  ld c,0         ; the position

.rwPos:
  ld a,(RGCOUNT)
  cp c           ; past the last?
  jr z,.rwOrd
  ld a,c
  push bc
  call rgTry     ; carry: changed
  pop bc
  jr c,rgRewr    ; start again
  inc c
  jr .rwPos

.rwOrd:
  call rgReord   ; carry: changed
  jr c,rgRewr
  ret

; Copy the four records from position
; A, zeros past the last, to RGW. Main
; registers change.

rgWin:
  ld (RGPOS),a
  ld hl,RGW
  ld b,12        ; bytes

.wClr:
  ld (hl),0
  inc hl
  djnz .wClr
  ld a,(RGPOS)
  ld b,a
  ld a,(RGCOUNT)
  sub b          ; records left
  cp 4
  jr c,.wN
  ld a,4         ; at most four

.wN:
  ld c,a
  add a,a
  add a,c        ; their bytes
  ld c,a
  ld b,0
  ld a,(RGPOS)
  call rgRec
  ld de,RGW
  ldir           ; the window
  ret

; Try the window rules at position A.
; Carry when one rewrote the records.
; Main registers change.

rgTry:
  call rgWin
  ld a,(RGW)     ; the first step
  cp RG_NEG
  jr z,.tNN
  cp RG_CONST    ; the rest start with
  jr nz,.tNo     ; a constant
  ld de,(RGW+1)  ; its value
  ld a,(RGW+3)   ; the next step
  cp RG_NEG
  jr z,.tFN
  cp RG_CONST
  jr z,.tFold
  cp RG_ADD
  jr z,.tAdd
  cp RG_SUB
  jr z,.tSub
  cp RG_MUL
  jp z,.tMul
  cp RG_IDIV
  jp z,.tDiv

.tNo:
  or a           ; no change
  ret

; NEG NEG cancels.

.tNN:
  ld a,(RGW+3)
  cp RG_NEG      ; a second?
  jr nz,.tNo

.tDrop:
  ld bc,2*256    ; two out, none in
  jp rgSplice

; C NEG is -C, when that is a word.

.tFN:
  call rgNegW    ; DE = -C
  jr c,.tNo      ; -32768
  ld bc,2*256+1

; RGNEW's first record is constant DE.
; Replace B records at RGPOS by C from
; RGNEW.

.put1:
  ld a,RG_CONST
  ld (RGNEW),a
  ld (RGNEW+1),de
  jp rgSplice

; C C op is one constant, when the
; result is a word and a \ divides by a
; positive power of two.

.tFold:
  ld a,(RGW+6)   ; the operation
  ld hl,(RGW+4)
  ex de,hl       ; HL = left, DE = right
  call rgArith
  jr c,.tNo
  ex de,hl       ; DE = the result
  ld bc,3*256+1
  jr .put1

; C + drops a zero, else merges.

.tAdd:
  ld a,d
  or e           ; + 0?
  jr z,.tDrop
  ld a,RG_ADD

; C op C op is one C op for + and *,
; and for \, whose divisors multiply,
; when the result is a word. A is op.

.tMrg:
  ld hl,RGW+9
  cp (hl)        ; the same op again?
  jr nz,.tNo
  ld b,a
  ld a,(RGW+6)
  cp RG_CONST    ; after a constant?
  jr nz,.tNo
  ld hl,(RGW+7)  ; the second one
  ld a,b
  cp RG_IDIV
  jr nz,.tMg2
  bit 7,h        ; a positive divisor?
  jr nz,.tNo
  ld a,h
  or l
  jr z,.tNo
  ld a,RG_MUL    ; divisors multiply

.tMg2:
  push bc
  call rgArith   ; HL = the merged one
  pop bc
  jr c,.tNo
  ex de,hl
  ld a,b
  ld (RGNEW+3),a    ; its operation
  ld bc,4*256+2
  jr .put1

; C - drops a zero, else is -C +.

.tSub:
  ld a,d
  or e           ; - 0?
  jr z,.tDrop
  call rgNegW
  jr c,.tNo      ; -32768
  ld a,RG_ADD
  ld (RGNEW+3),a
  ld bc,2*256+2
  jr .put1

; C * drops a one, makes -1 a negation
; and else merges.

.tMul:
  ld a,d
  or a
  jr nz,.tMN
  ld a,e
  dec a          ; * 1?
  jr z,.tDrop

.tMN:
  ld a,d
  and e
  inc a          ; * -1?
  ld a,RG_MUL
  jr nz,.tMrg
  ld a,RG_NEG
  ld (RGNEW),a
  ld bc,2*256+1  ; a negation
  jp rgSplice

; C \ merges when C is positive.

.tDiv:
  bit 7,d
  jp nz,.tNo
  ld a,d
  or e
  jp z,.tNo
  ld a,RG_IDIV
  jr .tMrg

; HL = HL op DE for record operation
; A, + - * or \ by a power of two.
; Carry when the result is not a word,
; or for any other operation. Main
; registers change.

rgArith:
  cp RG_ADD
  jr z,.aAdd
  cp RG_SUB
  jr z,.aSub
  cp RG_MUL
  jr z,.aMul
  cp RG_IDIV
  scf            ; nothing else folds
  ret nz
  call rgLog2    ; B = its power
  ret c
  jp rgTrunc     ; HL \ 2^B

.aAdd:
  or a
  adc hl,de      ; sets overflow
  jr .aOv

.aSub:
  or a
  sbc hl,de

.aOv:
  scf
  ret pe         ; past a word
  ccf
  ret

.aMul:
  push de
  ex de,hl
  ld hl,RGT
  call rgExt     ; RGT = the left
  pop de
  ld hl,RGT
  call rgMul4    ; times the right
  ret c
  ld hl,RGT
  call rgFitW    ; a word?
  scf
  ret nz
  ld hl,(RGT)    ; the product
  or a
  ret

; Replace B records at RGPOS with C
; from RGNEW, C no more than B. Return
; carry: the records changed. Main
; registers change.

rgSplice:
  push bc
  ld a,(RGPOS)
  add a,c        ; where the tail goes
  call rgRec
  ex de,hl
  pop bc
  push bc
  ld a,(RGPOS)
  add a,b        ; the tail's first
  ld c,a
  call rgRec
  ld a,(RGCOUNT)
  sub c          ; records in the tail
  ld c,a
  add a,a
  add a,c        ; their bytes
  jr z,.spNew    ; no tail
  ld c,a
  ld b,0
  ldir           ; the tail moves down

.spNew:
  pop bc
  ld a,(RGCOUNT)
  sub b
  add a,c
  ld (RGCOUNT),a    ; the new count
  ld a,c
  or a           ; new records?
  jr z,.spDone
  ld b,a
  add a,a
  add a,b        ; their bytes
  ld c,a
  ld b,0
  ld a,(RGPOS)
  call rgRec
  ex de,hl
  ld hl,RGNEW
  ldir           ; put them in

.spDone:
  scf            ; changed
  ret

; Move a constant left operand of + or
; * after its right operand, a value
; with no effects, unless that ends in
; a constant. Carry when one moved.
; Main registers change.

rgReord:
  call rgStarts
  ld c,0         ; the step

.rOLp:
  ld a,(RGCOUNT)
  cp c           ; all done?
  jr z,.rONo
  ld a,c
  call rgRec
  ld a,(hl)
  cp RG_ADD
  jr z,.rOChk
  cp RG_MUL
  jr nz,.rONx

.rOChk:
  ld a,c
  dec a
  call rgStA     ; the right one's start
  or a
  jr z,.rONx
  dec a          ; the left one's end
  ld e,a
  call rgStA
  cp e           ; a single record?
  jr nz,.rONx
  ld a,e
  call rgOp
  cp RG_CONST    ; a constant?
  jr nz,.rONx
  ld a,c
  dec a
  call rgOp
  cp RG_CONST    ; the right one ends
  jr z,.rONx     ; in a constant

; Swap the constant forward, one record
; at a time, to just before the step.

.rORot:
  ld a,e
  push bc
  push de
  call rgSwap
  pop de
  pop bc
  inc e
  ld a,e
  inc a
  cp c           ; before the step?
  jr c,.rORot
  scf            ; changed
  ret

.rONx:
  inc c
  jr .rOLp

.rONo:
  or a           ; nothing moved
  ret

; Records A and A + 1 change places.
; Main registers change.

rgSwap:
  call rgRec
  ld d,h
  ld e,l
  inc de
  inc de
  inc de         ; the next one
  ld b,3

.swLp:
  ld a,(de)
  ld c,(hl)
  ld (hl),a      ; swap a byte
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz .swLp
  ret

; DE = -DE, carry when DE was -32768,
; whose negation is not a word. A
; changes.

rgNegW:
  xor a
  sub e
  ld e,a
  sbc a,a
  sub d
  ld d,a         ; negated
  xor $80
  or e           ; 8000h?
  ret nz         ; carry clear
  scf
  ret

; B = k when DE is 2^k, 1 to 16384.
; Otherwise carry. A changes.

rgLog2:
  ld a,d
  or e
  scf
  ret z          ; zero
  bit 7,d
  scf
  ret nz         ; negative
  push de
  ld b,0

.l2Lp:
  srl d
  rr e
  jr c,.l2Bit    ; the lowest one
  inc b
  jr .l2Lp

.l2Bit:
  ld a,d
  or e           ; any other?
  pop de
  scf
  ret nz
  ccf
  ret

; HL = HL \ 2^B, truncated toward zero
; as \ does: a negative HL first gains
; 2^B - 1. Carry clear. AF and B
; change.

rgTrunc:
  or a
  inc b
  dec b          ; by 1?
  ret z
  bit 7,h        ; negative?
  jr z,.trSh
  push de
  push bc
  ld de,1

.trB:
  sla e
  rl d           ; DE = 2^B
  djnz .trB
  pop bc
  dec de
  add hl,de      ; the bias
  pop de

.trSh:
  sra h
  rr l
  djnz .trSh
  or a
  ret

; Give each record its descriptor, in
; RGFACT, from its operands' ranges.
; Carry when a step is not provable:
; a product or quotient by a value,
; a divisor not a power of two, or a
; range past 24 bits. Main registers
; change.

rgAnal:
  call rgStarts
  xor a
  ld (RGI),a

.anLp:
  ld a,(RGCOUNT)
  ld hl,RGI
  cp (hl)        ; all done?
  jr z,.anOk
  ld a,(hl)
  call rgRec
  ld a,(hl)      ; its operation
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its word
  dec a
  jr z,.anLd
  dec a
  jr z,.anC
  dec a
  jr z,.anNeg
  dec a
  jr z,.anAdd
  dec a
  jr z,.anSub
  dec a
  jp z,.anMul
  jp .anDiv

.anOk:
  or a           ; all proven
  ret

; A load is any word.

.anLd:
  ld hl,WordRng
  ld de,RGA
  ld bc,8
  ldir           ; -32768 to 32767
  jr .anZ

; A literal is its own range, a power
; of two when its size is one.

.anC:
  ld hl,RGA
  call rgExt2    ; both bounds
  bit 7,d
  call nz,rgNegW    ; its size
  call rgLog2
  ld a,0
  jr c,.anP
  inc a          ; a power of two
  jr .anP

; Negation swaps the bounds and negates
; them, keeping a power of two.

.anNeg:
  ld a,(RGI)
  dec a
  push af
  ld hl,RGB
  call rgExp     ; the operand
  ld hl,RGB+4
  ld de,RGA
  ld bc,4
  ldir           ; low = its high
  ld hl,RGB
  ld c,4
  ldir           ; high = its low
  ld hl,RGA
  call rgNeg4
  ld hl,RGA+4
  call rgNeg4
  pop af
  call rgFct
  inc hl
  ld a,(hl)
  and 1          ; its power of two
  jr .anP

; + and - work on the bounds.

.anAdd:
  call rgAnLR    ; RGA left, RGB right
  ld hl,RGA
  ld de,RGB
  call rgAdd4    ; low + low
  ld hl,RGA+4
  ld de,RGB+4
  call rgAdd4    ; high + high
  jr .anZ

.anSub:
  call rgAnLR
  ld hl,RGA
  ld de,RGB+4
  call rgSub4    ; low - high
  ld hl,RGA+4
  ld de,RGB
  call rgSub4    ; high - low

.anZ:
  xor a          ; no power of two

.anP:
  ld (RGPOW),a

; Pack RGA into the step's descriptor.

.anNx:
  call rgPack    ; DE = the descriptor
  ret c          ; past 24 bits
  ld a,(RGI)
  call rgFct
  ld (hl),e
  inc hl
  ld (hl),d
  ld hl,RGI
  inc (hl)       ; the next step
  jp .anLp

; A product needs a constant right
; operand. Its bounds are the left
; ones times it, swapped when it is
; negative.

.anMul:
  ld a,(RGI)
  dec a
  call rgOp
  cp RG_CONST    ; by a constant?
  scf
  ret nz
  ld a,(RGI)
  dec a
  call rgValA    ; DE = the constant
  ld (RGNEW),de  ; kept: rgMul4 uses RGC
  ld a,(RGI)
  sub 2
  ld hl,RGA
  call rgExp     ; the left one
  ld hl,RGA
  ld de,(RGNEW)
  call rgMul4    ; low times it
  ret c
  ld hl,RGA+4
  ld de,(RGNEW)
  call rgMul4    ; high times it
  ret c
  ld a,(RGNEW+1)
  rla            ; negative?
  jr nc,.anMP
  ld hl,RGA
  ld b,4

.anSw:
  ld a,(hl)
  push hl
  inc hl
  inc hl
  inc hl
  inc hl
  ld c,(hl)
  ld (hl),a      ; swap the bounds
  pop hl
  ld (hl),c
  inc hl
  djnz .anSw

.anMP:
  ld a,(RGI)
  sub 2
  call rgFct
  inc hl
  ld b,(hl)      ; the left's power
  ld a,(RGI)
  dec a
  call rgFct
  inc hl
  ld a,(hl)
  and b          ; both powers of two?
  and 1
  jp .anP

; A quotient needs a positive power of
; two divisor. A dividend outside a
; word fails, so its range is clamped
; to one first; one wholly outside
; is not provable.

.anDiv:
  ld a,(RGI)
  dec a
  call rgOp
  cp RG_CONST    ; by a constant?
  scf
  ret nz
  ld a,(RGI)
  dec a
  call rgValA
  call rgLog2    ; B = its power
  ret c
  ld a,b
  ld (RGK),a
  ld a,(RGI)
  sub 2
  ld hl,RGA
  call rgExp     ; the dividend
  ld hl,RGA
  call rgFitW    ; its low a word?
  jr z,.anD1
  ld a,(RGA+3)
  rla
  ccf
  ret c          ; above a word
  ld de,$8000
  ld hl,RGA
  call rgExt     ; -32768

.anD1:
  ld hl,RGA+4
  call rgFitW    ; its high a word?
  jr z,.anD2
  ld a,(RGA+7)
  rla
  ret c          ; below a word
  ld de,$7FFF
  ld hl,RGA+4
  call rgExt     ; 32767

.anD2:
  ld hl,(RGA)
  call rgAnQ     ; the low quotient
  ld hl,RGA
  call rgExt
  ld hl,(RGA+4)
  call rgAnQ     ; the high one
  ld hl,RGA+4
  call rgExt
  jp .anZ

; DE = HL \ 2^RGK. A and B change.

rgAnQ:
  ld a,(RGK)
  ld b,a
  call rgTrunc
  ex de,hl
  ret

; RGA = the left operand's range and
; RGB the right one's. Main registers
; change.

rgAnLR:
  ld a,(RGI)
  dec a
  call rgStA     ; the right one's start
  dec a          ; the left one's end
  ld hl,RGA
  call rgExp
  ld a,(RGI)
  dec a
  ld hl,RGB
  jp rgExp

WordRng:  DB    0,$80,$FF,$FF
  DB $FF,$7F,0,0

; Write the range of record A to the 8
; bytes at HL: a literal's value twice,
; or the bounds its descriptor gives,
; -2^(w-1) to 2^(w-1)-1 when it may be
; negative and 0 to 2^w-1 when not.
; Main registers change.

rgExp:
  push hl
  ld c,a
  call rgOp
  cp RG_CONST    ; a literal?
  jr nz,.exD
  ld a,c
  call rgValA
  pop hl
  jp rgExt2      ; both bounds

.exD:
  ld a,c
  call rgFct
  ld c,(hl)      ; the descriptor
  pop hl
  push hl
  ld b,8

.exZ:
  ld (hl),0      ; both bounds zero
  inc hl
  djnz .exZ
  ld a,c
  and $3F        ; the width
  bit 6,c
  jr z,.exU
  dec a          ; less the sign

.exU:
  ld b,a
  pop hl
  push hl
  inc hl
  inc hl
  inc hl
  inc hl         ; the high bound
  inc b
  dec b
  jr z,.exN

.exS:
  push hl
  scf            ; shift in a one
  rl (hl)
  inc hl
  rl (hl)
  inc hl
  rl (hl)
  inc hl
  rl (hl)
  pop hl
  djnz .exS

.exN:
  ex de,hl       ; DE = the high bound
  pop hl         ; HL = the low one
  bit 6,c        ; may be negative?
  ret z          ; low stays 0
  ld b,4

.exC:
  ld a,(de)
  cpl            ; -high - 1
  ld (hl),a
  inc hl
  inc de
  djnz .exC
  ret

; Both 4-byte bounds at HL = DE.

rgExt2:
  call rgExt

; The 4 bytes at HL = DE, sign
; extended. HL moves past them; A
; changes.

rgExt:
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld a,d
  rla
  sbc a,a        ; the sign
  ld (hl),a
  inc hl
  ld (hl),a
  inc hl
  ret

; DE = the descriptor of RGA's range,
; with D = RGPOW, or carry past 24
; bits. Main registers change.

rgPack:
  ld a,(RGA+3)
  rla            ; may be negative?
  jr c,.pkS
  ld hl,RGA+4
  call rgBits    ; A = the high's length
  or a
  jr nz,.pkW
  inc a          ; at least 1
  jr .pkW

.pkS:
  ld hl,RGA
  ld de,RGT
  ld b,4

.pkC:
  ld a,(hl)
  cpl            ; -low - 1
  ld (de),a
  inc hl
  inc de
  djnz .pkC
  ld hl,RGT
  call rgBits
  ld c,a
  ld a,(RGA+7)
  rla            ; the high negative?
  jr c,.pkS2
  ld hl,RGA+4
  push bc
  call rgBits
  pop bc
  cp c           ; the longer one
  jr c,.pkS2
  ld c,a

.pkS2:
  ld a,c
  inc a          ; and the sign
  cp 25
  ccf
  ret c          ; past 24 bits
  or $40         ; may be negative
  jr .pkF

.pkW:
  cp 25
  ccf
  ret c

.pkF:
  or $80         ; a whole number
  ld e,a
  ld a,(RGPOW)
  ld d,a
  or a
  ret

; A = the bit length of the 4-byte
; nonnegative value at HL. C and HL
; change.

rgBits:
  inc hl
  inc hl
  inc hl         ; its top byte
  ld c,32

.bByte:
  ld a,(hl)
  or a
  jr nz,.bTop
  dec hl
  ld a,c
  sub 8
  ld c,a
  jr nz,.bByte
  ret            ; zero

.bTop:
  rla
  jr c,.bDone    ; its top bit
  dec c
  jr .bTop

.bDone:
  ld a,c
  ret

; Z when the 4 bytes at HL are a
; signed word. A and HL change.

rgFitW:
  inc hl
  ld a,(hl)
  rla
  sbc a,a        ; byte 1's sign
  inc hl
  cp (hl)
  ret nz
  inc hl
  cp (hl)
  ret

; The 4 bytes at HL += those at DE,
; -= them, or negated. A, B, C, DE and
; HL change.

rgAdd4:
  ld b,4
  or a

.a4Lp:
  ld a,(de)
  adc a,(hl)
  ld (hl),a
  inc hl
  inc de
  djnz .a4Lp
  ret

rgSub4:
  ld b,4
  or a

.s4Lp:
  ld a,(de)
  ld c,a         ; the subtrahend
  ld a,(hl)
  sbc a,c        ; with the borrow
  ld (hl),a
  inc hl
  inc de
  djnz .s4Lp
  ret

rgNeg4:
  ld b,4
  or a

.n4Lp:
  ld a,0
  sbc a,(hl)     ; 0 - it
  ld (hl),a
  inc hl
  djnz .n4Lp
  ret

; The 4 bytes at HL, below 2^24 in
; size, times DE. Carry when the
; product's size reaches 2^24. Main
; registers change.

rgMul4:
  push hl        ; the value
  ld (RGC),de    ; the constant
  ld de,RGM
  ld bc,4
  ldir           ; RGM = the value
  ld a,(RGM+3)
  ld hl,RGC+1
  xor (hl)
  ld (RGSG),a    ; the product's sign
  ld a,(RGM+3)
  rla
  ld hl,RGM
  call c,rgNeg4  ; its size
  ld de,(RGC)
  bit 7,d
  call nz,rgNegW    ; the constant's
  ld (RGC),de
  ld hl,RGP
  ld b,4

.m4Z:
  ld (hl),0      ; the product so far
  inc hl
  djnz .m4Z
  ld b,16        ; bits

.m4Lp:
  push bc
  ld hl,RGP
  ld b,4
  or a

.m4Db:
  rl (hl)        ; doubled
  inc hl
  djnz .m4Db
  ld hl,(RGC)
  add hl,hl      ; the next bit
  ld (RGC),hl
  jr nc,.m4No
  ld hl,RGP
  ld de,RGM
  call rgAdd4    ; add the value

.m4No:
  pop bc
  ld a,(RGP+3)
  or a           ; reached 2^24?
  jr nz,.m4Ov
  djnz .m4Lp
  ld a,(RGSG)
  rla            ; negative?
  ld hl,RGP
  call c,rgNeg4
  pop de         ; the value's place
  ld hl,RGP
  ld bc,4
  ldir
  or a
  ret

.m4Ov:
  pop hl
  scf
  ret
