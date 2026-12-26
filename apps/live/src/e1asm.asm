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

; long field.
; 1 if negative, 1 if
; too big, the number,
; the name.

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
  ld c,a         ; previous character

.prep:           ; Upper case, tabs to
  ld a,(hl)      ; spaces, to a comment.
  or a
  jr z,.cut
  cp ';'
  jr z,.cut
  cp $22
  jr nz,.plain
  ld a,c         ; leave '"' alone
  cp ' '
  ld a,(hl)
  jr z,.quoted

.plain:
  cp 9
  jr nz,.upper
  ld a,' '

.upper:
  call upper
  ld c,a
  ld (hl),a
  inc hl
  jr .prep

; Copy before folding case or commas.
; Leave just the opening quote as a
; token for asData. No mixed items.

.quoted:
  inc hl
  push hl
  ld de,AsBytes
  ld c,0

.copy:
  ld a,(hl)
  inc hl
  cp $22
  jr z,.endq
  ld (de),a
  sub 32
  cp 95
  jp nc,synErr
  inc de
  inc c
  jr .copy

.endq:
  call skipSp
  jr z,.only
  cp ';'
  jp nz,synErr

.only:
  pop hl
  ld a,c
  ld (AsLen),a

.cut:
  ld (hl),0
  pop de
  ex de,hl
  call trimEnd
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
  call cmpBytes
  jr nz,.notdef
  ld a,(hl)
  cp ' '
  jr nz,.notdef
  call skipSp
  jr z,.notdef
  call .named
  call noOper
  ld a,(VwSource)
  and 2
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
  ld b,a         ; length from getNm
  push hl
  ex de,hl
  call hexAll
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
  call skipSp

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
  ld de,0
  call nextArg
  jr z,.onlyOp
  ld d,h
  ld e,l
  call nextArg
  jp nz,synErr   ; Three operands.

.onlyOp:
  ld (Op2At),de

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
  jr .classify

.found:
  call asEmit
  or a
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
  ld b,2         ; operand mask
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

asData:
  ld a,(VwSource)   ; Decimal after F3.
  and 2
  ld (VDec),a
  ld a,c
  ld (AsKind),a
  ld a,b
  ld (PvMark),a
  ld hl,(OpsAt)
  ld c,0
  ld a,(hl)
  cp $22
  jr nz,.items
  dec b          ; DB only
  jp z,synErr
  ld a,(AsLen)
  or a
  jp z,synErr
  ld a,5         ; byte line + bit 6
  ld (AsKind),a
  ret

.items:
  or a
  jr z,.end

.next:
  push hl
  call nextArg
  ld (DatNext),hl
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
  ld a,(hl)
  or a
  jr nz,.next

.end:
  ld a,c
  ld (AsLen),a
  or a
  ret

; Split one operand in place. Keep BC
; and DE. HL at the next item or NUL
; (Z). Spaces in (IX + 5) and ' ' stay
; inside the operand. Quoted DB text
; has already been copied by asLine.

nextArg:
  ld a,(hl)
  cp ','
  jp z,synErr    ; Missing operand.
  cp '('
  jr nz,.literal

.indirect:
  inc hl
  ld a,(hl)
  or a
  ret z          ; opCls rejects it.
  cp ')'
  jr nz,.indirect
  jr .more

.literal:
  cp $27
  jr nz,.scan
  inc hl
  call skipSp

.scan:
  ld a,(hl)
  or a
  ret z
  cp ','
  jr z,.comma
  cp ' '
  jr z,.space

.more:
  inc hl
  jr .scan

.space:
  ld (hl),0
  inc hl
  call skipSp
  cp ','
  ret nz

.comma:
  ld (hl),0
  inc hl
  call skipSp
  jp z,synErr    ; Trailing comma.
  ret

; AsMnem for the mnemonic at HL.

mnFind:
  ex de,hl
  ld hl,FmMnem
  ld b,FMMNN
  ld c,0
  call wordId
  jp c,synErr
  ld a,c
  ld (AsMnem),a
  ret

; B table entries starting at ID C.
; Carry if no entry matches DE.

wordId:
  call strEq
  ret z
  inc c
  djnz wordId
  scf
  ret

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
  and $DF
  pop de
  ret

.ne:
  pop de
  jp strSkip

; The operand at HL: its class and
; keyword to DE's two bytes, its value
; to IX. B is 1 for the first operand.

opCls:
  ld (OpDesc),de
  ld a,b
  ld (OpBit),a
  ld a,(NoKw)
  and b
  jr nz,.notKw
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

; Only indirect operands lose a
; bracket during classification.
; Work on a copy so retries see the
; original operand and its spaces.

  ld de,AsBytes

