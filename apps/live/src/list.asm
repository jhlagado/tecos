%IF LIVEX

; The listing: each line after its
; address. Lines and references are read
; in order through the cache, and names
; by their slot.

; Set the next line to list to HL, no
; further than the end; lsTop to the
; first line.

lsTop:
  ld hl,0

lsSeek:
  ex de,hl
  ld hl,(PjLines)
  or a
  sbc hl,de
  jr nc,.inside
  ld de,(PjLines)

.inside:
  ex de,hl
  ld (LsLine),hl
  ld de,LsOff    ; Its offset and its
  jp lcTo        ; first reference.

; Read line LsLine's record into LnLen,
; LnFlags and LnSym.

lnRead:
  ld hl,(LsLine)
  jp lnGet

; LsLine less PjLines: carry while a
; line is left. DE is PjLines.

lsLeft:
  ld hl,(LsLine)

; HL less PjLines, DE.

cpLines:
  ld de,(PjLines)
  or a
  sbc hl,de
  ret

; HL the address of the line to list;
; orgAdd that of offset HL. DE PjOrg,
; carry from the add.

lsAddr:
  ld hl,(LsOff)
%ENDIF

orgAdd:
  ld de,(PjOrg)
  add hl,de
  ret

%IF LIVEX

; Step past the line just read.

lnNext:
  ld hl,LsLine   ; LsLine, LsOff, LsRef.
  jp lnStep

; Copy the line's references to RefBuf.

refLoad:
  ld a,(LnFlags)
  and 15
  ld (RefN),a
  ret z
  ld b,a
  ld hl,(LsRef)
  ld (RefIx),hl
  ld de,RefBuf

.one:
  push bc
  ld hl,(RefIx)
  call refAt
  ld bc,8
  ldir
  ld hl,(RefIx)
  inc hl
  ld (RefIx),hl
  pop bc
  djnz .one
  ret

; Read line LsLine, its references, and
; its address in the target, LnAddr.

lnLoad:
  call lnRead
  call refLoad
  call lsAddr
  ld (LnAddr),hl
  ret

; What the line read defines: A 0 for
; nothing, 1 a label, 2 an equate, with
; HL at its symbol slot.

lnKind:
  call symOf
  ret z          ; Defines nothing.
  call symAt
  push hl
  ld de,8
  add hl,de
  ld a,(hl)      ; Its kind.
  pop hl
  ret

; HL the symbol the line read defines,
; and Z if none.

symOf:
  ld hl,(LnSym)  ; Into fdNone.

; Z if HL is FFFFh, none. Keeps HL.

fdNone:
  ld a,h
  and l
  inc a
  ret

; The line's text, as lineText.

lsText:
  call lnKind
  or a
  jr z,.code
  cp 2
  jr z,lsEqu
  call lsLabel
  ld a,(LnLen)
  or a
  ret z
  ld a,' '
  call putc

.code:
  ld a,(LnLen)
  or a
  ret z
  jr lsCode

; The label at symbol slot HL: NAME:.

lsLabel:
  call putNm
  ld a,':'
  jp putc

; The equate at symbol slot HL:
; NAME EQU value.

lsEqu:
  call putNm
  push hl
  ld hl,EquTxt
  call puts
  pop hl
  ld de,9
  add hl,de
  ld a,(hl)      ; Flags.
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  rra
  jr nc,.value
  ld a,'-'       ; Negative: its size.
  call putc
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a

.value:
  jp datW

; Put the name at HL. Keeps HL.

putNm:
  push hl
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  jr z,.end
  call putc
  inc hl
  djnz .char

.end:
  pop hl
  ret

; The line's bytes by its kind.

lsCode:
  ld a,(LnFlags)
  and $70        ; include quote flag
  jr z,.code
  cp $20
  jr z,lsDw
  jr nc,lsQuote
  jr lsDb

.code:
  call fmFind
  jr c,lsRaw
  ld a,(FmLen)
  ld b,a
  ld a,(LnLen)
  cp b
  jp z,lsIns

