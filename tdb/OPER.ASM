; The listing's operands: hints, labels by value and numbers; the tables
; of names; and the source parts that comments are read from.

;@ROUTINE IN IX,C
; Print operand C of the statement at lsAt from its 4 bytes at IX: kind,
; register, value.

opPrint: ; One operand.
    LD   A,(IX+0)                       ; The kind.
    DEC  A                              ; Fixed, 1?
    JR   NZ,.num                        ; No.
    LD   A,(IX+1)                       ; Its number.
    LD   HL,fxTab                       ; Its text.
    JP   tabStr                         ; Printed.
.num: ; A number: bit or mode.
    CP   9-1                            ; Kind 9?
    JR   NZ,.val                        ; No.
    LD   A,(IX+2)                       ; It.
    JP   dec8                           ; In decimal.
.val: ; A value, perhaps in parentheses.
    LD   HL,kindTab-1                   ; Its kind's flags,
    CALL addA                           ; from kind 2, here 1.
    LD   A,(HL)                         ; They.
    LD   (opKind),A                     ; Kept.
    RRCA                                ; Parentheses?
    JR   NC,.bare                       ; No.
    LD   A,'('                          ; Opened.
    CALL putc                           ; Printed.
    LD   A,(opKind)                     ; A displacement?
    AND  KDISP                          ; Test.
    JR   Z,.bare                        ; No.
    LD   A,(IX+1)                       ; IX or IY:
    ADD  A,16                           ; fixed 16 or 17.
    LD   HL,fxTab                       ; Its text.
    CALL tabStr                         ; Printed.
.bare: ; The value.
    CALL opVal                          ; Printed.
    LD   A,(opKind)                     ; Close?
    RRCA                                ; Parentheses?
    RET  NC                             ; No.
    LD   A,')'                          ; Closed.
    JP   putc                           ; Printed.

;@ROUTINE IN IX,C
; The value of operand C: as its hint names it, as the label with its
; value, or as a number.

opVal: ; The value.
    LD   L,(IX+2)                       ; It.
    LD   H,(IX+3)                       ; Complete.
    LD   (opV),HL                       ; Kept.
    LD   A,C                            ; Its hint:
    LD   E,A                            ; five
    ADD  A,A                            ; bytes
    ADD  A,A                            ; a
    ADD  A,E                            ; slot.
    LD   HL,hTab                        ; There.
    CALL addA                           ; The slot.
    LD   A,(HL)                         ; Its form.
    OR   A                              ; None?
    JR   Z,.none                        ; No hint.
    CP   3                              ; A literal?
    JP   NC,opLit                       ; A number.
    INC  HL                             ; The hash,
    LD   E,(HL)                         ; low
    INC  HL                             ; and
    LD   D,(HL)                         ; high.
    LD   (hHash),DE                     ; Kept.
    INC  HL                             ; The addend,
    LD   E,(HL)                         ; low
    INC  HL                             ; and
    LD   D,(HL)                         ; high.
    LD   (hAdd),DE                      ; Kept.
    LD   HL,(opV)                       ; The value
    OR   A                              ; less
    SBC  HL,DE                          ; the addend.
    CALL hFind                          ; The symbol.
    JR   C,opLit                        ; None: a number.
    LD   A,(opKind)                     ; In a displacement,
    AND  KDISP                          ; a plus
    LD   A,'+'                          ; before
    CALL NZ,putc                        ; the name.
    CALL nmPrint                        ; The name.
    LD   HL,(hAdd)                      ; An addend?
    LD   A,H                            ; Test.
    OR   L                              ; None?
    RET  Z                              ; Done.
    LD   A,'+'                          ; Plus,
    BIT  7,H                            ; or minus
    JR   Z,.plus                        ; and
    LD   A,'-'                          ; its size.
    EX   DE,HL                          ; Negate:
    LD   HL,0                           ; zero
    SBC  HL,DE                          ; less it; no carry from OR.
.plus: ; The sign.
    CALL putc                           ; Printed.
    JP   dec16                          ; The size.
