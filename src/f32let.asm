; f32 code without slots, for PIPE.ASM:
; calls of the binary and unary
; helpers on the values themselves, a
; right operand by its address, a left
; one copied first to a temporary,
; temporary k slot k's payload, NOUTEVL
; + 5k + 1. No slot is tagged and
; evalTop does not move, so the string
; collector never sees them. The
; helpers load and check each operand
; as the expression path's do, so
; results and errors are the same, but
; for which of two errors comes first
; when a variable holds a value no
; BASIC value is. X = X op b works on
; X in place.

; F32MD is PCTX, how the value is used:
; 0 stored in an f32, 1 in an integer,
; 2 tested by IF, 3 left for fXpr, 4
; printed, 5 an element's address for
; an assignment, pushed, and 6 DIM.

F32MD     EQU   PCTX

; RGSTART is the compile-time stack: a
; record's number, or 80h plus a
; temporary's.

; Emit the records, ending as F32MD
; says. A value alone is put in T0, an
; f32 variable through the loader,
; which checks it as the expression
; path does, or for an f32 target
; stored there straight from the
; loader. Main registers change.

f32Emit:
  xor a          ; from record 0,
  ld (RGI),a     ; an empty stack
  ld (RGPOS),a
  ld a,(RGCOUNT)    ; an operation?
  dec a
  jr nz,.fops    ; yes
  ld a,4         ; the arena
  call xpSelect
  xor a          ; record 0
  call rgOp      ; its operation
  cp RG_FVAR     ; an f32 variable?
  jr z,.fvl
  ld c,0         ; else into T0
  xor a          ; record 0
  call fMat
  jp .fend       ; then as F32MD says

; LD HL,cell, CALL the loader, then LD
; (T0),HL and LD (T0+2),DE, or the
; target's cells.

.fvl:
  xor a          ; record 0
  call rgCell    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW
  ld a,$CD       ; CALL the loader
  ld de,(NOUTLOAD)
  call emitW
  ld de,(TARGCELL)  ; the target
  ld a,(F32MD)   ; an f32 target?
  or a
  jr z,.fvs      ; straight there
  xor a          ; T0
  call fTAddr    ; DE = T0

.fvs:
  push de
  ld a,$22       ; LD (place),HL
  call emitW
  pop de
  inc de         ; place + 2
  inc de
  ld a,$ED       ; LD (place+2),DE
  rst $08
  ld a,$53
  call emitW
  ld a,(F32MD)   ; an f32 target?
  or a
  ret z          ; stored
  jp .fend       ; else as F32MD says

.fops:
  ld a,4         ; the arena
  call xpSelect
  call fMarks    ; subscripts' ends

.felp:
  ld a,(RGCOUNT)    ; the count
  ld hl,RGI      ; the record
  cp (hl)        ; all done?
  jp z,.fend     ; then the store
  ld a,(hl)      ; this record
  call rgOp      ; its operation
  cp RG_NEG      ; negation?
  jr z,.fneg
  cp RG_NOT      ; NOT?
  jr z,.fnot
  cp RG_FFUN     ; a function?
  jr z,.ffun
  cp RG_FVAR     ; an f32 variable
  jr z,.fleaf    ; or a literal is
  cp RG_FLIT     ; a value
  jr z,.fleaf
  cp RG_ELEM     ; an element?
  jp z,.felem
  cp RG_ELG
  jp nc,.felem
  cp RG_ADD      ; an integer?
  jp nc,.fbin    ; no: an operation

.fleaf:
  ld a,(RGI)     ; its number
  call fPush     ; on the stack
  jp .fenx

; Negation: the operand in temporary k,
; then LD HL,Tk, LD A,0, CALL the unary
; helper.

.fneg:
  ld a,2         ; the unary helper
  call xpSelect
  call fPop      ; A = the operand
  call fLeft     ; into Tk, A = k
  push af        ; k
  call fLdHl     ; LD HL,Tk
  rst $18        ; LD A,0: minus
  DB 2,$3E,0
  ld a,$CD       ; CALL the helper
  ld de,(NOUTUNA)
  call emitW     ; emitted
  pop af         ; k
  or $80         ; a temporary
  call fPush     ; is the result
  jp .fenx

