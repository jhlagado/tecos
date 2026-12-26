; One line of source to a record. HL is
; the text, zero-ended and changed in
; place, and DE the line's address. The
; record is AsLen bytes at AsBytes with
; AsKind 0 code, 1 DB, 2 DW or 5 text.
; AsDefK is 0 none, 1 label or 2 equate,
; with AsDefN, AsDefV and AsDefS (1 if
; negative). AsRefN counts the
; references at AsRefs. Carry and A an
; error: 1 not understood, 2 out of
; range, 3 more than 15 names.

; Offset, field, 1 if fixed, then a name
; or the fixed address.

REFSZ     EQU   11
REFMAX    EQU   15

; A value. 1 if negative, 1 if too big,
; the number, the name.

VALSZ     EQU   13

asLine:
  ld (AsSp),sp
  ld (AsAddr),de
  xor a
  ld (AsLen),a
  ld (AsKind),a
  ld (AsDefK),a
  ld (AsRefN),a
  ld (VDec),a
  push hl

.prep:           ; Upper case, tabs to
  ld a,(hl)      ; spaces, to a comment.
  or a
  jr z,.cut
  cp ';'
  jr z,.cut
  cp 9
  jr nz,.upper
  ld a,' '

.upper:
  call upper
  ld (hl),a
  inc hl
  jr .prep

.cut:
  ld (hl),0
  pop de

.trim:
  or a
  sbc hl,de
  add hl,de
  jr z,.start
  dec hl
  ld a,(hl)
  cp ' '
  jr nz,.start
  ld (hl),0
  jr .trim

.start:
  ex de,hl
  call skipSp
  ret z          ; Nothing.
  call nmStart
  jr c,.instr
  push hl        ; A name: a label or
  ld de,AsDefN   ; an equate, or else
  call getNm     ; a mnemonic.
  push af        ; Carry if too long.
  ld a,(hl)
  cp ':'
  jr z,.label
  cp ' '
  jr nz,.notdef
  call skipSp
  ld de,EquWord
  ld b,3

.equ:
  ld a,(de)
  cp (hl)
  jr nz,.notdef
  inc de
  inc hl
  djnz .equ
  ld a,(hl)
  cp ' '
  jr nz,.notdef
  call skipSp
  jr z,.notdef
  call .named
  ld a,(VwDec)
  ld (VDec),a
  ld ix,Val1
  call vParse
  ld a,(ix+0)
  or a
  jp nz,synErr   ; Not a number.
  ld a,1
  call vNum
  ld (AsDefV),hl
  ld a,(ix+1)
  ld (AsDefS),a
  ld a,2
  ld (AsDefK),a
  or a
  ret

.named:          ; The name, pushed with
  pop bc         ; its carry if too
                 ; long,
  pop af         ; must not read as a
  jp c,synErr    ; number.
  pop de
  push bc
  push hl
  call nmHex
  pop hl
  ret nz
  jp synErr

.label:
  call .named
  ld a,1
  ld (AsDefK),a
  inc hl
  call skipSp
  ret z
  jr .instr

.notdef:
  pop af
  pop hl

.instr:
  call asNorm
  ld d,h         ; The mnemonic, to a
  ld e,l         ; space or the end.

.mn:
  ld a,(hl)
  or a
  jr z,.mnEnd
  cp ' '
  jr z,.mnSp
  inc hl
  jr .mn

.mnSp:
  ld (hl),0
  inc hl

.mnEnd:
  ld (OpsAt),hl
  ex de,hl
  ld a,(hl)      ; DB and DW.
  cp 'D'
  jr nz,.code
  inc hl
  ld a,(hl)
  inc hl
  ld c,(hl)
  dec hl
  dec hl
  inc c
  dec c
  jr nz,.code
  cp 'B'
  ld b,2
  ld c,1
  jp z,asData
  cp 'W'
  ld b,1
  ld c,2
  jp z,asData

.code:
  call mnFind
  xor a
  ld (NoKw),a
  ld (OpHexy),a
  ld hl,(OpsAt)
  ld (TxEnd),hl
  ld a,(hl)
  or a
  jr z,.saved
  push hl