.none: ; No hint: a 16-bit value may be a label's.
    LD   A,(opKind)                     ; Wide?
    AND  KWIDE                          ; Test.
    JR   Z,opLit                        ; Narrow: a number.
    LD   HL,(opV)                       ; The value.
    CALL lblFind                        ; A label with it.
    JP   NC,nmPrint                     ; Its name.
    LD   HL,(opV)                       ; Rule 3: a private of another
    LD   DE,(hdEnd)                     ; scope, inside the image,
    CALL cpHD                           ; prints as Owner.name.
    JR   NC,opLit                       ; Past the image: a number.
    CALL scopeOf                        ; The scope the value lies in,
    CALL scGet                          ; its privates.
    LD   IY,lbPt                        ; A label
    CALL pvEach                         ; with the value?
    JR   C,.back                        ; No.
    PUSH HL                             ; The private's record.
    LD   HL,(opV)                       ; Its owner,
    CALL gBelow                         ; the label in force there,
    CALL gPtr                           ; its record,
    CALL nmPrint                        ; its name.
    POP  HL                             ; The private's,
    CALL nmPrint                        ; with its period.
    OR   A                              ; Printed.
.back: ; The listing's own scope back.
    PUSH AF                             ; Printed or not.
    LD   DE,(lsScope)                   ; The scope
    CALL scGet                          ; in force.
    POP  AF                             ; Printed?
    JR   C,opLit                        ; No: a number.
    RET                                 ; Yes.

;@ROUTINE
; The operand's value as a number: $xx, $xxxx, a signed decimal
; displacement, or a decimal restart.

opLit: ; A number.
    LD   HL,(opV)                       ; The value.
    LD   A,(opKind)                     ; By kind.
    BIT  2,A                            ; A displacement?
    JR   NZ,.disp                       ; Signed.
    BIT  1,A                            ; Wide?
    JP   NZ,hexS                        ; $xxxx.
    BIT  3,A                            ; A restart?
    LD   A,L                            ; In decimal,
    JP   NZ,dec8                        ; printed.
    JP   hexA                           ; Else $xx.
.disp: ; +d or -d.
    LD   A,'+'                          ; Plus,
    BIT  7,L                            ; or
    JR   Z,.sign                        ; minus
    LD   A,'-'                          ; with
    PUSH AF                             ; the
    LD   A,L                            ; size
    NEG                                 ; negated.
    LD   L,A                            ; Kept.
    POP  AF                             ; The sign.
.sign: ; Printed.
    CALL putc                           ; The sign.
    LD   A,L                            ; The size.
    JP   dec8                           ; In decimal.

;@ROUTINE IN HL OUT HL,CARRY
; The symbol a hint names: value HL (its low byte for a narrow field) and
; hash hHash, a global first, then a private of the scope. HL is a copy of
; its record; carry when there is none, or two globals collide.

hFind: ; By value and hash.
    LD   (hWant),HL                     ; The value.
    LD   A,(opKind)                     ; Narrow?
    AND  KWIDE                          ; Test.
    JR   NZ,.wide                       ; Wide.
    LD   H,0                            ; Narrow: the byte.
    CALL hGlob                          ; A global?
    RET  NC                             ; Found.
    JR   Z,.coll                        ; Two collide.
    LD   HL,(hWant)                     ; The byte
    LD   H,$FF                          ; as a negative.
    CALL hGlob                          ; A global?
    RET  NC                             ; Found.
    JR   Z,.coll                        ; Two collide.
    LD   HL,(hWant)                     ; Privates
    LD   DE,$00FF                       ; by the low byte.
    JR   hPriv                          ; Found or not.
.wide: ; The whole value.
    CALL hGlob                          ; A global?
    RET  NC                             ; Found.
    JR   Z,.coll                        ; Two collide.
    LD   HL,(hWant)                     ; Privates
    LD   DE,$FFFF                       ; by the whole value.
    JR   hPriv                          ; Found or not.
