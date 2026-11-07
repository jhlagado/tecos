; The listing's operands: hints, labels
; by value and numbers; the tables of
; names; and the source parts that
; comments are read from.

;@ROUTINE IN IX,C
; Print operand C of the statement at
; lsAt from its 4 bytes at IX: kind,
; register, value.
;
; One operand.

opPrint:
  ld a,(ix+0)    ; The kind.
  dec a          ; Fixed, 1?
  jr nz,.num     ; No.
  ld a,(ix+1)    ; Its number.
  ld hl,fxTab    ; Its text.
  jp tabStr      ; Printed.

; A number: bit or mode.

.num:
  cp 9-1         ; Kind 9?
  jr nz,.val     ; No.
  ld a,(ix+2)    ; It.
  jp dec8        ; In decimal.

; A value, perhaps in parentheses.

.val:

; Its kind's flags,

  ld hl,kindTab-1
  call addA      ; from kind 2, here 1.
  ld a,(hl)      ; They.
  ld (opKind),a  ; Kept.
  rrca           ; Parentheses?
  jr nc,.bare    ; No.
  ld a,'('       ; Opened.
  call putc      ; Printed.
  ld a,(opKind)  ; A displacement?
  and KDISP      ; Test.
  jr z,.bare     ; No.
  ld a,(ix+1)    ; IX or IY:
  add a,16       ; fixed 16 or 17.
  ld hl,fxTab    ; Its text.
  call tabStr    ; Printed.

; The value.

.bare:
  call opVal     ; Printed.
  ld a,(opKind)  ; Close?
  rrca           ; Parentheses?
  ret nc         ; No.
  ld a,')'       ; Closed.
  jp putc        ; Printed.

;@ROUTINE IN IX,C
; The value of operand C: as its hint
; names it, as the label with its value,
; or as a number.
;
; The value.

opVal:
  ld l,(ix+2)    ; It.
  ld h,(ix+3)    ; Complete.
  ld (opV),hl    ; Kept.
  ld a,c         ; Its hint:
  ld e,a         ; five
  add a,a        ; bytes
  add a,a        ; a
  add a,e        ; slot.
  ld hl,hTab     ; There.
  call addA      ; The slot.
  ld a,(hl)      ; Its form.
  or a           ; None?
  jr z,.none     ; No hint.
  cp 3           ; A literal?
  jp nc,opLit    ; A number.
  inc hl         ; The hash,
  ld e,(hl)      ; low
  inc hl         ; and
  ld d,(hl)      ; high.
  ld (hHash),de  ; Kept.
  inc hl         ; The addend,
  ld e,(hl)      ; low
  inc hl         ; and
  ld d,(hl)      ; high.
  ld (hAdd),de   ; Kept.
  ld hl,(opV)    ; The value
  or a           ; less
  sbc hl,de      ; the addend.
  call hFind     ; The symbol.
  jr c,opLit     ; None: a number.
  ld a,(opKind)  ; In a displacement,
  and KDISP      ; a plus
  ld a,'+'       ; before
  call nz,putc   ; the name.
  call nmPrint   ; The name.
  ld hl,(hAdd)   ; An addend?
  ld a,h         ; Test.
  or l           ; None?
  ret z          ; Done.
  ld a,'+'       ; Plus,
  bit 7,h        ; or minus
  jr z,.plus     ; and
  ld a,'-'       ; its size.
  ex de,hl       ; Negate:
  ld hl,0        ; zero
  sbc hl,de      ; less it; no carry
                 ; from OR.

; The sign.

.plus:
  call putc      ; Printed.
  jp dec16       ; The size.

; No hint: a 16-bit value may be
; a label's.

.none:
  ld a,(opKind)  ; Wide?
  and KWIDE      ; Test.
  jr z,opLit     ; Narrow: a number.
  ld hl,(opV)    ; The value.
  call lblFind   ; A label with it.
  jp nc,nmPrint  ; Its name.
  ld hl,(opV)    ; Rule 3: a private of
                 ; another
  ld de,(hdEnd)  ; scope, inside the
                 ; image,
  call cpHD      ; prints as Owner.name.
  jr nc,opLit    ; Past the image: a
                 ; number.
  call scopeOf   ; The scope the value
                 ; lies in,
  call scGet     ; its privates.
  ld iy,lbPt     ; A label
  call pvEach    ; with the value?
  jr c,.back     ; No.
  push hl        ; The private's record.
  ld hl,(opV)    ; Its owner,
  call gBelow    ; the label in force
                 ; there,
  call gPtr      ; its record,
  call nmPrint   ; its name.
  pop hl         ; The private's,
  call nmPrint   ; with its period.
  or a           ; Printed.