; Bytes no form fits: DB, without names.

lsRaw:
  xor a
  ld (RefN),a

lsDb:
  ld hl,DbTxt
  ld a,1         ; Bytes.
  jr lsData

lsDw:
  ld hl,DwTxt
  ld a,2         ; Words.

; The line's items, A bytes each, after
; the word at HL. B is the step.

lsData:
  ld b,a
  call puts
  ld c,0

.next:
  ld a,c
  or a
  ld a,','
  call nz,putc
  call fldRef
  jr z,.shown
  ld hl,(LnAddr)
  ld e,c
  ld d,0
  add hl,de
  ld a,(hl)
  bit 1,b        ; A word item?
  jr nz,.word
  call datB
  jr .shown

.word:
  inc hl
  ld h,(hl)
  ld l,a
  call datW

.shown:
  ld a,c         ; The next item, while
  add a,b        ; it starts inside the
  ld c,a         ; line.
  ld hl,LnLen
  cp (hl)
  jr c,.next
  ret

; Data: byte A, or word HL, in hex or,
; with VwDec, in decimal.

datB:
  ld l,a
  ld h,0
  ld a,(VwDec)
  or a
  jp nz,putDec
  ld a,l
  jp putHex2

datW:
  ld a,(VwDec)
  or a
  jp nz,putDec
  jp putHex4

; RAM edits can turn text into binary.
; In that case show the actual bytes.

lsQuote:
  ld hl,(LnAddr)
  ld d,h
  ld e,l
  ld a,(LnLen)
  ld b,a
  ld c,a

.check:
  ld a,(hl)
  inc hl
  cp $22
  jr z,lsDb
  sub 32
  cp 95
  jr nc,lsDb
  djnz .check
  ld hl,DbTxt
  call puts
  ld a,$22
  call putc
  ex de,hl
  ld b,c

.text:
  ld a,(hl)
  call putc
  inc hl
  djnz .text
  ld a,$22
  jp putc

; Find the form for the line's bytes:
; FmRow (FmAt in fixed builds),
; FmCur0 and FmLen. Carry if none.

fmFind:
  ld hl,(LnAddr)
%ELSE

fmFind:
  ld hl,(LnAddr)

fmBytes:
%ENDIF
  ld a,(hl)
  ld c,1
  cp $CB
  jr z,.prefix
  inc c
  cp $ED
  jr z,.prefix
  inc c
  cp $DD
  jr z,.index
  inc c
  cp $FD
  jr z,.index
  ld c,0
  ld a,1
  jr .op

.index:
  inc hl
  ld a,(hl)
  dec hl
  cp $CB
  jr nz,.prefix
  inc c
  inc c
  inc hl
  inc hl

.prefix:
  inc hl
  ld a,2

.op:
  ld (FmCur0),a
  ld (FmLen),a
  ld a,(hl)
  ld (FmOp),a
  ld a,c
  ld (FmGrp),a
  call cbGrp
  jr nz,.g0
  ld a,(FmOp)    ; A CB group: the row
  call cbRow     ; by rule.
  ret c

.ruled:
  ld hl,FmRow
  jr .found

.g0:
  cp 2           ; All but ED by rule.
  jr z,.table
  or a
  ld a,(FmOp)
  call grRow
  ret c
  jr .ruled

.table:
  ld hl,FmG2     ; ED: the stored rows.
  ld b,FMG2N

.search:
  ld a,(FmOp)
  cp (hl)
  jr z,.found
  inc hl
  inc hl
  inc hl
  inc hl
  djnz .search
  scf            ; Not there.
  ret

.found:
  ld (FmAt),hl
  ld a,(FmGrp)
  cp 5
  ld a,4
  jr nc,.long    ; DD CB d op.
  inc hl
  inc hl
  ld a,(hl)
  call opLen
  inc hl
  ld a,(hl)
  call opLen
  ld a,(FmLen)

.long:
  ld (FmLen),a
  or a
  ret

; Z if group A is CB, DD CB or FD CB,
; whose rows cbRow makes. Keeps all but
; flags.