.coll: ; A collision.
    SCF                                 ; None.
    RET                                 ; Return.

;@ROUTINE IN HL OUT HL,CARRY,ZERO
; The global with value HL and hash hHash: NC and HL a copy of it, or
; carry, Z when two collide.

hGlob: ; A global by value and hash.
    CALL runFrst                        ; The run with the value.
.one: ; One.
    CALL runNext                        ; The next.
    JR   C,.none                        ; No more.
    CALL hSame                          ; Its hash?
    JR   NZ,.one                        ; No.
    LD   DE,fndRec                      ; Copy it,
    LD   BC,8                           ; before the cache
    LDIR                                ; moves.
.more: ; Another with the hash?
    CALL runNext                        ; The next.
    JR   C,.found                       ; No more.
    CALL hSame                          ; Its hash?
    JR   NZ,.more                       ; No.
    XOR  A                              ; Two: Z
    SCF                                 ; and carry.
    RET                                 ; Return.
.found: ; One.
    LD   HL,fndRec                      ; The copy.
    OR   A                              ; No carry.
    RET                                 ; Return.
.none: ; None.
    OR   $FF                            ; NZ,
    SCF                                 ; carry.
    RET                                 ; Return.

;@ROUTINE IN HL OUT ZERO PRESERVES HL
; Z when the record at HL has the hash hHash.

hSame: ; The hash?
    CALL nmHash                         ; Its hash in DE.
    LD   A,(hHash)                      ; Low.
    CP   E                              ; Same?
    RET  NZ                             ; No.
    LD   A,(hHash+1)                    ; High.
    CP   D                              ; Same?
    RET                                 ; Z if so.

;@ROUTINE IN HL,DE OUT HL,CARRY
; The scope's private with value HL under mask DE and hash hHash: HL its
; record; carry if none.

hPriv: ; A private by value and hash.
    LD   (hWant),HL                     ; The value.
    LD   (hMask),DE                     ; The mask.
    LD   IY,.test                       ; Each private.
    JP   pvEach                         ; Found, or carry.
.test: ; Its value under the mask, then its hash.
    CALL recVal                         ; Its value,
    LD   DE,(hWant)                     ; against
    LD   A,L                            ; the one
    XOR  E                              ; wanted,
    LD   E,A                            ; under
    LD   A,H                            ; the
    XOR  D                              ; mask.
    LD   D,A                            ; The difference.
    LD   HL,(hMask)                     ; Masked.
    LD   A,L                            ; Low,
    AND  E                              ; and
    LD   E,A                            ; high.
    LD   A,H                            ; Any bit
    AND  D                              ; left
    OR   E                              ; differs.
    RET  NZ                             ; Not it.
    POP  BC                             ; The return into pvEach,
    POP  HL                             ; and the record it kept.
    PUSH HL                             ; Back,
    PUSH BC                             ; both.
    JR   hSame                          ; Its hash?

;@ROUTINE IN HL OUT HL,CARRY
; The label rule 6 picks for value HL: a label that is not an alias, a
; global before a private of the scope, then an alias. Carry if none.

lblFind: ; A label by value.
    LD   (hWant),HL                     ; The value.
    LD   A,$18                          ; A label, not an alias.
    CALL .pass                          ; Found?
    RET  NC                             ; Yes.
    LD   A,$10                           ; Any label.
.pass: ; Labels whose flags under A are 10h.
    LD   (lbMask),A                     ; The mask.
    LD   HL,(hWant)                     ; The globals with the value.
    CALL runFrst                        ; A run.
.glob: ; One.
    CALL runNext                        ; The next.
    JR   C,.priv                        ; No more.
    CALL lbTest                         ; This kind?
    JR   NZ,.glob                       ; No.
    RET                                 ; Yes: no carry.
.priv: ; The scope's privates.
    LD   IY,lbPt                        ; Each:
    JP   pvEach                         ; found, or carry.

;@ROUTINE IN HL OUT ZERO
; pvEach's test for lblFind: Z when the private at HL is a label of the
; kind lbMask selects with the value hWant.