.c1:
  ld a,(hl)
  or a
  jr z,.one
  cp ','
  jr z,.two
  inc hl
  jr .c1

.two:
  ld (hl),0
  inc hl
  ld (Op2At),hl

.c2:
  ld a,(hl)
  or a
  jr z,.both
  cp ','
  jp z,synErr    ; Three operands.
  inc hl
  jr .c2

.one:
  ld de,0
  ld (Op2At),de

.both:
  ld (TxEnd),hl
  pop hl

.saved:
  ld hl,(TxEnd)  ; The operands' text,
  ld de,(OpsAt)  ; kept for a retry.
  or a
  sbc hl,de
  inc hl
  ld (TxLen),hl
  xor a
  call txCopy

; A register of hex digits alone, such
; as BC or (C), is tried as a number
; when no form takes the register:
; NoKw's bits 0 and 1 mark the operands
; read so.

.classify:
  call opsCls
  call tryM
  jr nc,.found

.retry:
  ld a,(NoKw)
  inc a
  cp 4
  jp nc,synErr
  ld (NoKw),a
  ld b,a
  ld a,(OpHexy)
  cpl
  and b
  jr nz,.retry   ; Not all hex.
  ld a,1
  call txCopy
  jr .classify

.found:
  call asEmit
  or a
  ret

; Copy the operands' text to AsBytes, or
; back with A not 0.

txCopy:
  ld hl,(OpsAt)
  ld de,AsBytes
  ld bc,(TxLen)
  or a
  jr z,.go
  ex de,hl

.go:
  ldir
  ret

; Class and value of each operand, to
; UOps, Val1 and Val2.

opsCls:
  xor a
  ld (UOps),a
  ld (UOps+2),a
  ld hl,(OpsAt)
  ld a,(hl)
  or a
  ret z
  ld ix,Val1
  ld de,UOps
  ld b,1
  call opCls
  ld hl,(Op2At)
  ld a,h
  or l
  ret z
  ld ix,Val2
  ld de,UOps+2
  ld b,0
  jp opCls

; The form for UOps, NC; (IX) alone, but
; in JP, is (IX+0), tried next.

tryM:
  call fmMatch
  ret nc
  ld hl,UOps
  ld ix,Val1
  call ixZero
  jr z,.again
  ld hl,UOps+2
  ld ix,Val2
  call ixZero
  scf
  ret nz

.again:
  jp fmMatch

; Z if the name at AsDefN is hex digits
; alone, so would read as a number.

nmHex:
  ld hl,AsDefN

hexNm:           ; Or the name at HL.
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  ret z
  call hexVal
  jr c,.no
  inc hl
  djnz .char
  xor a
  ret

.no:
  or 1
  ret

; "EQU", in " EQU ".

EquWord   EQU   EquTxt+1

; Errors: A the number, back to asLine's
; caller with carry.

synErr:
  ld a,1
  jr asErr

rngErr:
  ld a,2

asErr:
  ld sp,(AsSp)
  scf
  ret

asData:
  ld a,(VwDec)   ; Decimal, with VwDec.
  ld (VDec),a
  ld a,c
  ld (AsKind),a
  ld a,b
  ld (PvMark),a
  ld hl,(OpsAt)
  ld c,0
  ld a,(hl)
  or a
  jr z,.end

.next:
  push hl

.scan:
  ld a,(hl)
  or a
  jr z,.last
  cp ','
  jr z,.comma
  inc hl
  jr .scan

.comma:
  ld (hl),0
  inc hl
  ld (DatNext),hl
  jr .value

.last:
  ld hl,0
  ld (DatNext),hl

.value:
  pop hl
  push bc
  ld ix,Val1
  call vParse
  pop bc
  ld hl,AsBytes
  ld b,0
  add hl,bc
  ld (hl),b
  inc hl
  ld (hl),b
  push bc
  call pVal
  pop bc
  ld a,(PvMark)
  cp 1
  jr nz,.byte
  inc c