cbGrp:
  cp 1
  ret z
  cp 5
  ret z
  cp 6
  ret

; FmRow, the row of opcode A in FmGrp, a
; CB group. Carry if it has none.
; Keeps nothing.

cbRow:
  ld (FmRow),a
  ld c,a         ; The opcode, xxyyyzzz.
  and 7
  ld e,a         ; Z.
  ld a,(FmGrp)
  cp 5
  jr c,.reg
  ld a,e
  cp 6           ; DD CB and FD CB:
  scf            ; (IX+d) alone.
  ret nz
  ld a,FMIX+1
  jr .have

.reg:
  ld a,e
  call cbReg

.have:
  ld e,a         ; The register operand.
  ld a,c
  rrca
  rrca
  rrca
  and 7
  ld d,a         ; Y.
  ld a,c
  rlca
  rlca
  and 3          ; X.
  jr nz,.bits
  ld a,d         ; A rotate or shift.
  cp 6
  jr c,.rot
  scf
  ret z          ; SLL: none.
  dec a          ; SRL follows SRA.

.rot:
  add a,FMRLC
  ld (FmRow+1),a
  ld a,e
  ld (FmRow+2),a
  xor a
  ld (FmRow+3),a
  ret

.bits:
  add a,FMRLC+6  ; BIT, RES, SET.
  ld (FmRow+1),a
  ld a,d
  or a
  ld a,FMN0
  jr z,.num
  ld a,d
  add a,FMN1-1

.num:
  ld (FmRow+2),a
  ld a,e
  ld (FmRow+3),a
  or a
  ret

; FmRow, the row of opcode A in the
; first group, xxyyyzzz. Carry if none:
; a prefix. 40h to BFh: LD r,r', HALT,
; or an ALU operation on a register; x 3
; z 6, one on n. The rest from G0Slot
; and G0Pool. Keeps nothing.

g0Row:
  ld (FmRow),a
  ld c,a
  and 7
  ld e,a         ; Z.
  ld a,c
  rrca
  rrca
  rrca
  and 7
  ld b,a         ; Y.
  ld a,c
  sub $40
  cp $80
  jr c,g0Mid
  bit 7,c
  jr z,.slot
  set 3,e        ; X 3: the second
                 ; eight.
  ld a,e
  cp 14
  jr nz,.slot
  ld e,FMOPN8    ; An ALU operation on
                 ; n.
  jr g0Alu

.slot:
  ld d,0
  ld hl,G0Slot
  add hl,de
  ld a,(hl)
  ld d,a
  and $3F        ; The first row.
  ld e,a
  ld a,d
  rlca
  rlca
  and 3          ; The kind.
  jr z,.row      ; T: one row.
  dec a
  ld a,b
  jr nz,.lp
  and 1          ; Q: by q.
  jr .add

.lp:
  bit 6,d        ; L or P.
  jr z,.add      ; L: by y.
  rra            ; P: q 0, the first; q
  jr nc,.row     ; 1, one of four by p.
  and 3
  inc a

.add:
  add a,e
  ld e,a

.row:

poolRow:
  ld l,e
  ld h,0
  ld d,h
  add hl,hl
  add hl,de
  ld de,G0Pool
  add hl,de
  ld a,(hl)
  cp $FF
  scf
  ret z          ; A prefix.
  ld (FmRow+1),a
  inc hl
  ld a,(hl)
  call famOf
  ld (FmRow+2),a
  inc hl
  ld a,(hl)
  call famOf
  ld (FmRow+3),a
  or a
  ret

g0Mid:
  ld a,e
  call cbReg
  ld e,a         ; The register, Z.
  ld a,c
  cp $76
  jr nz,g0Some
  ld a,FMHALT

noArgs:
  ld (FmRow+1),a
  xor a
  ld (FmRow+2),a
  ld (FmRow+3),a
  ret