lbPt: ; One of the kind, with the value?
    CALL lbTest                         ; The kind?
    RET  NZ                             ; No.
    PUSH HL                             ; Keep the record.
    CALL recVal                         ; Its value.
    LD   DE,(hWant)                     ; The one?
    SBC  HL,DE                          ; No carry from recVal.
    POP  HL                             ; The record.
    RET                                 ; Z if so.

;@ROUTINE IN HL OUT A,ZERO
; Z when the flags of the record at HL under lbMask are 10h.

lbTest: ; The kind?
    LD   A,(lbMask)                     ; The mask.
    CALL recFlag                        ; Applied.
    CP   $10                            ; A label of the kind.
    RET                                 ; Z if so.

;@ROUTINE IN A,HL OUT B
; Print string A, from 1, of the table at HL: each ends with bit 7 set.
; B is its length.

tabStr: ; One of a table.
    LD   B,A                            ; The number.
.find: ; This one?
    DEC  B                              ; Counted.
    JR   Z,.print                       ; Yes.
.skip: ; Past one.
    BIT  7,(HL)                         ; Its last?
    INC  HL                             ; Next.
    JR   Z,.skip                        ; No.
    JR   .find                          ; The next.
.print: ; Print it.
    LD   A,(HL)                         ; One character.
    INC  HL                             ; Next.
    INC  B                              ; Counted.
    PUSH AF                             ; Keep it.
    AND  $7F                            ; Without the mark.
    CALL putc                           ; Printed.
    POP  AF                             ; The mark?
    RLA                                 ; In carry.
    JR   NC,.print                      ; Not the last.
    RET                                 ; Done.

;@ROUTINE IN A OUT CARRY
; Whether part A's comments are shown: its file is the length the debug
; file recorded, up to its first ^Z. The answer is kept in the part's
; length entry: tag 3 unchecked, 4 good, 5 bad. Carry when not shown.

partOk: ; A part's comments.
    LD   C,A                            ; The part.
    LD   HL,(downPtr)                   ; Its length entry.
.ent: ; One entry.
    LD   DE,(downEnd)                   ; At the end?
    CALL cpHD                           ; Compare.
    CCF                                 ; Carry
    RET  C                              ; when none: not shown.
    LD   A,(HL)                         ; Its tag.
    LD   DE,8                           ; A group: 8 bytes.
    CP   2                              ; A group?
    JR   Z,.skip                        ; Yes.
    LD   E,4                            ; A length: 4 bytes.
    INC  HL                             ; Its part.
    LD   A,(HL)                         ; It.
    DEC  HL                             ; Back.
    CP   C                              ; This part's?
    JR   Z,.len                         ; Yes.
.skip: ; The next.
    ADD  HL,DE                          ; There.
    JR   .ent                           ; Again.
.len: ; Checked?
    LD   A,(HL)                         ; The tag.
    CP   4                              ; 3: not yet;
    JR   NC,.known                      ; 4 or 5: known.
    PUSH HL                             ; Keep the entry.
    CALL pCheck                         ; Check it.
    POP  HL                             ; The entry.
    LD   A,4                            ; Good,
    ADC  A,0                            ; or bad.
    LD   (HL),A                         ; Kept.
.known: ; Carry for bad.
    CP   5                              ; 4: carry,
    CCF                                 ; then none.
    RET                                 ; Return.

;@ROUTINE IN HL,C OUT CARRY
; Check part C's file against its length entry at HL: its record L/128
; holds ^Z at L mod 128 and none before it, or, when L is a whole number
; of records, there is no such record. Carry when the check fails.