; The listing's own scope back.

.back:
  push af        ; Printed or not.

; The scope

  ld de,(lsScope)
  call scGet     ; in force.
  pop af         ; Printed?
  jr c,opLit     ; No: a number.
  ret            ; Yes.

;@ROUTINE
; The operand's value as a number: $xx,
; $xxxx, a signed decimal displacement,
; or a decimal restart.
;
; A number.

opLit:
  ld hl,(opV)    ; The value.
  ld a,(opKind)  ; By kind.
  bit 2,a        ; A displacement?
  jr nz,.disp    ; Signed.
  bit 1,a        ; Wide?
  jp nz,hexS     ; $xxxx.
  bit 3,a        ; A restart?
  ld a,l         ; In decimal,
  jp nz,dec8     ; printed.
  jp hexA        ; Else $xx.

; +d or -d.

.disp:
  ld a,'+'       ; Plus,
  bit 7,l        ; or
  jr z,.sign     ; minus
  ld a,'-'       ; with
  push af        ; the
  ld a,l         ; size
  neg            ; negated.
  ld l,a         ; Kept.
  pop af         ; The sign.

; Printed.

.sign:
  call putc      ; The sign.
  ld a,l         ; The size.
  jp dec8        ; In decimal.

;@ROUTINE IN HL OUT HL,CARRY
; The symbol a hint names: value HL (its
; low byte for a narrow field) and hash
; hHash, a global first, then a private
; of the scope. HL is a copy of its
; record; carry when there is none, or
; two globals collide.
;
; By value and hash.

hFind:
  ld (hWant),hl  ; The value.
  ld a,(opKind)  ; Narrow?
  and KWIDE      ; Test.
  jr nz,.wide    ; Wide.
  ld h,0         ; Narrow: the byte.
  call hGlob     ; A global?
  ret nc         ; Found.
  jr z,.coll     ; Two collide.
  ld hl,(hWant)  ; The byte
  ld h,$FF       ; as a negative.
  call hGlob     ; A global?
  ret nc         ; Found.
  jr z,.coll     ; Two collide.
  ld hl,(hWant)  ; Privates
  ld de,$00FF    ; by the low byte.
  jr hPriv       ; Found or not.

; The whole value.

.wide:
  call hGlob     ; A global?
  ret nc         ; Found.
  jr z,.coll     ; Two collide.
  ld hl,(hWant)  ; Privates
  ld de,$FFFF    ; by the whole value.
  jr hPriv       ; Found or not.

; A collision.

.coll:
  scf            ; None.
  ret            ; Return.

;@ROUTINE IN HL OUT HL,CARRY,ZERO
; The global with value HL and hash
; hHash: NC and HL a copy of it, or
; carry, Z when two collide.
;
; A global by value and hash.

hGlob:
  call runFrst   ; The run with the
                 ; value.

; One.

.one:
  call runNext   ; The next.
  jr c,.none     ; No more.
  call hSame     ; Its hash?
  jr nz,.one     ; No.
  ld de,fndRec   ; Copy it,
  ld bc,8        ; before the cache
  ldir           ; moves.

; Another with the hash?

.more:
  call runNext   ; The next.
  jr c,.found    ; No more.
  call hSame     ; Its hash?
  jr nz,.more    ; No.
  xor a          ; Two: Z
  scf            ; and carry.
  ret            ; Return.

; One.

.found:
  ld hl,fndRec   ; The copy.
  or a           ; No carry.
  ret            ; Return.

; None.

.none:
  or $FF         ; NZ,
  scf            ; carry.
  ret            ; Return.

;@ROUTINE IN HL OUT ZERO PRESERVES HL
; Z when the record at HL has the
; hash hHash.
;
; The hash?

hSame:
  call nmHash    ; Its hash in DE.
  ld a,(hHash)   ; Low.
  cp e           ; Same?
  ret nz         ; No.