.byte:
  inc c
  ld hl,(DatNext)
  ld a,h
  or l
  jr nz,.next

.end:
  ld a,c
  ld (AsLen),a
  or a
  ret

; Runs of spaces to one, and none beside
; a comma, in place at HL. Keeps HL.

asNorm:
  push hl
  ld d,h
  ld e,l

.next:
  ld a,(hl)
  ld (de),a
  or a
  jr z,.done
  inc hl
  cp ' '
  jr z,.space
  inc de
  jr .next

.space:
  ld a,(hl)
  cp ' '
  jr nz,.after
  inc hl
  jr .space

.after:
  cp ','
  jr z,.next     ; Drop it.
  dec de
  ld a,(de)
  inc de
  cp ','
  jr z,.next
  inc de         ; Keep it.
  jr .next

.done:
  pop hl
  ret

; AsMnem for the mnemonic at HL.

mnFind:
  ex de,hl
  ld hl,FmMnem
  ld c,0

.each:
  call strEq
  ld a,c
  ld (AsMnem),a
  ret z
  inc c
  cp FMMNN-1
  jr nz,.each
  jp synErr

; Z if the text at HL, ended by bit 7,
; is the text at DE, ended by 0. HL to
; the next text either way. Keeps BC,
; DE.

strEq:
  push de

.cmp:
  ld a,(hl)
  and $7F
  ex de,hl
  cp (hl)
  ex de,hl
  jr nz,.ne
  inc de
  bit 7,(hl)
  inc hl
  jr z,.cmp
  ld a,(de)
  or a
  pop de
  ret

.ne:
  pop de

; HL past the text at HL, ended by bit
; 7; NZ. Keeps all else.

strSkip:
  bit 7,(hl)
  inc hl
  jr z,strSkip
  ret

; The operand at HL: its class and
; keyword to DE's two bytes, its value
; to IX. B is 1 for the first operand.

opCls:
  ld (OpDesc),de
  ld a,b
  ld (OpFirst),a
  ld c,1         ; This operand's bit.
  or a
  jr nz,.bit
  inc c

.bit:
  ld a,c
  ld (OpBit),a
  ld a,(NoKw)
  and c
  jr nz,.notKw
  ld a,1
  call litFind
  jr c,.notKw
  ld c,a
  call hexKw
  ld a,c
  ld c,1
  jp nz,.set     ; A keyword.
  push af
  ld a,(OpBit)   ; Of hex digits.
  ld b,a
  ld a,(OpHexy)
  or b
  ld (OpHexy),a
  pop af
  jp .set

.notKw:
  ld a,(hl)
  cp '('
  jr nz,.plain
  call strEnd
  dec de
  ld a,(de)
  cp ')'
  jr nz,.plain
  xor a
  ld (de),a      ; The bracket off.
  inc hl
  ld a,(hl)
  cp 'I'
  jr nz,.ind
  inc hl
  ld a,(hl)
  ld c,4
  cp 'X'
  jr z,.index
  inc c
  cp 'Y'
  jr z,.index
  dec hl
  jr .ind

.index:
  push hl
  inc hl
  call skipSp
  jr z,.zero     ; (IX ) is (IX+0).
  cp '+'
  jr z,.plus
  cp '-'
  jr z,.disp
  pop hl         ; (IXY): a value.
  dec hl
  jr .ind

.zero:
  pop de
  call vZero
  jr .set

.plus:
  inc hl

.disp:
  pop de
  push bc
  call vDecimal
  pop bc
  jr .set

.ind:
  ld c,3
  push bc
  call vParse
  pop bc
  jr .set

.plain:
  ld a,(AsMnem)  ; RST's and IM's, and
                 ; the
  cp FMRST       ; bit of BIT, RES and
  jr z,.number   ; SET, are keywords.
  cp FMIM
  jr z,.number
  ld c,a
  ld a,(OpFirst)
  or a
  jr z,.value
  ld a,c
  cp FMBIT
  jr z,.number
  cp FMRES
  jr z,.number
  cp FMSET
  jr z,.number