pCheck: ; Check a part.
    INC  HL                             ; The length,
    INC  HL                             ; past the part.
    CALL ldDE                           ; L.
    PUSH DE                             ; Kept.
    LD   A,C                            ; The part's file.
    CALL pOpen                          ; Open.
    POP  HL                             ; L.
    RET  C                              ; Not there: bad.
    LD   A,L                            ; L mod 128:
    AND  $7F                            ; the place of ^Z.
    LD   B,A                            ; Kept.
    ADD  HL,HL                          ; L / 128,
    LD   L,H                            ; as
    LD   A,0                            ; a
    RLA                                 ; 9-bit
    LD   H,A                            ; shift.
    CALL pRead                          ; That record.
    JR   NC,.read                       ; There.
    LD   A,B                            ; None: good
    OR   A                              ; for whole
    RET  Z                              ; records;
    SCF                                 ; else bad.
    RET                                 ; Return.
.read: ; ^Z first at the place?
    INC  B                              ; B + 1 bytes.
.z: ; One.
    LD   A,(HL)                         ; It.
    INC  HL                             ; Next.
    CP   CTRLZ                          ; ^Z?
    JR   Z,.atz                         ; Yes.
    DJNZ .z                             ; On.
    SCF                                 ; None at the place:
    RET                                 ; bad.
.atz: ; At the place?
    DEC  B                              ; The last counted?
    RET  Z                              ; Yes: good, no carry.
    SCF                                 ; Earlier: bad.
    RET                                 ; Return.

;@ROUTINE IN A OUT CARRY
; Open part A's source file in workFcb, on the program's drive, unless it
; is open already. Carry if it is not there.

pOpen: ; Open a part.
    LD   HL,cPart                       ; The one open.
    CP   (HL)                           ; This?
    RET  Z                              ; Yes: no carry.
    LD   (HL),$FF                       ; None while opening.
    PUSH AF                             ; Keep the part.
    CALL sSave                          ; Its name: in the stream.
    LD   HL,(partRec)                   ; The parts record's names,
    LD   A,(partOff)                    ; at their place.
    CALL sSeek                          ; There.
    POP  AF                             ; The part.
    PUSH AF                             ; Kept.
    CALL sNames                         ; The names before it.
.copy: ; Its name, after the program's drive.
    LD   HL,workFcb                     ; The work FCB.
    LD   A,(nameFcb)                    ; The drive.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; The name.
    LD   B,11                           ; Eleven bytes.
.byte: ; One.
    CALL sByte                          ; It.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; Next.
    DJNZ .byte                          ; All.
    LD   B,24                           ; The rest cleared.
    XOR  A                              ; Zero.
.clr: ; One.
    LD   (HL),A                         ; Cleared.
    INC  HL                             ; Next.
    DJNZ .clr                           ; All.
    CALL sRest                          ; The stream's place back.
    CALL fOpen                          ; Open it.
    POP  BC                             ; The part, in B.
    RET  C                              ; Not there.
    LD   A,B                            ; Open:
    LD   (cPart),A                      ; this part.
    RET                                 ; No carry.

;@ROUTINE IN HL OUT HL,CARRY PRESERVES BC
; Record HL of the open part, through the cache: HL its 128 bytes; carry if
; it cannot be read.

pRead: ; A part's record.
    PUSH BC                             ; Keep BC.
    LD   A,(cPart)                      ; The part,
    ADD  A,A                            ; in bits 14 to 9,
    OR   $80                            ; bit 15
    OR   H                              ; set, and the record's
    LD   H,A                            ; ninth bit.
    CALL cRec                           ; Read.
    POP  BC                             ; Restore BC.
    RET                                 ; Return.

;@ROUTINE IN HL OUT CARRY PRESERVES HL
; Whether the comment held at HL (kind, part, offset) is shown: its part
; passes partOk and the byte at its offset is its ;. Carry when not.

cOk: ; Shown?
    PUSH HL                             ; Keep the entry.
    INC  HL                             ; Its part.
    LD   A,(HL)                         ; It.
    CALL partOk                         ; Its file as recorded?
    POP  HL                             ; The entry.
    RET  C                              ; No.
    PUSH HL                             ; Keep it.
    CALL cText                          ; Its text.
    LD   A,(HL)                         ; The first byte,
    POP  HL                             ; a
    RET  C                              ; readable
    CP   ';'                            ; semicolon?
    RET  Z                              ; Yes: no carry.
    SCF                                 ; No.
    RET                                 ; Return.