g0Some:
  bit 7,c
  jr nz,g0Alu
  ld a,FMLD
  ld (FmRow+1),a
  ld a,b
  call cbReg
  ld (FmRow+2),a
  ld a,e
  ld (FmRow+3),a
  or a
  ret

g0Alu:
  ld hl,AluMn
  ld a,b
  add a,l
  ld l,a
  jr nc,.mn
  inc h

.mn:
  ld a,(hl)
  ld (FmRow+1),a
  inc b          ; Bit Y of FMALU2:
  ld a,FMALU2    ; A first.

.bit:
  rrca
  djnz .bit
  ld a,e
  ld d,0
  jr nc,.one
  ld d,a
  ld a,FMOPA

.one:
  ld (FmRow+2),a
  ld a,d
  ld (FmRow+3),a
  or a
  ret

; FmRow, the row of opcode A: the first
; group's if Z, else the DD group's, the
; first's with IX for HL: (HL) is
; (IX+d), or (IX) in JP. Carry if none:
; a row with neither, or EBh, EX DE,HL.

grRow:
  jp z,g0Row
  cp $EB
  scf
  ret z
  call g0Row
  ret c
  ld hl,FmRow+2
  ld bc,$0200    ; Two operands; none

.dd:             ; changed yet.
  ld a,(hl)
  cp FMHL
  ld a,FMIX
  jr z,.ix
  ld a,(hl)
  cp FMHLI
  jr nz,.next
  ld a,(FmRow+1)
  cp FMJP
  ld a,FMIX+1    ; (IX+d),
  jr nz,.ix
  inc a          ; or (IX).

.ix:
  ld (hl),a
  inc c

.next:
  inc hl
  djnz .dd
  ld a,c
  or a
  ret nz
  scf
  ret

; A, row operand A, with a family, F0h
; up, made the one for Y, B. Keeps BC,
; DE, HL.

famOf:
  cp $F0
  ret c
  sub $F0
  add a,a
  add a,a
  add a,a
  add a,b        ; G0Fam is CbRegs: on
                 ; into cbReg.

; A, register operand A (0 to 7: B C D
; E H L (HL) A). Keeps BC, DE.

cbReg:
  push hl
  ld hl,CbRegs
  add a,l
  ld l,a
  jr nc,.got
  inc h

.got:
  ld a,(hl)
  pop hl
  ret

; Add the fields of operand A to FmLen.
; Keeps HL.

opLen:
  or a
  ret z
  push hl
  call opMk      ; A field's marker?
  jr nc,.none
  ld c,a
  ld a,(FmLen)
  inc a
  dec c
  jr nz,.one
  inc a          ; A word.

.one:
  ld (FmLen),a

.none:
  pop hl
  ret

; Carry and A, the marker in operand A's
; text, if it has one: no text has two.

opMk:
  call opPtr

.byte:
  ld a,(hl)
  and $7F
  cp 5
  ret c
  bit 7,(hl)
  inc hl
  jr z,.byte
  ret

; Operand A of a row of FmGrp's group:
; in the FD groups, which share the DD
; groups' rows, IY's for IX's. Keeps all
; but A and flags.

opMap:
  cp FMIX
  ret c
  cp FMIX+3
  ret nc
  push bc
  ld b,a
  ld a,(FmGrp)
  cp 4
  jr z,.fd
  cp 6

.fd:
  ld a,b
  pop bc
  ret nz
  add a,3
  ret

; HL to operand A's text.

opPtr:
  dec a
  ld hl,FmOper

; HL to text A of the texts at HL, each
; ended by bit 7. Keeps C, DE.

strNth:
  or a
  ret z
  ld b,a

.skip:
  call strSkip
  djnz .skip
  ret

%IF LIVEX

; Render the decoded instruction.

lsIns:
  ld hl,(FmAt)
  inc hl
  ld a,(hl)
  ld hl,FmMnem
  call strNth