; High.

  ld a,(hHash+1)
  cp d           ; Same?
  ret            ; Z if so.

;@ROUTINE IN HL,DE OUT HL,CARRY
; The scope's private with value HL
; under mask DE and hash hHash: HL its
; record; carry if none.
;
; A private by value and hash.

hPriv:
  ld (hWant),hl  ; The value.
  ld (hMask),de  ; The mask.
  ld iy,.test    ; Each private.
  jp pvEach      ; Found, or carry.

; Its value under the mask, then
; its hash.

.test:
  call recVal    ; Its value,
  ld de,(hWant)  ; against
  ld a,l         ; the one
  xor e          ; wanted,
  ld e,a         ; under
  ld a,h         ; the
  xor d          ; mask.
  ld d,a         ; The difference.
  ld hl,(hMask)  ; Masked.
  ld a,l         ; Low,
  and e          ; and
  ld e,a         ; high.
  ld a,h         ; Any bit
  and d          ; left
  or e           ; differs.
  ret nz         ; Not it.
  pop bc         ; The return into
                 ; pvEach,
  pop hl         ; and the record it
                 ; kept.
  push hl        ; Back,
  push bc        ; both.
  jr hSame       ; Its hash?

;@ROUTINE IN HL OUT HL,CARRY
; The label rule 6 picks for value HL: a
; label that is not an alias, a global
; before a private of the scope, then an
; alias. Carry if none.
;
; A label by value.

lblFind:
  ld (hWant),hl  ; The value.
  ld a,$18       ; A label, not an
                 ; alias.
  call .pass     ; Found?
  ret nc         ; Yes.
  ld a,$10       ; Any label.

; Labels whose flags under A are 10h.

.pass:
  ld (lbMask),a  ; The mask.
  ld hl,(hWant)  ; The globals with the
                 ; value.
  call runFrst   ; A run.

; One.

.glob:
  call runNext   ; The next.
  jr c,.priv     ; No more.
  call lbTest    ; This kind?
  jr nz,.glob    ; No.
  ret            ; Yes: no carry.

; The scope's privates.

.priv:
  ld iy,lbPt     ; Each:
  jp pvEach      ; found, or carry.

;@ROUTINE IN HL OUT ZERO
; pvEach's test for lblFind: Z when the
; private at HL is a label of the kind
; lbMask selects with the value hWant.
;
; One of the kind, with the value?

lbPt:
  call lbTest    ; The kind?
  ret nz         ; No.
  push hl        ; Keep the record.
  call recVal    ; Its value.
  ld de,(hWant)  ; The one?
  sbc hl,de      ; No carry from recVal.
  pop hl         ; The record.
  ret            ; Z if so.

;@ROUTINE IN HL OUT A,ZERO
; Z when the flags of the record at HL
; under lbMask are 10h.
;
; The kind?

lbTest:
  ld a,(lbMask)  ; The mask.
  call recFlag   ; Applied.
  cp $10         ; A label of the kind.
  ret            ; Z if so.

;@ROUTINE IN A,HL OUT B
; Print string A, from 1, of the table
; at HL: each ends with bit 7 set. B is
; its length.
;
; One of a table.

tabStr:
  ld b,a         ; The number.

; This one?

.find:
  dec b          ; Counted.
  jr z,.print    ; Yes.

; Past one.

.skip:
  bit 7,(hl)     ; Its last?
  inc hl         ; Next.
  jr z,.skip     ; No.
  jr .find       ; The next.

; Print it.

.print:
  ld a,(hl)      ; One character.
  inc hl         ; Next.
  inc b          ; Counted.
  push af        ; Keep it.
  and $7F        ; Without the mark.
  call putc      ; Printed.
  pop af         ; The mark?
  rla            ; In carry.
  jr nc,.print   ; Not the last.
  ret            ; Done.

;@ROUTINE IN A OUT CARRY
; Whether part A's comments are shown:
; its file is the length the debug file
; recorded, up to its first ^Z. The
; answer is kept in the part's length
; entry: tag 3 unchecked, 4 good, 5 bad.
; Carry when not shown.
;
; A part's comments.

partOk:
  ld c,a         ; The part.

; Its length entry.

  ld hl,(downPtr)

; One entry.

.ent:

; At the end?

  ld de,(downEnd)
  call cpHD      ; Compare.
  ccf            ; Carry
  ret c          ; when none: not shown.
  ld a,(hl)      ; Its tag.
  ld de,8        ; A group: 8 bytes.
  cp 2           ; A group?
  jr z,.skip     ; Yes.
  ld e,4         ; A length: 4 bytes.
  inc hl         ; Its part.
  ld a,(hl)      ; It.
  dec hl         ; Back.
  cp c           ; This part's?
  jr z,.len      ; Yes.

; The next.

.skip:
  add hl,de      ; There.
  jr .ent        ; Again.

; Checked?

.len:
  ld a,(hl)      ; The tag.
  cp 4           ; 3: not yet;
  jr nc,.known   ; 4 or 5: known.
  push hl        ; Keep the entry.
  call pCheck    ; Check it.
  pop hl         ; The entry.
  ld a,4         ; Good,
  adc a,0        ; or bad.
  ld (hl),a      ; Kept.

; Carry for bad.

.known:
  cp 5           ; 4: carry,
  ccf            ; then none.
  ret            ; Return.

;@ROUTINE IN HL,C OUT CARRY
; Check part C's file against its length
; entry at HL: its record L/128 holds ^Z
; at L mod 128 and none before it, or,
; when L is a whole number of records,
; there is no such record. Carry when
; the check fails.
;
; Check a part.

pCheck:
  inc hl         ; The length,
  inc hl         ; past the part.
  call ldDE      ; L.
  push de        ; Kept.
  ld a,c         ; The part's file.
  call pOpen     ; Open.
  pop hl         ; L.
  ret c          ; Not there: bad.
  ld a,l         ; L mod 128:
  and $7F        ; the place of ^Z.
  ld b,a         ; Kept.
  add hl,hl      ; L / 128,
  ld l,h         ; as
  ld a,0         ; a
  rla            ; 9-bit
  ld h,a         ; shift.
  call pRead     ; That record.
  jr nc,.read    ; There.
  ld a,b         ; None: good
  or a           ; for whole
  ret z          ; records;
  scf            ; else bad.
  ret            ; Return.

; ^Z first at the place?

.read:
  inc b          ; B + 1 bytes.

; One.

.z:
  ld a,(hl)      ; It.
  inc hl         ; Next.
  cp CTRLZ       ; ^Z?
  jr z,.atz      ; Yes.
  djnz .z        ; On.
  scf            ; None at the place:
  ret            ; bad.

; At the place?

.atz:
  dec b          ; The last counted?
  ret z          ; Yes: good, no carry.
  scf            ; Earlier: bad.
  ret            ; Return.

;@ROUTINE IN A OUT CARRY
; Open part A's source file in workFcb,
; on the program's drive, unless it is
; open already. Carry if it is
; not there.
;
; Open a part.

pOpen:
  ld hl,cPart    ; The one open.
  cp (hl)        ; This?
  ret z          ; Yes: no carry.
  ld (hl),$FF    ; None while opening.
  push af        ; Keep the part.
  call sSave     ; Its name: in the
                 ; stream.

; The parts record's names,

  ld hl,(partRec)

; at their place.

  ld a,(partOff)
  call sSeek     ; There.
  pop af         ; The part.
  push af        ; Kept.
  call sNames    ; The names before it.

; Its name, after the program's drive.

.copy:
  ld hl,workFcb  ; The work FCB.

; The drive.

  ld a,(nameFcb)
  ld (hl),a      ; Kept.
  inc hl         ; The name.
  ld b,11        ; Eleven bytes.

; One.

.byte:
  call sByte     ; It.
  ld (hl),a      ; Kept.
  inc hl         ; Next.
  djnz .byte     ; All.
  ld b,24        ; The rest cleared.
  xor a          ; Zero.

; One.

.clr:
  ld (hl),a      ; Cleared.
  inc hl         ; Next.
  djnz .clr      ; All.
  call sRest     ; The stream's place
                 ; back.
  call fOpen     ; Open it.
  pop bc         ; The part, in B.
  ret c          ; Not there.
  ld a,b         ; Open:
  ld (cPart),a   ; this part.
  ret            ; No carry.