; NOT: LD HL,Tk, LD A,0 and CALL the
; logic helper.

.fnot:
  ld a,32+8      ; logic and floor
  call xpSelect
  call fPop      ; A = the operand
  call fLeft     ; into Tk, A = k
  push af        ; k
  call fLdHl     ; LD HL,Tk
  rst $18        ; LD A,0: NOT
  DB 2,$3E,0
  ld a,$CD       ; CALL the helper
  ld de,(NOUTLOG)
  call emitW     ; emitted
  pop af         ; k
  or $80         ; a temporary
  call fPush     ; is the result
  jp .fenx

; A function: the operand in Tk, then
; the expression path's own call on it.

.ffun:
  call fPop      ; A = the operand
  call fLeft     ; into Tk, A = k
  push af        ; k
  call fLdHl     ; LD HL,Tk
  ld a,(RGI)     ; this record
  call rgValA    ; E = the token
  call fFun      ; the call
  pop af         ; k
  or $80         ; a temporary
  call fPush     ; is the result
  jp .fenx

; An element: its n subscripts the top
; n entries, at places p to p + n - 1,
; each already a word in its place's
; temporary, as fSubX left it; then
; AR_ADR with HL the array's cell, DE
; Tp, B n and C the element's size, and
; the value at the address it returns
; into Tp: an integer's by I16F32, an
; f32's by LDIR.

.felem:
  call fElArgs   ; B = n, C = size
  ld a,(RGPOS)   ; the top
  sub b          ; less n: p
  ld (RGPOS),a   ; the element's place
  push bc        ; n and size
  ld a,(RGI)     ; this record
  call rgValA    ; DE = the cell
  ld a,$21       ; LD HL,cell
  call emitW
  ld a,(RGPOS)   ; Tp
  call fTAddr    ; DE = Tp
  ld a,$11       ; LD DE,Tp
  call emitW
  pop bc         ; n and size
  push bc
  ld a,$01       ; LD BC,n:size
  rst $08
  ld a,c         ; the size
  rst $08
  ld a,b         ; the count
  rst $08
  call fElRoot   ; a target's address?
  ld de,AR_DIM   ; DIM's
  jr z,.fedim    ; DIM
  ld de,AR_ADR   ; else AR_ADR's
  jr nc,.fead    ; a value

; F32MD 5: the root's address is pushed
; for the assignment, PUSH HL.

  call fArCall   ; CALL AR_ADR
  pop bc         ; drop n and size
  ld a,$E5       ; PUSH HL
  rst $08
  ret            ; done

.fedim:
  call fArCall   ; CALL AR_DIM
  pop bc         ; drop n and size
  ret            ; done

.fead:
  call fArCall   ; CALL AR_ADR
  ld a,(RGPOS)   ; Tp
  call fTAddr    ; DE = Tp
  ld a,$11       ; LD DE,Tp
  call emitW
  pop bc         ; the size
  ld a,c
  cp 4           ; an f32's?
  jr z,.fef      ; LDIR
  call intHooks  ; the conversions
  ld de,I6_TOF   ; CALL I16F32
  call i16Call
  jr .fepu

.fef:
  rst $18        ; LD BC,4: LDIR
  DB 5,$01,4,0,$ED,$B0

.fepu:
  ld a,(RGPOS)   ; Tp
  or $80         ; a temporary
  call fPush     ; is the result
  jp .fenx

; + - * / ^: the right one's address
; in DE, the left one in Tk or, for the
; last step of X = X op b but ^, X
; itself, since F32BIN leaves X as it
; was when it traps; then LD A,n, n 0
; to 3, and CALL the binary helper, or
; CALL MF_POW for ^.