.value:
  call vParse
  ld c,2
  jr .set

.number:
  call vDecimal  ; As the table writes
                 ; it.
  ld a,(ix+0)
  or (ix+1)
  or (ix+2)
  or (ix+4)
  jp nz,synErr
  ld a,(ix+3)
  cp 100
  jp nc,synErr
  ld hl,LitBuf+8
  ld c,'0'

.tens:
  cp 10
  jr c,.units
  sub 10
  inc c
  jr .tens

.units:
  ld b,a
  ld a,c
  cp '0'
  jr z,.one
  ld (hl),a
  inc hl

.one:
  ld a,b
  add a,'0'
  ld (hl),a
  inc hl
  ld (hl),0
  ld hl,LitBuf+8
  ld a,6
  call litFind
  jp c,synErr
  ld c,6

.set:
  ld de,(OpDesc)
  ex de,hl
  ld (hl),c
  inc hl
  ld (hl),a
  ret

; NZ unless the keyword at HL, without
; brackets, is hex digits alone. Keeps
; BC and HL.

hexKw:
  push hl

.char:
  ld a,(hl)
  inc hl
  or a
  jr z,.out
  cp '('
  jr z,.char
  cp ')'
  jr z,.char
  call hexVal
  jr nc,.char
  or 1

.out:
  pop hl
  ret

; Keyword ID in A for text at HL.
; Fixed builds also take class A.
; Keep HL. Carry if absent.

litFind:
  push hl
  ex de,hl
  ld b,a
  ld c,1
  ld hl,FmOpCl
  push hl
  ld hl,FmOper

.each:
  ex (sp),hl     ; Its class.
  ld a,(hl)
  inc hl
  ex (sp),hl
  cp b
  jr z,.cmp
  call strSkip
  jr .skip

.cmp:
  call strEq
  jr z,.found

.skip:
  inc c
  ld a,c
  cp FMOPN+1
  jr nz,.each
  scf

.found:
  pop hl
  pop hl
  ld a,c
  ret

; If the operand at HL is (IX) or (IY),
; make it (IX+0) with IX's value, and
; set Z.

ixZero:
  ld a,(hl)
  cp 1
  ret nz
  inc hl
  ld a,(hl)
  dec hl
  ld c,4
  cp FMOPIX
  jr z,.make
  inc c
  cp FMOPIY
  ret nz

.make:
  ld (hl),c
  call vZero
  cp a
  ret

; Match AsMnem and UOps in FmGrp,
; leaving the form in FmRow. Carry if
; none.

fmMatch:
  ld c,0

.group:
  ld a,c
  ld (FmGrp),a
  call cbGrp
  jr nz,.g0
  push bc
  call cbMatch
  pop bc
  ret nc
  jr .after

.g0:
  cp 2           ; All but ED by rule:
  jr z,.table    ; each opcode's row in
  push bc        ; turn.
  xor a

.op:
  push af
  ld c,a
  ld a,(FmGrp)
  or a
  ld a,c
  call grRow
  jr c,.nop
  ld a,(AsMnem)  ; The mnemonic first,
  ld hl,FmRow+1  ; here: most rows end
  cp (hl)        ; on it.
  jr nz,.nop
  call rowFits   ; Then both operands.
  jr nz,.nop
  pop af         ; NC: AF was pushed so
  pop bc         ; from the first try.
  ret

.nop:
  pop af
  inc a
  jr nz,.op
  pop bc
  jr .after

.table:
  ld hl,FmG2     ; ED: the stored rows.
  ld b,FMG2N

.form:
  push bc
  push hl
  call rowOk     ; Z: this row.
  pop hl
  pop bc
  ret z
  inc hl
  inc hl
  inc hl
  inc hl
  djnz .form

.after:
  ld a,(FmGrp)
  inc a
  ld c,a
  cp 7
  jr nz,.group
  scf
  ret

; NC with FmAt at FmRow if a row of
; FmGrp, a CB group, fits AsMnem and
; UOps; the rows of the mnemonic are
; made in turn. Carry if none.