;@ROUTINE IN HL OUT HL,CARRY PRESERVES BC
; Record HL of the open part, through
; the cache: HL its 128 bytes; carry if
; it cannot be read.
;
; A part's record.

pRead:
  push bc        ; Keep BC.
  ld a,(cPart)   ; The part,
  add a,a        ; in bits 14 to 9,
  or $80         ; bit 15
  or h           ; set, and the record's
  ld h,a         ; ninth bit.
  call cRec      ; Read.
  pop bc         ; Restore BC.
  ret            ; Return.

;@ROUTINE IN HL OUT CARRY PRESERVES HL
; Whether the comment held at HL (kind,
; part, offset) is shown: its part
; passes partOk and the byte at its
; offset is its ;. Carry when not.
;
; Shown?

cOk:
  push hl        ; Keep the entry.
  inc hl         ; Its part.
  ld a,(hl)      ; It.
  call partOk    ; Its file as recorded?
  pop hl         ; The entry.
  ret c          ; No.
  push hl        ; Keep it.
  call cText     ; Its text.
  ld a,(hl)      ; The first byte,
  pop hl         ; a
  ret c          ; readable
  cp ';'         ; semicolon?
  ret z          ; Yes: no carry.
  scf            ; No.
  ret            ; Return.

;@ROUTINE IN HL OUT HL,DE,CARRY
; The text of the comment held at HL: HL
; its first byte in the cache, DE its
; offset in the part. Carry if it cannot
; be read.
;
; A comment's place.

cText:
  inc hl         ; The part.
  ld a,(hl)      ; It.
  inc hl         ; The offset,
  ld e,(hl)      ; low
  inc hl         ; and
  ld d,(hl)      ; high.
  push de        ; Keep it.
  call pOpen     ; Its file.
  pop de         ; The offset.
  ret c          ; Gone.

;@ROUTINE IN DE OUT HL,CARRY PRESERVES DE
; The byte at offset DE of the open
; part, in the cache.
;
; A part's byte.

pByte:
  push de        ; Keep the offset.
  ld h,d         ; Its record:
  ld l,e         ; DE / 128.
  add hl,hl      ; Shift
  ld l,h         ; it
  ld a,0         ; nine
  rla            ; bits.
  ld h,a         ; The record.
  call pRead     ; Read.
  pop de         ; The offset.
  ret c          ; Unreadable.
  ld a,e         ; Its place
  and $7F        ; in the record:
  call addA      ; the byte.
  or a           ; Read: no carry.
  ret            ; Return.

;@ROUTINE IN HL
; Print the comment held at HL, which
; cOk passed: from its ; to the end of
; its line, at most 72 characters.
;
; A comment's text.

cShow:
  call cText     ; Its first byte.
  ld c,72        ; At most 72
                 ; characters.

; One character.

.char:
  ret c          ; Unreadable.
  ld a,(hl)      ; It.
  cp 13          ; The line's end?
  ret z          ; Yes.
  cp 10          ; Or a bare LF?
  ret z          ; Yes.
  cp CTRLZ       ; The file's end?
  ret z          ; Yes.
  cp 9           ; A tab
  jr nz,.put     ; prints
  ld a,' '       ; as a space.

; Print it.

.put:
  call putc      ; Printed.
  dec c          ; Counted.
  ret z          ; Enough.
  inc hl         ; The next.
  inc de         ; Its offset.
  ld a,e         ; A new record?
  and $7F        ; Test.
  jr nz,.char    ; No: on.
  call pByte     ; Yes: read it.
  jr .char       ; On.

KPAREN EQU 1     ; In parentheses.
KWIDE EQU 2      ; 16 bits: a label may
                 ; have it.
KDISP EQU 4      ; A displacement:
                 ; (IX+d).
KRST EQU 8       ; A restart, in
                 ; decimal.

; Operand kinds 2 to 8: imm8, imm16,
; addr, port, disp, rel, rst.

kindTab:

; Their flags.

  DB 0,KWIDE,KPAREN+KWIDE,KPAREN,KPAREN+KDISP,KWIDE,KRST

; Mnemonics, 1 to 68, each ending with
; bit 7 set.