.fbin:
  call fPop      ; the right
  push af        ; kept
  call fPop      ; the left
  ld b,a         ; kept
  ld a,(RGCOUNT)    ; the last step?
  dec a
  ld hl,RGI
  cp (hl)
  jr nz,.fbt     ; no
  ld a,(F32MD)   ; an f32 target?
  or a
  jr nz,.fbt     ; no
  ld a,(hl)      ; this record
  push bc        ; the left
  call rgOp      ; its operation
  pop bc
  cp RG_FDIV     ; /, or + - *, which
  jr z,.fbs      ; F32BIN does
  cp RG_ADD
  jr c,.fbt
  cp RG_MUL+1
  jr nc,.fbt

.fbs:
  ld a,b         ; the left
  call fSelf     ; X itself?
  jr nz,.fbt     ; no
  pop af         ; the right
  ld b,0         ; in T0 if need be
  call fAddr     ; DE = its address
  push de        ; kept
  ld de,(TARGCELL)  ; LD HL,X
  ld a,$21
  call emitW
  pop de         ; the right's
  call fOper     ; LD DE: LD A: CALL
  ld a,1         ; stored already
  ld (RGPOS),a   ; X = X op b is done
  ld a,$FF       ; mark it
  ld (RGSTART),a
  jr .fenx

.fbt:
  ld a,b         ; the left
  call fLeft     ; into Tk, A = k
  ld c,a         ; k
  pop af         ; the right
  push bc        ; k
  ld b,c         ; k
  inc b          ; its place, k + 1
  call fAddr     ; DE = its address
  pop bc         ; k
  push bc
  push de        ; kept
  ld a,c         ; k
  call fLdHl     ; LD HL,Tk
  pop de         ; the right's
  call fOper     ; LD DE: LD A: CALL
  pop bc         ; k
  ld a,c         ; the result
  or $80         ; a temporary
  call fPush     ; in Tk

.fenx:
  ld a,(RGI)     ; this record
  ld hl,RGPAR    ; its mark
  call rgIdx
  ld a,(hl)      ; a subscript's end?
  or a
  call nz,fSubX  ; floored now
  ld hl,RGI      ; the record
  inc (hl)       ; the next
  jp .felp       ; and on

; The value is T0, copied to V: LD
; HL,(T0), LD (V),HL, LD HL,(T0+2), LD
; (V+2),HL. X = X op b stored it.

.fend:
  ld a,(F32MD)   ; a condition, or a
  cp 2           ; value for fXpr?
  ret nc         ; T0 has it
  dec a          ; an integer target?
  jr z,.fint
  ld a,(RGSTART)    ; done in place?
  cp $FF
  ret z
  xor a          ; T0
  call fTAddr
  ld hl,(TARGCELL)  ; V
  jp fCopy       ; T0 to V

; An integer target: LD HL,T0, LD DE,V
; and CALL F32I16, which floors it and
; traps a value outside a word, as
; exprInt does.

.fint:
  call selCv     ; the conversions
  xor a          ; T0
  call fTAddr
  ld a,$21       ; LD HL,T0
  call emitW
  ld de,(TARGCELL)  ; V
  ld a,$11       ; LD DE,V
  call emitW
  ld de,I6_TOI   ; CALL F32I16
  jp i16Call

; Mark in RGPAR each record that ends
; an element's subscript, 1, else 0,
; from the operands each record takes,
; with a stack of record numbers in
; RGFACT. Main registers change.

fMarks:
  ld c,0         ; the record
  ld de,RGFACT   ; the empty stack

.fmlp:
  ld a,(RGCOUNT)    ; all done?
  cp c
  ret z
  ld a,c         ; its mark
  ld hl,RGPAR
  call rgIdx
  ld (hl),0      ; none yet
  ld a,c         ; its operation
  call rgOp
  ld b,0         ; operands it takes
  cp RG_NEG      ; a leaf?
  jr c,.fmpu     ; LOAD or CONST
  cp RG_FVAR     ; FVAR or FLIT?
  jr z,.fmpu
  cp RG_FLIT
  jr z,.fmpu
  inc b          ; one operand
  cp RG_ADD      ; NEG or NOT?
  jr c,.fmpo
  cp RG_FFUN     ; a function?
  jr z,.fmpo
  cp RG_ELEM     ; one subscript?
  jr z,.fmsb
  cp RG_ELG      ; RG_ELG's?
  jr c,.fmb2     ; no: two operands
  and $0F        ; its count
  ld b,a