cbMatch:
  ld a,(AsMnem)
  sub FMRLC
  ret c
  cp 7
  jr nc,.bits
  cp 6           ; SRL: y is 7.
  jr nz,.rot
  inc a

.rot:
  rlca
  rlca
  rlca
  ld c,a         ; The first opcode,
  ld b,8         ; and eight.
  jr .each

.bits:
  sub 7
  cp 3
  ccf
  ret c          ; Not BIT, RES or SET.
  inc a
  rrca
  rrca
  ld c,a         ; 40h, 80h or C0h,
  ld b,64        ; and 64.

.each:
  push bc
  ld a,c
  call cbRow
  jr c,.no
  call rowFits   ; Both operands; the
  jr nz,.no      ; mnemonic is cbRow's.
  pop bc
  ret

.no:
  pop bc
  inc c
  djnz .each
  scf
  ret

; Z, NC and FmAt at the row if the row
; at FmRow, or (rowOk) at HL, has AsMnem
; and fits UOps.

rowFits:
  ld hl,FmRow

rowOk:
  ld (FmAt),hl
  inc hl
  ld a,(AsMnem)
  cp (hl)
  ret nz
  inc hl
  ld a,(hl)
  call opMap
  ld de,UOps
  call opOk
  ret nz
  inc hl
  ld a,(hl)
  call opMap
  ld de,UOps+2   ; Into opOk.

; Z if table operand A fits the operand
; at DE. Keeps HL.

opOk:
  push hl
  or a
  jr nz,.some
  ld a,(de)
  or a
  jr .out

.some:
  ld c,a
  ld b,0
  ld hl,FmOpCl-1
  add hl,bc
  ld a,(de)
  cp (hl)
  jr nz,.out
  cp 1
  jr z,.id
  cp 6
  jr z,.id
  xor a
  jr .out

.id:
  inc de
  ld a,(de)
  dec de
  cp c

.out:
  pop hl
  ret

; Emit the chosen form with the
; fields of Val1 and Val2.

asEmit:
  ld hl,AsBytes
  ld b,4
  call zeroB
  ld hl,AsBytes
  ld de,(FmAt)
  ld a,(FmGrp)
  ld c,a
  ld b,1         ; The first field.
  or a
  jr z,.op
  push hl
  ld hl,GrpPre
  ld b,0
  add hl,bc
  ld a,(hl)
  pop hl
  ld (hl),a
  inc hl
  ld b,2
  ld a,c
  cp 5
  jr c,.op
  ld (hl),$CB    ; DD CB d op.
  inc hl
  inc hl

.op:
  ld a,(de)
  ld (hl),a
  ld a,b
  ld (AsCur),a
  ld hl,(FmAt)
  inc hl
  inc hl
  ld a,(hl)
  push hl
  ld ix,Val1
  call opFld
  pop hl
  inc hl
  ld a,(hl)
  ld ix,Val2
  call opFld
  ld a,(FmGrp)
  cp 5
  ld a,4
  jr nc,.len
  ld a,(AsCur)

.len:
  ld (AsLen),a
  ret

GrpPre:   DB    0,$CB,$ED,$DD,$FD,$DD
          DB    $FD

; The field of table operand A, if it
; has one, from IX, at AsCur.

opFld:
  or a
  ret z
  call opMk      ; No marker: no field.
  ret nc
  ld (PvMark),a
  ld a,(AsCur)
  ld c,a
  inc a
  ld b,a
  ld a,(PvMark)
  cp 1
  ld a,b
  jr nz,.step
  inc a

.step:
  ld (AsCur),a

; The value IX for marker PvMark at
; offset C: its bytes, or a reference.

pVal:
  ld a,(ix+0)
  or a
  jr nz,.name
  ld a,(PvMark)
  cp 3
  jr z,.rel
  call vNum
  ex de,hl
  ld hl,AsBytes
  ld b,0
  add hl,bc
  ld (hl),e
  ld a,(PvMark)
  cp 1
  ret nz
  inc hl
  ld (hl),d
  ret

