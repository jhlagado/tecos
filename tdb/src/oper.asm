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

; In parentheses.

KPAREN    EQU   1

; 16 bits: a label may have it.

KWIDE     EQU   2

; A displacement: (IX+d).

KDISP     EQU   4

; A restart, in decimal.

KRST      EQU   8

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