.fmsb:
  dec de         ; pop a subscript
  ld a,(de)      ; its record
  ld hl,RGPAR    ; marked
  call rgIdx
  ld (hl),1
  djnz .fmsb     ; each one
  jr .fmpu       ; this record pushed

.fmb2:
  inc b          ; two operands

.fmpo:
  dec de         ; popped
  djnz .fmpo

.fmpu:
  ld a,c         ; this record
  ld (de),a      ; pushed
  inc de
  inc c          ; the next
  jr .fmlp

; The value at the top of the stack
; ends a subscript: put it in its
; place's temporary and floor it to a
; word there, LD HL,Tk and CALL AR_SUB,
; as the expression path does after
; each subscript, or store a literal,
; a word not negative, as one: LD
; HL,n, LD (Tk),HL. Main registers
; change.

fSubX:
  call fPop      ; the entry, RGPOS
  bit 7,a        ; its place
  jr nz,.fsxv    ; a temporary
  push af        ; the record
  call rgOp      ; its operation
  cp RG_CONST    ; a literal word?
  pop bc         ; B = the record
  ld a,b
  jr nz,.fsxv    ; no
  call rgValA    ; DE = it
  ld a,$21       ; LD HL,n
  call emitW
  ld a,(RGPOS)   ; Tk
  call fTAddr    ; DE = Tk
  ld a,$22       ; LD (Tk),HL
  call emitW
  jr .fsxp       ; a temporary now

.fsxv:
  call fLeft     ; into Tk, A = k
  call fLdHl     ; LD HL,Tk
  ld hl,(NOUTARR)   ; CALL AR_SUB
  ld de,AR_SBS
  call callRel

.fsxp:
  ld a,(RGPOS)   ; k
  or $80         ; a temporary
  jp fPush       ; at its place

; B = the subscript count and C the
; element size of element record RGI:
; RG_ELEM's one, of 2 bytes, or
; RG_ELG's from its operation. A and HL
; change.

fElArgs:
  ld a,(RGI)     ; this record
  call rgOp      ; its operation
  ld bc,$0102    ; RG_ELEM's
  cp RG_ELEM
  ret z
  ld b,a         ; the count
  ld a,b
  and $0F        ; in bits 0-3
  ld c,a
  ld a,b         ; the kind
  and $30        ; 0 f32, 10h integer
  ld b,c         ; B = the count
  ld c,4         ; an f32's size
  ret z
  ld c,2         ; an integer's
  ret

; For the element step RGI, the root: Z
; for DIM, F32MD 6; carry for a target's
; address, 5; else NC, NZ, a value. A
; and HL change.

fElRoot:
  ld a,(RGCOUNT)    ; the root?
  dec a
  ld hl,RGI
  cp (hl)
  jr nz,.ervl    ; no: a value
  ld a,(F32MD)   ; DIM?
  cp 6
  ret z          ; Z
  cp 5           ; an address?
  jr nz,.ervl    ; no: a value
  or 1           ; NZ, and carry
  scf
  ret

.ervl:
  or 1           ; NZ, no carry
  ret

; Emit CALL to the array module's entry
; at offset DE. BC survives; A, DE and
; HL change.

fArCall:
  ld hl,(NOUTARR)   ; the module
  jp callRel     ; relocated

; Push A on the compile-time stack.
; Main registers but BC change.

fPush:
  push af        ; the entry
  ld a,(RGPOS)   ; the depth
  ld hl,RGSTART  ; its place
  call rgIdx
  ld a,(RGPOS)   ; the depth
  inc a          ; one more
  ld (RGPOS),a
  pop af         ; the entry
  ld (hl),a      ; stored
  ret

; Pop A from the compile-time stack.
; HL changes.