.name:
  ld a,(PvMark)
  ld hl,MkField
  ld e,a
  ld d,0
  add hl,de
  ld a,(hl)
  push ix
  pop hl
  ld de,5
  add hl,de
  ld d,0
  jr addRef

.rel:
  ld a,(ix+1)
  or (ix+2)
  jp nz,rngErr
  ld l,(ix+3)
  ld h,(ix+4)
  push hl
  ld de,(AsAddr)
  ex de,hl
  ld b,0
  add hl,bc
  inc hl
  ex de,hl
  or a
  sbc hl,de      ; The distance:
  sbc a,a        ; back, FFh and a
  cp h           ; byte below 0; on,
  jp nz,rngErr   ; 0 and one from 0.
  xor l
  jp m,rngErr
  ld a,l
  ld hl,AsBytes  ; no reference.
  add hl,bc
  ld (hl),a
  pop hl
  ret

; Marker to field.

MkField:  DB    0,1,3,2,4

; HL the number of value IX, checked for
; marker A: 1 a word, 2 a byte, 4 an
; index displacement.

vNum:
  ld b,a
  ld a,(ix+2)
  or a
  jp nz,rngErr
  ld l,(ix+3)
  ld h,(ix+4)
  ld a,(ix+1)
  or a
  jr z,.pos
  ld de,128
  ld a,b
  cp 1
  jr nz,.neg
  ld de,32768

.neg:
  ex de,hl
  or a
  sbc hl,de
  jp c,rngErr
  ld hl,0
  or a
  sbc hl,de
  ret

.pos:
  ld a,b
  cp 1
  ret z
  ld de,255
  cp 2
  jr z,.limit
  ld de,127

.limit:
  ex de,hl
  or a
  sbc hl,de
  jp c,rngErr
  ex de,hl
  ret

; Add a reference: offset C, field A,
; fixed D, and the name or address at
; HL.

addRef:
  ld e,a
  push hl
  push de
  ld hl,AsRefN   ; Room for one more?
  ld a,REFMAX-1
  cp (hl)
  ld a,3
  jp c,asErr
  ld a,(hl)      ; Its number, and one
  inc (hl)       ; more counted.
  ld l,a
  ld h,0
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,de
  add hl,hl
  add hl,de
  ld de,AsRefs
  add hl,de
  pop de
  ld (hl),c
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  pop hl
  push bc
  ld bc,8
  ldir
  pop bc
  or a
  ret

; vParse in decimal.

vDecimal:
  ld a,1
  ld (VDec),a
  call vParse
  xor a
  ld (VDec),a
  ret

; Value IX from the text at HL,
; zero-ended: a number, $ for the line's
; address, or a name. The text is
; trimmed in place.

vParse:
  call skipSp
  call strEnd

.trim:
  ex de,hl
  or a
  sbc hl,de
  add hl,de
  ex de,hl
  jp z,synErr    ; Empty.
  dec de
  ld a,(de)
  cp ' '
  jr nz,.trimmed
  xor a
  ld (de),a
  jr .trim

.trimmed:
  inc de
  push hl
  ex de,hl
  pop de
  or a
  sbc hl,de
  ld b,l         ; The length.
  ex de,hl
  call vZero
  ld a,(hl)
  cp '$'
  jr z,.dollar
  cp '%'
  jr z,.binary
  cp $27
  jr z,.char
  cp '-'
  jp z,.minus
  call hexAll
  jr z,.number
  ld a,(hl)

.name:
  call nmStart
  jp c,synErr
  push hl
  push ix
  pop hl
  ld de,5
  add hl,de
  ex de,hl
  pop hl
  call getNm
  jp c,synErr
  ld a,(hl)
  or a
  jp nz,synErr
  ld (ix+0),1
  ret

.number:
  ld a,(VDec)    ; Hex, or decimal in a
  or a           ; displacement.
  jr z,hexRun
  jp decRun

.dollar:
  dec b
  jr nz,.dist
  ld hl,(AsAddr)    ; The line's
                    ; address.
  jr .at