mnTab:
  ISTR "ADC"     ; 1.
  ISTR "ADD"     ; 2.
  ISTR "AND"     ; 3.
  ISTR "BIT"     ; 4.
  ISTR "CALL"    ; 5.
  ISTR "CCF"     ; 6.
  ISTR "CP"      ; 7.
  ISTR "CPD"     ; 8.
  ISTR "CPDR"    ; 9.
  ISTR "CPI"     ; 10.
  ISTR "CPIR"    ; 11.
  ISTR "CPL"     ; 12.
  ISTR "DAA"     ; 13.
  ISTR "DEC"     ; 14.
  ISTR "DI"      ; 15.
  ISTR "DJNZ"    ; 16.
  ISTR "EI"      ; 17.
  ISTR "EX"      ; 18.
  ISTR "EXX"     ; 19.
  ISTR "HALT"    ; 20.
  ISTR "IM"      ; 21.
  ISTR "IN"      ; 22.
  ISTR "INC"     ; 23.
  ISTR "IND"     ; 24.
  ISTR "INDR"    ; 25.
  ISTR "INI"     ; 26.
  ISTR "INIR"    ; 27.
  ISTR "JP"      ; 28.
  ISTR "JR"      ; 29.
  ISTR "LD"      ; 30.
  ISTR "LDD"     ; 31.
  ISTR "LDDR"    ; 32.
  ISTR "LDI"     ; 33.
  ISTR "LDIR"    ; 34.
  ISTR "NEG"     ; 35.
  ISTR "NOP"     ; 36.
  ISTR "OR"      ; 37.
  ISTR "OTDR"    ; 38.
  ISTR "OTIR"    ; 39.
  ISTR "OUT"     ; 40.
  ISTR "OUTD"    ; 41.
  ISTR "OUTI"    ; 42.
  ISTR "POP"     ; 43.
  ISTR "PUSH"    ; 44.
  ISTR "RES"     ; 45.
  ISTR "RET"     ; 46.
  ISTR "RETI"    ; 47.
  ISTR "RETN"    ; 48.
  ISTR "RL"      ; 49.
  ISTR "RLA"     ; 50.
  ISTR "RLC"     ; 51.
  ISTR "RLCA"    ; 52.
  ISTR "RLD"     ; 53.
  ISTR "RR"      ; 54.
  ISTR "RRA"     ; 55.
  ISTR "RRC"     ; 56.
  ISTR "RRCA"    ; 57.
  ISTR "RRD"     ; 58.
  ISTR "RST"     ; 59.
  ISTR "SBC"     ; 60.
  ISTR "SCF"     ; 61.
  ISTR "SET"     ; 62.
  ISTR "SLA"     ; 63.
  ISTR "SLL"     ; 64.
  ISTR "SRA"     ; 65.
  ISTR "SRL"     ; 66.
  ISTR "SUB"     ; 67.
  ISTR "XOR"     ; 68.

; Fixed operands, 1 to 36, each ending
; with bit 7 set.

fxTab:
  ISTR "A"       ; 1.
  ISTR "B"       ; 2.
  ISTR "C"       ; 3.
  ISTR "D"       ; 4.
  ISTR "E"       ; 5.
  ISTR "H"       ; 6.
  ISTR "L"       ; 7.
  ISTR "I"       ; 8.
  ISTR "R"       ; 9.
  ISTR "AF"      ; 10.
  ISTR "AF'"     ; 11.
  ISTR "BC"      ; 12.
  ISTR "DE"      ; 13.
  ISTR "HL"      ; 14.
  ISTR "SP"      ; 15.
  ISTR "IX"      ; 16.
  ISTR "IY"      ; 17.
  ISTR "IXH"     ; 18.
  ISTR "IXL"     ; 19.
  ISTR "IYH"     ; 20.
  ISTR "IYL"     ; 21.
  ISTR "(BC)"    ; 22.
  ISTR "(DE)"    ; 23.
  ISTR "(HL)"    ; 24.
  ISTR "(SP)"    ; 25.
  ISTR "(C)"     ; 26.
  ISTR "(IX)"    ; 27.
  ISTR "(IY)"    ; 28.
  ISTR "NZ"      ; 29.
  ISTR "Z"       ; 30.
  ISTR "NC"      ; 31.
  ISTR "PO"      ; 32.
  ISTR "PE"      ; 33.
  ISTR "P"       ; 34.
  ISTR "M"       ; 35.
  ISTR "0"       ; 36.