.copy:
  ld a,(hl)
  ldi
  or a
  jr nz,.copy
  ld hl,AsBytes
  dec de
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
  ld a,(OpBit)
  dec a
  jr nz,.value
  ld a,c
  sub FMBIT      ; BIT, RES, SET
  cp 3
  jr c,.number

.value:
  call vImm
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

; Reuse the bit and RST operands of the
; listing. The form matcher checks the
; mnemonic.

  or a
  jr z,.rst
  cp 8
  jr nc,.rst
  add a,FMN1-1
  jr .digit

.rst:
  and $C7        ; only 00,08,..38
  jp nz,synErr
  ld a,(ix+3)
  rrca
  rrca
  rrca
  add a,32       ; fifth G0Fam row
  call cbReg

.digit:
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
  ld b,FMOPN
  ld c,1
  ld hl,FmOper
  call wordId
  pop hl
  ret c
  push hl
  ld hl,FmOpCl-1
  ld b,0
  add hl,bc
  ld a,(hl)
  dec a          ; keyword class 1
  pop hl
  ld a,c
  ret z
  scf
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

; Each rotate, shift and bit mnemonic
; appears only in CB, DD CB or FD CB.
; All others use base, ED, DD or FD.

  ld a,(AsMnem)
  sub FMRLC
  cp 10
  jr c,.cb
  xor a

.group:
  ld bc,0        ; 256 opcodes
  ld ix,grRow
  cp 2
  jr nz,.try
  ld bc,$7C40    ; ED 40..BB
  ld ix,edRow

.try:
  call .range
  ret nc
  or a
  jr nz,.step
  inc a          ; skip CB

.step:
  inc a
  cp 5
  jr c,.group
  scf
  ret

.cb:
  sub 7
  jr nc,.bits
  add a,7
  cp 6
  jr nz,.rot
  inc a          ; skip SLL

.rot:
  rlca
  rlca
  rlca
  ld b,8
  jr .first

.bits:
  inc a
  rrca
  rrca
  ld b,64

.first:
  ld c,a
  ld ix,cbRow
  ld a,1
  call .range
  ret nc
  ld a,5
  call .range
  ret nc
  ld a,6

; IX makes each row. A group, C first
; opcode and B count. Preserve these
; for another prefix on failure.

.range:
  ld (FmGrp),a
  push bc

.each:
  push bc
  ld a,(FmGrp)
  or a           ; Z for base
  ld a,c
  call .make
  call nc,rowFits
  pop bc
  jr c,.miss
  jr z,.hit

.miss:
  inc c
  djnz .each
  ld a,(FmGrp)
  scf

.hit:
  pop bc
  ret

.make:
  jp (ix)

rowFits:
  ld hl,FmRow+1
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
  ld de,FmRow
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
  ld hl,FmRow+2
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
  call plusA
  ld a,(hl)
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
  ld a,h         ; byte or displacement
  or a
  jp nz,rngErr
  bit 2,b        ; only index offsets
  ret z          ; must fit 7 bits
  bit 7,l
  ret z
  jp rngErr

; Add a reference: offset C, field A and
; the name of value IX with its
; constant, as the packed row's long
; field.

addRef:
  push bc
  ld b,a
  ld hl,AsRefN   ; Room for one more?
  ld a,(hl)
  cp REFMAX
  ld a,3
  jp nc,asErr
  ld a,(hl)
  inc (hl)
  add a,a
  add a,a
  add a,a
  ld hl,AsRefs
  call plusA
  ld (hl),c
  inc hl
  ld (hl),b
  inc hl
  ld (hl),0
  inc hl
  push hl
  push ix
  pop hl
  ld de,5
  add hl,de
  ex de,hl
  push ix
  ld a,(de)
  cp '$'
  ld hl,NONE     ; not a name's slot
  call nz,nmSlot
  pop ix
  jp c,asErr
  ex de,hl
  pop hl
  ld a,(ix+3)
  ld b,(ix+4)
  ld c,a
  or b
  ld a,1         ; the name alone
  jr z,.form
  inc a

.form:
  ld (hl),a
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),c
  inc hl
  ld (hl),b
  pop bc
  or a
  ret

; The constant at HL, + or - and up to
; 32767 in decimal, signed in HL.

vConst:
  ld a,(hl)
  cp '+'
  jr z,.sign
  cp '-'
  jp nz,synErr

.sign:
  push af
  inc hl
  call skipSp
  call strEnd
  ld a,e
  sub l
  jp z,synErr
  ld b,a
  call decRun
  ld a,h
  rlca
  or (ix+2)
  rra
  jp c,rngErr
  pop af
  cp '-'
  ret nz
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
  ret

; HL the slot of the name at DE, made if
; it is new. A new name stays undefined
; until a line defines it. Carry if TAS
; would not read it as a name.