.dist:
  inc hl         ; $+n or $-n, n in
  ld a,(hl)      ; decimal.
  ld c,a
  dec b
  jp z,synErr
  cp '+'
  jr z,.sign
  cp '-'
  jp nz,synErr

.sign:
  inc hl
  push bc
  call decRun
  pop bc
  ld a,(ix+2)
  or a
  jp nz,rngErr
  ld e,(ix+3)
  ld d,(ix+4)
  ld hl,(AsAddr)
  ld a,c
  cp '-'
  jr z,.less
  add hl,de
  jr .at

.less:
  or a
  sbc hl,de

.at:
  ld (ix+3),l
  ld (ix+4),h
  ret

.binary:
  dec b
  jp z,synErr
  inc hl
  jr binRun

.char:
  ld a,b
  cp 3
  jp nz,synErr
  inc hl
  ld e,(hl)
  inc hl
  ld a,(hl)
  cp $27
  jp nz,synErr
  ld (ix+3),e
  ret

.minus:
  dec b
  jp z,synErr
  inc hl
  ld (ix+1),1
  jr .number

; Z if the B characters at HL are hex
; digits. Keeps BC and HL.

hexAll:
  push bc
  push hl

.each:
  ld a,(hl)
  call hexVal
  jr c,.no
  inc hl
  djnz .each
  xor a
  jr .out

.no:
  or 1

.out:
  pop hl
  pop bc
  ret

; B digits at HL to value IX's number.

hexRun:
  ld c,16
  jr digRun

binRun:
  ld c,2
  jr digRun

decRun:
  ld c,10

digRun:
  ex de,hl
  ld hl,0

.next:
  ld a,(de)
  call hexVal
  jp c,synErr    ; Not a digit, or not
  cp c           ; one in this base.
  jp nc,synErr
  push de
  call mulAdd
  pop de
  inc de
  djnz .next
  ld (ix+3),l
  ld (ix+4),h
  ret

; HL = HL times C, plus A. An overflow
; marks value IX too big. Keeps BC.

mulAdd:
  push bc
  push af
  ex de,hl       ; DE times C, a bit at
  ld hl,0        ; a time from the top.
  ld b,8

.bit:
  add hl,hl
  call c,setBig
  rl c
  jr nc,.next
  add hl,de
  call c,setBig

.next:
  djnz .bit
  pop af
  pop bc
  add a,l
  ld l,a
  ret nc
  inc h
  ret nz

setBig:
  ld (ix+2),1
  ret

; Digit A's value; carry if not one.

hexVal:
  sub '0'
  ret c
  cp 10
  ccf
  ret nc
  sub 'A'-'0'
  ret c
  cp 6
  ccf
  ret c
  add a,10
  ret

; Value IX to the number 0.

vZero:
  push af
  push bc
  push hl
  push ix
  pop hl
  ld b,5
  call zeroB
  pop hl
  pop bc
  pop af
  ret

; Copy the name at HL to 8 bytes at DE,
; padded with spaces; HL after it. Carry
; if it is longer than 8.

getNm:
  push de
  ld b,8
  ld a,' '

.pad:
  ld (de),a
  inc de
  djnz .pad
  pop de

.char:
  ld a,(hl)
  call nmChar
  jr c,.end
  ld a,b
  cp 8
  jr nc,.over
  ld a,(hl)
  ld (de),a
  inc de

.over:
  inc b
  inc hl
  jr .char

.end:
  ld a,b
  cp 9
  ccf
  ret

; NC if A may be in a name, or (nmStart)
; begin one.

nmChar:
  cp '0'
  ret c
  cp '9'+1
  ccf
  ret nc

nmStart:
  cp '_'
  ret z
  cp 'A'
  ret c
  cp 'Z'+1
  ccf
  ret

; DE at the zero that ends the text at
; HL.

strEnd:
  push hl

.find:
  ld a,(hl)
  or a
  jr z,.end
  inc hl
  jr .find

.end:
  ex de,hl
  pop hl
  ret
