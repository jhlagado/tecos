; f32 assignments without slots. When
; exprLet has an f32 target, f32Let has
; the parser record the value, with
; f32 and integer scalars, numeric
; literals, + - * / and negation, and
; emits calls of the binary and unary
; helpers on the values themselves: a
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
; X in place. Anything else goes on to
; exprLet with nothing emitted.

; F32MD is how the value is used: 0
; stored in an f32, 1 in an integer, 2
; tested by IF, 3 left for fXpr.

F32MD     EQU   RGCHKS

; RGFACT holds up to eight literals'
; f32 bytes, RGK counts them, and
; RGSTART is the compile-time stack:
; a record's number, or 80h plus a
; temporary's.

; Compile V = value when TARGTYPE says V
; is an f32, its cell in TARGCELL and
; the value at XPSOURCE. Jumps to the
; next statement when it compiles it;
; else returns, and exprLet goes on.
; Main registers change.

f32Let:
  ld a,(TARGTYPE)   ; an f32 or an
  cp 2           ; integer target?
  ret nc         ; a string: no
  ld (F32MD),a   ; how it is stored
  call f32Rec    ; recorded?
  ret nz         ; no
  call spendSt   ; nothing after it?
  ret nz         ; more follows
  ld a,(RGCOUNT)    ; the records
  cp 2           ; an operation?
  ret c          ; a value alone
  push hl        ; the source cursor
  call f32Emit   ; the code
  pop hl         ; the cursor
  pop af         ; our return
  jp nextStmt    ; done

; Compile IF's condition at HL as f32
; code, then its test, LD A,(T0+3) and
; OR A for a relation's -1 or 0, else
; the exponent's bits, and JP Z to the
; false branch, and jump on to ifAfter
; for THEN or GOTO, dropping our
; return. Carry, with HL back at the
; condition and nothing emitted, when
; it is not one. Main registers change.

f32If:
  rst $20        ; past spaces
  ld (XPSOURCE),hl  ; its start
  push hl        ; kept
  ld a,2         ; a condition
  ld (F32MD),a
  call f32Rec    ; recorded?
  jr nz,.ifn     ; no
  rst $20        ; the next byte
  cp $A7         ; THEN?
  jr z,.ifk
  cp $89         ; or GOTO?
  jr nz,.ifn

.ifk:
  ld a,(RGCOUNT)    ; an operation?
  cp 2
  jr c,.ifn      ; a value alone
  push hl        ; after it
  call f32Emit   ; the value in T0
  pop hl         ; after it
  push hl
  call elMatch   ; an ELSE of its own?
  call z,elPush  ; DE = its code
  call nz,nextLine
  ld (RGF),de    ; the false branch
  ld a,(RGCOUNT)    ; the last record
  dec a
  call rgOp      ; its operation
  cp RG_REL      ; a relation's -1/0?
  push af        ; Z if so
  xor a          ; T0
  call fTAddr    ; DE = T0
  inc de         ; its sign and
  inc de         ; exponent bytes
  pop af
  jr nz,.ifx     ; not a relation
  inc de         ; byte 3
  ld a,$3A       ; LD A,(T0+3)
  call emitW
  ld a,$B7       ; OR A
  rst $08
  jr .ifj

; LD A,(T0+3), AND 7Fh, LD B,A, LD
; A,(T0+2), AND 80h, OR B: zero when
; the exponent is, as tryIf tests.

.ifx:
  inc de         ; byte 3
  ld a,$3A       ; LD A,(T0+3)
  call emitW
  rst $18        ; AND 7Fh: LD B,A
  DB 3,$E6,$7F,$47
  dec de         ; byte 2
  ld a,$3A       ; LD A,(T0+2)
  call emitW
  rst $18        ; AND 80h: OR B
  DB 3,$E6,$80,$B0

.ifj:
  ld a,$CA       ; JP Z,false
  ld de,(RGF)
  call emitW
  pop hl         ; after it
  pop af         ; drop the start
  pop af         ; and our return
  jp ifAfter     ; THEN or GOTO