fPop:
  ld a,(RGPOS)   ; the depth
  dec a          ; one less
  ld (RGPOS),a
  ld hl,RGSTART  ; the top
  call rgIdx
  ld a,(hl)      ; the entry
  ret

; Z when entry A is an f32 load of the
; target: their names' keys match, the
; target's at ARSTART. Cells are not
; final until pass 2. Main registers
; change.

fSelf:
  bit 7,a        ; a temporary?
  ret nz         ; NZ
  push af        ; the record
  call rgOp      ; its operation
  cp RG_FVAR     ; an f32 variable?
  pop bc         ; B = the record
  ret nz         ; no
  ld a,b         ; the record
  call rgRec     ; HL at it
  inc hl         ; its word
  ld a,(hl)      ; the low byte
  inc hl         ; the high
  ld h,(hl)
  ld l,a         ; HL = its name
  call nameKey   ; DE = its key
  push de        ; kept
  ld hl,(ARSTART)   ; the target's name
  call nameKey   ; DE = its key
  pop hl         ; the operand's
  or a
  sbc hl,de      ; the same?
  ret            ; Z if so

; Put entry A, at stack place RGPOS,
; in temporary k, that place, and
; return A = k. A temporary is there
; already. Main registers change.

fLeft:
  ld b,a         ; the entry
  ld a,(RGPOS)   ; its place, k
  bit 7,b        ; a temporary?
  ret nz         ; Tk already
  push af        ; k
  ld c,a         ; k
  ld a,b         ; the record
  call fMat      ; into Tk
  pop af         ; k
  ret

; DE = the address of entry A for a
; right operand at place B: an f32
; variable's cell, a temporary's, or
; else temporary B, where it is put.
; Main registers change.

fAddr:
  bit 7,a        ; a temporary?
  jr nz,.fatm
  push af        ; the record
  push bc        ; the place
  call rgOp      ; its operation
  cp RG_FVAR     ; an f32 variable?
  pop bc         ; the place
  jr nz,.famat   ; no: put it in TB
  pop af         ; the record
  jp rgCell      ; DE = its cell

.famat:
  pop af         ; the record
  ld c,b         ; place B
  push bc        ; kept
  call fMat      ; into TB
  pop bc         ; the place
  ld a,b         ; TB
  jr fTAddr      ; its address

.fatm:
  and $7F        ; k

; DE = the address of temporary A, slot
; A's payload, NOUTEVL + 5A + 1, and
; the arena reserved to hold it. A and
; HL change.

fTAddr:
  push af        ; k
  inc a          ; temporaries
  ld hl,XPMAXALL    ; the arena's
  cp (hl)        ; slots enough?
  jr c,.fta1     ; yes
  jr z,.fta1
  ld c,a         ; the new peak
  ld a,(PASS)    ; only pass 1 lays
  cp 1           ; out the arena
  jp nz,changed
  ld (hl),c      ; more slots

.fta1:
  pop af         ; k
  ld l,a         ; 5k + 1
  add a,a
  add a,a
  add a,l
  inc a
  ld hl,(NOUTEVL)   ; the arena
  call rgIdx     ; Tk
  ex de,hl       ; into DE
  ret

; Emit LD HL,Tk for temporary A. Main
; registers change.

fLdHl:
  call fTAddr    ; DE = Tk
  ld a,$21       ; LD HL,Tk
  jp emitW

; Put record A's value in temporary C:
; an f32 variable copied, an integer's
; word promoted with LD HL,cell, LD
; DE,Tk and CALL I16F32, a literal's
; f32 bytes stored. Main registers
; change.

fMat:
  ld b,a         ; the record
  push bc        ; kept
  call rgOp      ; its operation
  pop bc
  cp RG_FVAR     ; an f32 variable?
  jr z,.fmv
  cp RG_LOAD     ; an integer?
  jr z,.fmi
  push af        ; the operation
  ld a,c         ; Tk
  push bc        ; kept
  call fTAddr    ; DE = Tk
  pop bc         ; B = the record
  pop af         ; the operation
  push de        ; Tk
  push af        ; the operation
  ld a,b         ; the record
  call rgValA    ; DE = its word
  pop af         ; the operation
  cp RG_CONST    ; a word literal?
  jr nz,.fmp     ; no: RGPOOL's
  call rgWtoF    ; DE:HL = its f32
  push de        ; the high word
  ex de,hl       ; DE = the low word
  jr .fmlo