nmSlot:
  ld hl,FmOper   ; a register or
                 ; condition
  ld b,FMOPN
  call wordId
  ld a,1
  ccf
  ret c
  ld hl,NoName
  ld b,4
  call wordId
  ld a,1
  ccf
  ret c
  push de
  call intern
  pop de
  ret nc
  ld hl,(PjSyms)
  inc hl
  push hl
  ld hl,(PjCap)
  ld a,h
  rrca
  rrca
  rrca
  push de
  ld e,a         ; an eighth stays free
  ld d,0
  or a
  sbc hl,de
  pop de
  ex (sp),hl
  ld a,E_FULL
  pop bc
  or a
  sbc hl,bc
  add hl,bc
  jr c,.room
  scf
  ret nz

.room:
  ld (PjSyms),hl
  ld hl,(InSlot)
  push hl
  call symAt
  ex de,hl
  ld bc,8
  ldir
  call cDirty
  ld hl,nmNewN
  ld a,(hl)
  inc (hl)
  add a,a
  ld hl,nmNew
  call plusA
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  ex de,hl
  or a
  ret

; Undo symbol slots made for a refused
; line, in reverse order. Keeps A, sets
; carry.

nmUndo:
  push af
  ld hl,nmNewN
  ld b,(hl)
  ld (hl),0
  inc b
  jr .next

.slot:
  push bc
  ld a,b
  add a,a
  ld hl,nmNew-2
  call plusA
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  call symAt
  ld b,8
  call zeroB
  call cDirty
  ld hl,(PjSyms)
  dec hl
  ld (PjSyms),hl
  pop bc

.next:
  djnz .slot
  pop af
  scf
  ret

; An equate has no colon, so TAS would
; read one of its operations. One that
; is an equate already is private, and
; there .end is no operation. Keeps HL.

noOper:
  push hl
  ld de,AsDefN
  ld hl,FmMnem
  ld b,FMMNN
  call wordId
  ld hl,NoEqu
  ld b,10
  call c,wordId
  jr c,.free
  call intern
  jp c,synErr
  call symAt
  ld de,8
  add hl,de
  ld a,(hl)
  and 3
  cp 2
  jp nz,synErr

.free:
  pop hl
  ret

NoName:          ; ends with bit 7
  DB "IX",200,"IX",204,"IY",200,"IY",204

; TAS's directives. DB is hex, as a
; name.

NoEqu:
  DB "OR",199,"D",211,"D",215,"EQ",213
  DB "EN",196
  DB "ALIG",206,"INCBI",206,"CST",210
  DB "PST",210,"IST",210

; vParse for mnemonic C's immediate, in
; decimal after F3 unless C jumps.

vImm:
  ld a,c
  sub FMJP
  cp 2           ; JP or CALL
  jr c,vParse
  ld a,c
  or 2
  cp 10          ; JR or DJNZ
  jr z,vParse
  ld a,(VwSource)
  and 2
  jr z,vParse    ; Hex.
  ld (VDec),a
  call vParse
  push af
  xor a
  ld (VDec),a
  pop af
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
  call trimEnd
  jp z,synErr
  ld b,a
  call vZero
  ld a,(hl)
  cp '$'
  jr z,.dollar
  cp '%'
  jr z,.binary
  cp $27
  jr z,.char
  cp '-'
  jr z,.minus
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
  ld (ix+0),1
  call skipSp
  ret z
  call vConst    ; NAME+n or NAME-n
  jr .at

.number:
  ld a,(VDec)    ; Hex, or decimal in a
  or a           ; displacement.
  jp z,hexRun
  jp decRun

.dollar:
  ld (ix+0),1    ; as a name, with n of
  ld (ix+5),a    ; $+n or $-n in
  dec b          ; decimal.
  ret z
  inc hl
  call vConst

.at:
  ld (ix+3),l
  ld (ix+4),h
  ret

.binary:
  dec b
  jp z,synErr
  inc hl
  jp binRun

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

; Copy the name at HL to 8 bytes at DE,
; padded with spaces; HL after it. Carry
; if it is longer than 8.

getNm:
  push hl
  ld b,0

.char:
  ld a,(hl)
  call nmChar
  jr c,.end
  inc b
  inc hl
  jr .char

.end:
  ex (sp),hl
  ld a,b
  cp 9
  ccf
  push af        ; length and overflow
  call nc,cpPad
  pop af
  pop hl
  ret

; Strip trailing spaces between HL
; and DE. LineBuf holds 126 bytes,
; so low-byte subtraction suffices.
; Return A length and Z if empty.

trimEnd:
  ld a,e
  sub l
  ret z
  dec de
  ld b,a
  ld a,(de)
  cp ' '
  ld a,b
  ret nz
  xor a
  ld (de),a
  jr trimEnd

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