;@ROUTINE IN HL OUT HL,DE,CARRY
; The text of the comment held at HL: HL its first byte in the cache, DE
; its offset in the part. Carry if it cannot be read.

cText: ; A comment's place.
    INC  HL                             ; The part.
    LD   A,(HL)                         ; It.
    INC  HL                             ; The offset,
    LD   E,(HL)                         ; low
    INC  HL                             ; and
    LD   D,(HL)                         ; high.
    PUSH DE                             ; Keep it.
    CALL pOpen                          ; Its file.
    POP  DE                             ; The offset.
    RET  C                              ; Gone.

;@ROUTINE IN DE OUT HL,CARRY PRESERVES DE
; The byte at offset DE of the open part, in the cache.

pByte: ; A part's byte.
    PUSH DE                             ; Keep the offset.
    LD   H,D                            ; Its record:
    LD   L,E                            ; DE / 128.
    ADD  HL,HL                          ; Shift
    LD   L,H                            ; it
    LD   A,0                            ; nine
    RLA                                 ; bits.
    LD   H,A                            ; The record.
    CALL pRead                          ; Read.
    POP  DE                             ; The offset.
    RET  C                              ; Unreadable.
    LD   A,E                            ; Its place
    AND  $7F                            ; in the record:
    CALL addA                           ; the byte.
    OR   A                              ; Read: no carry.
    RET                                 ; Return.

;@ROUTINE IN HL
; Print the comment held at HL, which cOk passed: from its ; to the end of
; its line, at most 72 characters.

cShow: ; A comment's text.
    CALL cText                          ; Its first byte.
    LD   C,72                           ; At most 72 characters.
.char: ; One character.
    RET  C                              ; Unreadable.
    LD   A,(HL)                         ; It.
    CP   13                             ; The line's end?
    RET  Z                              ; Yes.
    CP   10                             ; Or a bare LF?
    RET  Z                              ; Yes.
    CP   CTRLZ                          ; The file's end?
    RET  Z                              ; Yes.
    CP   9                              ; A tab
    JR   NZ,.put                        ; prints
    LD   A,' '                          ; as a space.
.put: ; Print it.
    CALL putc                           ; Printed.
    DEC  C                              ; Counted.
    RET  Z                              ; Enough.
    INC  HL                             ; The next.
    INC  DE                             ; Its offset.
    LD   A,E                            ; A new record?
    AND  $7F                            ; Test.
    JR   NZ,.char                       ; No: on.
    CALL pByte                          ; Yes: read it.
    JR   .char                          ; On.

KPAREN      EQU     1                   ; In parentheses.
KWIDE       EQU     2                   ; 16 bits: a label may have it.
KDISP       EQU     4                   ; A displacement: (IX+d).
KRST        EQU     8                   ; A restart, in decimal.

kindTab: ; Operand kinds 2 to 8: imm8, imm16, addr, port, disp, rel, rst.
    DB   0,KWIDE,KPAREN+KWIDE,KPAREN,KPAREN+KDISP,KWIDE,KRST ; Their flags.