.char:
  ld a,(hl)
  and $7F
  call putc
  bit 7,(hl)
  inc hl
  jr z,.char
  ld a,(FmCur0)
  ld (FmCur),a
  ld hl,(FmAt)
  inc hl
  inc hl
  ld a,(hl)
  or a
  ret z
  push hl
  ld a,' '
  call putc
  ld a,(hl)
  call lsOper
  pop hl
  inc hl
  ld a,(hl)
  or a
  ret z
  push af
  ld a,','
  call putc
  pop af

; Put operand A, with its field.

lsOper:
  call opMap
  call opPtr

.char:
  ld a,(hl)
  and $7F
  cp 5
  jr nc,.text
  push hl
  call lsSlot
  pop hl
  jr .next

.text:
  call putc

.next:
  bit 7,(hl)
  inc hl
  jr z,.char
  ret

; Put the field for marker A at FmCur,
; and step FmCur past it.

lsSlot:
  call slStep
  ld a,d
  cp 4
  jr z,.disp
  cp 3
  jr z,.rel
  call fldRef
  ret z
  ld a,d
  cp 1
  jr z,.word
  ld a,(hl)
  jp putHex2

.word:
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ld de,(FmAt)
  inc de
  ld a,(de)

; JP and CALL show the distance for
; targets within JR reach.

  cp FMJP
  jr z,.flow
  cp FMCALL
  jp nz,putHex4

.flow:
  push hl
  ld de,(LnAddr)
  or a
  sbc hl,de
  ld de,126
  add hl,de
  ld a,h
  or a
  jr nz,.far
  pop de
  ld de,-126
  add hl,de
  jr putDist

.far:
  pop hl
  jp putHex4

.rel:
  call fldRef
  ret z
  ld a,(hl)      ; The distance from the
  ld l,a         ; instruction: the
  rla            ; field's offset, 1,
  sbc a,a        ; and the byte.
  ld h,a
  inc c
  add hl,bc
  jr putDist

.disp:
  call refFind
  jr nz,.number
  ld a,'+'
  call putc
  jr refShow

.number:
  ld a,(hl)
  ld b,'+'
  bit 7,a
  jr z,.sign
  neg
  ld b,'-'

.sign:
  ld l,a
  ld a,b
  call putc
  ld h,0
  jp putDec
%ENDIF

; The field for marker A at FmCur: D the
; marker, C its offset and HL its bytes.
; FmCur steps past it.

slStep:
  ld d,a
  ld a,(FmCur)
  ld c,a
  inc a
  bit 0,d        ; Marker 1, a word,
  jr z,.step     ; takes two.
  dec d
  jr nz,.step0
  inc a

.step0:
  inc d

.step:
  ld (FmCur),a
  ld hl,(LnAddr)
  ld b,0
  add hl,bc      ; The field's bytes.
  ret

%IF LIVEX

; Put HL, a distance from the line's
; address, as $, $+n or $-n. LIVEX puts
; the address it reaches.

putDist:
  ld de,(LnAddr)
  add hl,de
  jp putHex4

; If the line has a reference at offset
; C, put its name and set Z. Keeps BC,
; DE and HL.

fldRef:
  push de
  call refFind
  call z,refShow
  pop de
  ret
%ENDIF

; Z and DE at the reference for offset
; C, if the line has one. Keeps BC, HL.

refFind:
  push bc
  push hl
  ld a,(RefN)
  or a
  jr z,.none
  ld b,a
  ld hl,RefBuf
  ld de,8

.look:
  ld a,(hl)
  cp c
  jr z,.found
  add hl,de
  djnz .look

.none:
  or 1
  pop hl
  pop bc
  ret

.found:
  ex de,hl
  pop hl
  pop bc
  ret            ; Z from the compare.

%IF LIVEX

refShow:
  push bc
  push de
  push hl
  ex de,hl
  inc hl
  inc hl
  ld a,(hl)      ; Flags.
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  rra
  jr c,.fixed
  call symAt
  call putNm
  jr .end

.fixed:
  call putHex4

.end:
  pop hl
  pop de
  pop bc
  xor a
  ret

EquTxt:   DB    " EQU ",0
DbTxt:    DB    "DB ",0
DwTxt:    DB    "DW ",0
%ENDIF