.fmp:
  ld a,e         ; its number
  add a,a        ; 4 bytes each
  add a,a
  ld hl,RGPOOL   ; its f32 bytes
  call rgIdx
  ld e,(hl)      ; the low word
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; the high word
  inc hl
  ld b,(hl)
  push bc        ; kept

.fmlo:
  ld a,$21       ; LD HL,low word
  call emitW
  pop de         ; the high word
  pop hl         ; Tk
  push de        ; the high word
  ex de,hl       ; DE = Tk
  push de
  ld a,$22       ; LD (Tk),HL
  call emitW
  pop hl         ; Tk
  pop de         ; the high word
  inc hl         ; Tk + 2
  inc hl
  push hl
  ld a,$21       ; LD HL,high word
  call emitW
  pop de         ; Tk + 2
  ld a,$22       ; LD (Tk+2),HL
  jp emitW

.fmv:
  push bc        ; C = k
  ld a,b         ; the record
  call rgCell    ; DE = its cell
  pop bc         ; k
  push de        ; the cell
  ld a,c         ; Tk
  call fTAddr    ; DE = Tk
  ex de,hl       ; HL = Tk
  pop de         ; the cell
  jp fCopy       ; cell to Tk

.fmi:
  push bc        ; C = k
  call intHooks  ; the conversions
  pop bc
  push bc
  ld a,b         ; the record
  call rgCell    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW
  pop bc         ; k
  ld a,c         ; Tk
  call fTAddr    ; DE = Tk
  ld a,$11       ; LD DE,Tk
  call emitW
  ld de,I6_TOF   ; CALL I16F32
  jp i16Call

; DE:HL = the f32 of the signed word DE,
; DE its high word: the size shifted up
; until bit 15 is set, the exponent 142
; less the shifts, and the sign. A, B
; and C change.

rgWtoF:
  ld a,d         ; zero?
  or e
  ld h,a         ; then HL = 0
  ld l,a
  ret z          ; and DE = 0
  ld c,0         ; positive so far
  bit 7,d        ; negative?
  jr z,.wfp      ; no
  xor a          ; DE = -DE, and
  sub e          ; 8000h for -32768
  ld e,a
  sbc a,a
  sub d
  ld d,a
  ld c,$80       ; the sign

.wfp:
  ld b,142       ; bit 15's exponent

.wfl:
  bit 7,d        ; normalised?
  jr nz,.wfn     ; yes
  sla e          ; one up
  rl d
  dec b          ; one lower
  jr .wfl

.wfn:
  ld h,e         ; byte 1
  ld l,0         ; byte 0
  ld a,d         ; the top bits
  and $7F        ; but the hidden one
  srl b          ; the exponent's low
  jr nc,.wfe     ; bit goes in bit 7
  or $80

.wfe:
  ld e,a         ; byte 2
  ld a,b         ; byte 3
  or c           ; with the sign
  ld d,a
  ret

; Emit the copy of the f32 at DE to HL:
; LD HL,(DE), LD (HL),HL, LD HL,(DE+2),
; LD (HL+2),HL. Main registers change.

fCopy:
  push hl        ; the destination
  push de        ; the source
  ld a,$2A       ; LD HL,(source)
  call emitW
  pop de         ; the source
  pop hl         ; the destination
  push de
  push hl
  ex de,hl       ; DE = destination
  ld a,$22       ; LD (dest),HL
  call emitW
  pop hl         ; the destination
  pop de         ; the source
  inc de         ; their high words
  inc de
  inc hl
  inc hl
  push hl        ; the destination's
  ld a,$2A       ; LD HL,(source+2)
  call emitW
  pop de         ; the destination's
  ld a,$22       ; LD (dest+2),HL
  jp emitW