mnTab: ; Mnemonics, 1 to 68, each ending with bit 7 set.
    ISTR "ADC"                          ; 1.
    ISTR "ADD"                          ; 2.
    ISTR "AND"                          ; 3.
    ISTR "BIT"                          ; 4.
    ISTR "CALL"                         ; 5.
    ISTR "CCF"                          ; 6.
    ISTR "CP"                           ; 7.
    ISTR "CPD"                          ; 8.
    ISTR "CPDR"                         ; 9.
    ISTR "CPI"                          ; 10.
    ISTR "CPIR"                         ; 11.
    ISTR "CPL"                          ; 12.
    ISTR "DAA"                          ; 13.
    ISTR "DEC"                          ; 14.
    ISTR "DI"                           ; 15.
    ISTR "DJNZ"                         ; 16.
    ISTR "EI"                           ; 17.
    ISTR "EX"                           ; 18.
    ISTR "EXX"                          ; 19.
    ISTR "HALT"                         ; 20.
    ISTR "IM"                           ; 21.
    ISTR "IN"                           ; 22.
    ISTR "INC"                          ; 23.
    ISTR "IND"                          ; 24.
    ISTR "INDR"                         ; 25.
    ISTR "INI"                          ; 26.
    ISTR "INIR"                         ; 27.
    ISTR "JP"                           ; 28.
    ISTR "JR"                           ; 29.
    ISTR "LD"                           ; 30.
    ISTR "LDD"                          ; 31.
    ISTR "LDDR"                         ; 32.
    ISTR "LDI"                          ; 33.
    ISTR "LDIR"                         ; 34.
    ISTR "NEG"                          ; 35.
    ISTR "NOP"                          ; 36.
    ISTR "OR"                           ; 37.
    ISTR "OTDR"                         ; 38.
    ISTR "OTIR"                         ; 39.
    ISTR "OUT"                          ; 40.
    ISTR "OUTD"                         ; 41.
    ISTR "OUTI"                         ; 42.
    ISTR "POP"                          ; 43.
    ISTR "PUSH"                         ; 44.
    ISTR "RES"                          ; 45.
    ISTR "RET"                          ; 46.
    ISTR "RETI"                         ; 47.
    ISTR "RETN"                         ; 48.
    ISTR "RL"                           ; 49.
    ISTR "RLA"                          ; 50.
    ISTR "RLC"                          ; 51.
    ISTR "RLCA"                         ; 52.
    ISTR "RLD"                          ; 53.
    ISTR "RR"                           ; 54.
    ISTR "RRA"                          ; 55.
    ISTR "RRC"                          ; 56.
    ISTR "RRCA"                         ; 57.
    ISTR "RRD"                          ; 58.
    ISTR "RST"                          ; 59.
    ISTR "SBC"                          ; 60.
    ISTR "SCF"                          ; 61.
    ISTR "SET"                          ; 62.
    ISTR "SLA"                          ; 63.
    ISTR "SLL"                          ; 64.
    ISTR "SRA"                          ; 65.
    ISTR "SRL"                          ; 66.
    ISTR "SUB"                          ; 67.
    ISTR "XOR"                          ; 68.

fxTab: ; Fixed operands, 1 to 36, each ending with bit 7 set.
    ISTR "A"                            ; 1.
    ISTR "B"                            ; 2.
    ISTR "C"                            ; 3.
    ISTR "D"                            ; 4.
    ISTR "E"                            ; 5.
    ISTR "H"                            ; 6.
    ISTR "L"                            ; 7.
    ISTR "I"                            ; 8.
    ISTR "R"                            ; 9.
    ISTR "AF"                           ; 10.
    ISTR "AF'"                          ; 11.
    ISTR "BC"                           ; 12.
    ISTR "DE"                           ; 13.
    ISTR "HL"                           ; 14.
    ISTR "SP"                           ; 15.
    ISTR "IX"                           ; 16.
    ISTR "IY"                           ; 17.
    ISTR "IXH"                          ; 18.
    ISTR "IXL"                          ; 19.
    ISTR "IYH"                          ; 20.
    ISTR "IYL"                          ; 21.
    ISTR "(BC)"                         ; 22.
    ISTR "(DE)"                         ; 23.
    ISTR "(HL)"                         ; 24.
    ISTR "(SP)"                         ; 25.
    ISTR "(C)"                          ; 26.
    ISTR "(IX)"                         ; 27.
    ISTR "(IY)"                         ; 28.
    ISTR "NZ"                           ; 29.
    ISTR "Z"                            ; 30.
    ISTR "NC"                           ; 31.
    ISTR "PO"                           ; 32.
    ISTR "PE"                           ; 33.
    ISTR "P"                            ; 34.
    ISTR "M"                            ; 35.
    ISTR "0"                            ; 36.