.ifn:
  pop hl         ; the start
  scf            ; not one
  ret

; As xpRun, for fXpr's callers, when
; f32 code can compute the value at
; XPSOURCE: it is left in slot 0, as an
; f32, which is what fXpr gives, so Z
; with A = 0, DE slot 0's payload, HL
; and B after the value and XPRTYPE 0.
; A value alone is copied there: an f32
; variable through the loader, which
; checks it, as the expression path
; does. NZ with nothing emitted when it
; cannot, or in a DEF body. Main
; registers change.

f32Xpr:
  ld a,(FNMODE)  ; a DEF body?
  or a
  ret nz         ; keeps the slots
  ld a,3         ; a value for fXpr
  ld (F32MD),a
  call f32Rec    ; recorded?
  ret nz         ; no
  ld (XPTAIL),hl    ; the tail
  ld a,b
  ld (XPREST),a
  push hl        ; after it
  push bc
  ld a,4         ; the slots, as xpRun
  call xpSelect  ; selects them
  call setGo     ; errors
  call xpEmpty   ; the slot top reset
  ld a,(RGCOUNT)    ; an operation?
  dec a
  jr nz,.fxop    ; yes
  call rgOp      ; record 0's operation
  cp RG_FVAR     ; an f32 variable?
  jr z,.fxv
  ld c,0         ; else into T0
  xor a          ; record 0
  call fMat
  jr .fxd

; LD HL,cell, CALL the loader, LD
; (T0),HL and LD (T0+2),DE.

.fxv:
  xor a          ; record 0
  call rgCell    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW
  ld a,$CD       ; CALL the loader
  ld de,(NOUTLOAD)
  call emitW
  xor a          ; T0
  call fTAddr    ; DE = T0
  push de
  ld a,$22       ; LD (T0),HL
  call emitW
  pop de
  inc de         ; T0 + 2
  inc de
  ld a,$ED       ; LD (T0+2),DE
  rst $08
  ld a,$53
  call emitW
  jr .fxd

.fxop:
  call f32Emit   ; the value in T0

.fxd:
  xor a          ; a number
  ld (XPRTYPE),a
  call fTAddr    ; DE = T0, slot 0's
  pop bc         ; B, HL after it
  pop hl
  xor a          ; Z, status 0
  ret

; Record the value at XPSOURCE for f32
; code. Z when it was, with HL after
; it. Main registers change.

f32Rec:
  ld a,2         ; f32 recording
  ld (RGON),a
  xor a          ; nothing yet
  ld (RGCOUNT),a
  ld (RGK),a     ; no literals
  call xpSpan    ; HL, B = the value
  call xpParse   ; A = its status
  ld c,a         ; the status
  xor a          ; zero
  ld (RGON),a    ; recording off
  or c           ; Z: accepted
  ret

; Emit the records. Main registers
; change.

f32Emit:
  ld a,1+4       ; arithmetic and the
  call xpSelect  ; arena
  xor a          ; from record 0,
  ld (RGI),a     ; an empty stack
  ld (RGPOS),a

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
  ld a,c         ; Tk
  push bc        ; kept
  call fTAddr    ; DE = Tk
  pop bc         ; B = the record
  push de        ; Tk
  ld a,b         ; the record
  call rgValA    ; DE = its literal
  ld a,e         ; its number
  add a,a        ; 4 bytes each
  add a,a
  ld hl,RGFACT   ; its f32 bytes
  call rgIdx
  ld e,(hl)      ; the low word
  inc hl
  ld d,(hl)
  inc hl
  push hl        ; the high word's
  ld a,$21       ; LD HL,low word
  call emitW
  pop hl         ; the high word
  ld e,(hl)
  inc hl
  ld d,(hl)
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
  ld a,$CD       ; CALL the helper
  ld de,(NOUTBIN)
  jp emitW

; Emit a CALL of the conversion module's
; entry at offset DE. BC survives; A, DE
; and HL change.

i16Call:
  ld hl,(NOUTI16)
  jp callRel     ; relocated entry