; Emit the call of function E on the
; value at HL, as the expression path
; does: SGN and ABS by the unary helper
; with LD A,2 or 1, INT by the floor,
; SQR to ATN, and RND, by the maths
; module with LD A,n. Main registers
; change.

fFun:
  ld a,e         ; the token
  cp $B5         ; INT?
  jr z,.ffint
  cp $B7         ; SGN or ABS?
  jr nc,.ffmf    ; no: maths
  push af        ; the token
  ld a,2         ; the unary helper
  call xpSelect
  pop af
  cp $B4         ; SGN is 2
  ld e,2
  jr z,.ffu
  dec e          ; ABS is 1

.ffu:
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e
  rst $08
  ld a,$CD       ; CALL the helper
  ld de,(NOUTUNA)
  jp emitW

.ffint:
  ld a,8         ; the floor
  call xpSelect
  ld a,$CD       ; CALL the floor
  ld de,(NOUTFLO)
  jp emitW

.ffmf:
  sub $BA        ; n, SQR 0 to ATN 7
  ld (XPHSEL),a
  cp 1           ; RND alone
  jr nz,.ffm1
  call rndUse
  jr .ffm2

.ffm1:
  call mfUse     ; the maths module

.ffm2:
  ld de,MF_ENT   ; LD A,n: CALL it
  jp mfCallA

; Emit LD DE,right, LD A,n for record
; RGI's operation, and CALL the binary
; helper; for ^, CALL MF_POW. Main
; registers change.

fOper:
  ld a,$11       ; LD DE,right
  call emitW
  ld a,(RGI)     ; this record
  call rgOp      ; its operation
  cp RG_FPOW     ; ^?
  jr nz,.fob
  call mfUse     ; the maths module
  ld hl,(NOUTMF)
  ld de,MF_PWR
  jp callRel     ; CALL MF_POW

.fob:
  cp RG_REL      ; a relation?
  jr nz,.foa
  ld a,16        ; the comparison
  call xpSelect
  ld a,(RGI)     ; this record
  call rgValA    ; E = its mask
  ld hl,(NOUTCMP)   ; F32CMP
  jr .fohl

.foa:
  cp RG_AND      ; AND, OR, XOR?
  jr c,.foi
  cp RG_XOR+1
  jr nc,.foi
  sub RG_AND-1   ; 1, 2, 3
  push af        ; n
  ld a,32+8      ; logic and floor
  call xpSelect
  pop de         ; D = n
  ld e,d         ; n
  ld hl,(NOUTLOG)   ; F32LOG
  jr .fohl

.foi:
  cp RG_IDIV     ; \ is 0
  ld e,0
  jr z,.fodm
  cp RG_MOD      ; MOD is 1
  jr nz,.fof
  inc e

; \ and MOD: LD A,n, CALL F32IDM and JP
; C to the DIVISION BY ZERO hook.

.fodm:
  push de        ; n
  ld a,64+8+4    ; conversions, floor
  call xpSelect
  ld a,1         ; and the hooks
  ld (MODIDIV),a
  pop de         ; n
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e         ; n
  rst $08
  ld hl,(NOUTI16)   ; the conversions
  ld de,I6_IDM
  call callRel   ; CALL F32IDM
  ld a,$DA       ; JP C,hook
  ld de,(NOUTDIV)
  jp emitW

; LD A,E and CALL HL.

.fohl:
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e
  rst $08
  ex de,hl       ; the helper
  ld a,$CD       ; CALL it
  jp emitW

.fof:
  sub RG_ADD     ; + 0, - 1, * 2
  cp 3           ; or /?
  jr c,.fo1
  ld a,3         ; / is 3

.fo1:
  ld e,a         ; n
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e
  rst $08
  ld a,1         ; the arithmetic
  call xpSelect  ; core
  ld a,$CD       ; CALL the helper
  ld de,(NOUTBIN)
  jp emitW

; Emit a CALL of the conversion module's
; entry at offset DE. BC survives; A, DE
; and HL change.

i16Call:
  ld hl,(NOUTI16)
  jp callRel     ; relocated entry
