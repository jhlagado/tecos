; Symbols: by value through the sorted globals and the private group of a
; scope, by name, and printed. A symbol record is Atom's 8 bytes: the packed
; name, flags in byte 5 (private 80h, label 10h, alias 08h), the value.
;
; A scope is named by its owner's value: the greatest global label at or
; below an address. The group it owns is read into the scratch space above
; the regions and the resident globals when it fits there.

;@ROUTINE IN HL OUT HL
; The first global whose value is HL or more: its index, or the count.

gFind: ; Search by value.
    LD   (gWant),HL                     ; The value.
; The first record whose first value is not below the one wanted.
    LD   DE,(gIndex)                    ; The index.
    LD   BC,0                           ; Record 0.
.rec: ; One record.
    LD   HL,(gRecs)                     ; Any left?
    OR   A                              ; Compare
    SBC  HL,BC                          ; with the count.
    JR   Z,.from                        ; No.
    EX   DE,HL                          ; HL the index entry.
    CALL ldDE                           ; Its first value,
    PUSH HL                             ; Keep it.
    LD   HL,(gWant)                     ; Compare: wanted - first - 1,
    SCF                                 ; with carry
    SBC  HL,DE                          ; when first >= wanted.
    POP  DE                             ; The next entry.
    JR   C,.from                        ; Not below: stop.
    INC  BC                             ; The next record.
    JR   .rec                           ; Again.
.from: ; From the record before, two records' globals at most.
    LD   H,B                            ; The record.
    LD   L,C                            ; Record 0?
    LD   A,H                            ; Test
    OR   L                              ; it.
    JR   Z,.r0                          ; Yes.
    DEC  HL                             ; The one before.
.r0: ; Its first index.
    ADD  HL,HL                          ; Times
    ADD  HL,HL                          ; sixteen:
    ADD  HL,HL                          ; the first
    ADD  HL,HL                          ; global in it.
    EX   DE,HL                          ; DE the start.
    LD   HL,32                          ; The end,
    ADD  HL,DE                          ; 32 on,
    PUSH HL                             ; capped
    LD   BC,(hdN)                       ; at the count.
    OR   A                              ; Clear carry.
    SBC  HL,BC                          ; Past it?
    POP  HL                             ; The end.
    JR   C,.lin                         ; No.
    LD   H,B                            ; Yes:
    LD   L,C                            ; the count.
.lin: ; A linear search from DE to HL.
    EX   DE,HL                          ; HL the index, DE the end.
.step: ; One global.
    CALL cpHD                           ; Compare.
    RET  NC                             ; Yes.
    PUSH DE                             ; Keep the end.
    CALL gVal                           ; Its value in DE.
    PUSH HL                             ; Keep the index.
    LD   HL,(gWant)                     ; wanted - value - 1:
    SCF                                 ; carry when
    SBC  HL,DE                          ; value >= wanted.
    POP  HL                             ; The index.
    POP  DE                             ; The end.
    RET  C                              ; Found.
    INC  HL                             ; The next.
    JR   .step                          ; Again.

;@ROUTINE IN HL OUT DE PRESERVES HL
; Global HL's value.

gVal: ; A global's value.
    PUSH HL                             ; Keep the index.
    CALL gPtr                           ; Its record.
    LD   DE,syValue                     ; Its value.
    ADD  HL,DE                          ; There.
    LD   E,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   D,(HL)                         ; Kept.
    POP  HL                             ; The index.
    RET                                 ; Return.

;@ROUTINE IN HL OUT HL,CARRY
; The greatest global label at or below HL: its index; carry if none.

gBelow: ; The label in force at HL.
    INC  HL                             ; The first above HL.
    LD   A,H                            ; HL was FFFFh:
    OR   L                              ; every global
    JR   NZ,.find                       ; is at or below.
    LD   HL,(hdN)                       ; From the last.
    JR   .back                          ; Back.
.find: ; Found by value.
    CALL gFind                          ; The first above.
.back: ; Back to a label.
    LD   A,H                            ; At the first?
    OR   L                              ; Test.
    SCF                                 ; None if so.
    RET  Z                              ; Return.
    DEC  HL                             ; The one before.
    PUSH HL                             ; Keep it.
    CALL gPtr                           ; Its record.
    CALL isLabel                        ; A label?
    POP  HL                             ; The index.
    JR   Z,.back                        ; No: further back.
    OR   A                              ; Found.
    RET                                 ; No carry.

;@ROUTINE IN HL OUT A,ZERO PRESERVES BC,DE,HL
; NZ when the record at HL is a label.

isLabel: ; Its label bit.
    LD   A,$10                          ; The label bit.

;@ROUTINE IN A,HL OUT A,ZERO PRESERVES BC,DE,HL
; Byte 5 of the record at HL masked by A.

recFlag: ; A record's flags.
    PUSH HL                             ; Keep the record.
    PUSH DE                             ; And DE.
    LD   DE,5                           ; Byte 5:
    ADD  HL,DE                          ; the flags.
    AND  (HL)                           ; Masked.
    POP  DE                             ; Restore DE.
    POP  HL                             ; The record.
    RET                                 ; Return.

;@ROUTINE IN HL OUT DE
; The scope at HL: its owner's value, FFFFh when there is none.

scopeOf: ; A scope.
    CALL gBelow                         ; The owner.
    LD   DE,$FFFF                       ; None:
    RET  C                              ; FFFFh.
    JR   gVal                           ; Its value.

;@ROUTINE IN DE
; Read the private group of the scope DE into the scratch space: scN its
; records at scBase, none when it has no group or the group does not fit.

scGet: ; The scope's privates.
    LD   HL,(scVal)                     ; The one held?
    OR   A                              ; Compare
    SBC  HL,DE                          ; with it.
    RET  Z                              ; Already.
    LD   (scVal),DE                     ; This one now,
    LD   HL,0                           ; with none
    LD   (scN),HL                       ; until found.
    LD   A,D                            ; No scope?
    AND  E                              ; FFFFh
    INC  A                              ; means none.
    RET  Z                              ; None.
    LD   HL,(downPtr)                   ; The downward list.
.ent: ; One entry.
    PUSH HL                             ; At its end?
    LD   BC,(downEnd)                   ; Compare
    OR   A                              ; with
    SBC  HL,BC                          ; the end.
    POP  HL                             ; The entry.
    RET  NC                             ; No group.
    LD   A,(HL)                         ; Its tag.
    CP   2                              ; A group?
    LD   BC,4                           ; A length is 4 bytes.
    JR   NZ,.skip                       ; No.
    PUSH HL                             ; Keep it.
    LD   BC,6                           ; Its owner.
    ADD  HL,BC                          ; There.
    LD   A,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   H,(HL)                         ; The owner's value.
    LD   L,A                            ; Complete.
    OR   A                              ; This scope's?
    SBC  HL,DE                          ; Compare.
    POP  HL                             ; The entry.
    LD   BC,8                           ; A group is 8 bytes.
    JR   Z,.mine                        ; Yes.
.skip: ; The next entry.
    ADD  HL,BC                          ; Past it.
    JR   .ent                           ; Again.
.mine: ; Its count first: does it fit?
    PUSH HL                             ; Keep the entry.
    LD   BC,4                           ; The count.
    ADD  HL,BC                          ; There.
    LD   C,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   B,(HL)                         ; Kept.
    LD   H,B                            ; Its bytes:
    LD   L,C                            ; the count
    ADD  HL,HL                          ; times
    ADD  HL,HL                          ; eight.
    ADD  HL,HL                          ; Done.
    PUSH HL                             ; Keep them.
    LD   DE,(scBase)                    ; The room: from the base
    ADD  HL,DE                          ; to the downward list.
    LD   DE,(downPtr)                   ; Past it?
    OR   A                              ; Compare,
    SBC  HL,DE                          ; carry when it fits.
    POP  DE                             ; The bytes.
    POP  HL                             ; The entry.
    RET  NC                             ; No room: no privates.
    LD   A,D                            ; None at all?
    OR   E                              ; Test.
    RET  Z                              ; Then none.
    PUSH BC                             ; Keep the count.
    PUSH DE                             ; And the bytes.
    INC  HL                             ; The position: record,
    CALL ldDE                           ; low
    LD   A,(HL)                         ; the offset.
    CALL sSave                          ; Keep the stream's place.
    EX   DE,HL                          ; The group's record
    CALL sSeek                          ; and offset.
    POP  BC                             ; The bytes.
    LD   HL,(scBase)                    ; Into the scratch.
.copy: ; One byte.
    CALL sByte                          ; It.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; Next.
    DEC  BC                             ; Counted.
    LD   A,B                            ; All?
    OR   C                              ; Test.
    JR   NZ,.copy                       ; No.
    POP  HL                             ; The count.
    LD   (scN),HL                       ; Held.
    JP   sRest                          ; The stream's place back.

;@ROUTINE IN HL OUT DE PRESERVES HL
; Hash the six-byte packed name at HL as the writer does: h = h*33 + byte
; from 5381, byte 5 masked to 87h.

nmHash: ; A name's hash.
    PUSH HL                             ; Keep the name.
    PUSH BC                             ; And BC.
    LD   DE,5381                        ; The hash.
    LD   B,6                            ; Six bytes.
.byte: ; One byte.
    PUSH HL                             ; Keep the place.
    LD   H,D                            ; h,
    LD   L,E                            ; times
    ADD  HL,HL                          ; 2,
    ADD  HL,HL                          ; 4,
    ADD  HL,HL                          ; 8,
    ADD  HL,HL                          ; 16,
    ADD  HL,HL                          ; 32,
    ADD  HL,DE                          ; 33.
    EX   DE,HL                          ; In DE.
    POP  HL                             ; The place.
    LD   A,B                            ; The last byte,
    DEC  A                              ; at B = 1?
    LD   A,(HL)                         ; The byte.
    JR   NZ,.plain                      ; Not the last.
    AND  $87                            ; The last: masked.
.plain: ; Add it.
    ADD  A,E                            ; Low.
    LD   E,A                            ; Kept.
    JR   NC,.nc                         ; No carry.
    INC  D                              ; Carry.
.nc: ; The next.
    INC  HL                             ; On.
    DJNZ .byte                          ; All six.
    POP  BC                             ; Restore BC.
    POP  HL                             ; The name.
    RET                                 ; Return.

;@ROUTINE IN HL PRESERVES BC,HL
; Print the name of the record at HL, with a period for a private.

nmPrint: ; A name.
    PUSH BC                             ; Keep BC.
    LD   A,$80                          ; Private?
    CALL recFlag                        ; Test.
    PUSH HL                             ; Kept for the caller.
    LD   A,'.'                          ; A period
    CALL NZ,putc                        ; for a private.
    LD   B,3                            ; Three words.
.word: ; One word.
    CALL ldDE                           ; Low.
    PUSH HL                             ; Keep the place.
    PUSH BC                             ; And the count.
    EX   DE,HL                          ; HL the word.
    DEC  B                              ; The last word?
    JR   NZ,.three                      ; No.
    LD   A,H                            ; Eleven bits:
    AND  7                              ; drop the flags.
    LD   H,A                            ; c7*40 + c8.
    CALL div40                          ; c8 in A, c7 in HL.
    JR   .two                           ; Print them.
.three: ; c1*1600 + c2*40 + c3.
    CALL div40                          ; c3 in A, the rest in HL.
    PUSH AF                             ; Keep c3.
    CALL div40                          ; c2 in A, c1 in HL.
    PUSH AF                             ; Keep c2.
    LD   A,L                            ; c1.
    CALL r40                            ; Printed.
    POP  AF                             ; c2.
    CALL r40                            ; Printed.
    POP  AF                             ; c3.
    CALL r40                            ; Printed.
    JR   .done                          ; The next word.
.two: ; c7 then c8.
    PUSH AF                             ; Keep c8.
    LD   A,L                            ; c7.
    CALL r40                            ; Printed.
    POP  AF                             ; c8.
    CALL r40                            ; Printed.
.done: ; The next word.
    POP  BC                             ; The count.
    POP  HL                             ; The place.
    DJNZ .word                          ; All three.
    POP  HL                             ; The record.
    POP  BC                             ; Restore BC.
    RET                                 ; Return.

;@ROUTINE IN HL OUT A,HL PRESERVES BC,DE
; Divide HL by 40: the remainder in A, the quotient in HL.

div40: ; HL / 40.
    PUSH BC                             ; Keep BC.
    LD   B,16                           ; Sixteen bits.
    XOR  A                              ; The remainder.
.bit: ; One bit.
    ADD  HL,HL                          ; Shift a bit out
    RLA                                 ; into the remainder.
    CP   40                             ; At least 40?
    JR   C,.no                          ; No.
    SUB  40                             ; Take it off,
    INC  L                              ; and set the quotient's bit.
.no: ; The next bit.
    DJNZ .bit                           ; All sixteen.
    POP  BC                             ; Restore BC.
    RET                                 ; A remainder, HL quotient.

;@ROUTINE IN A PRESERVES BC,DE,HL
; Print RADIX-40 code A; code 0 is padding and prints nothing.

r40: ; One character.
    OR   A                              ; Padding?
    RET  Z                              ; Nothing.
    ADD  A,'A'-1                        ; 1 to 26: A to Z.
    CP   'Z'+1                          ; A letter?
    JR   C,.out                         ; Yes.
    SUB  'Z'+1-'0'                      ; 27 to 36: 0 to 9.
    CP   '9'+1                          ; A digit?
    JR   C,.out                         ; Yes.
    LD   A,'_'                          ; 37: the underscore.
.out: ; Print it.
    JP   putc                           ; Printed.

;@ROUTINE IN HL,B OUT CARRY
; Pack B characters at HL into the six-byte key at keyBuf, as Atom does.
; Carry when they cannot be a name.

nmPack: ; Pack a name.
    LD   A,B                            ; One to eight characters.
    OR   A                              ; None?
    SCF                                 ; Fail.
    RET  Z                              ; Return.
    CP   9                              ; More than eight?
    CCF                                 ; Carry if so.
    RET  C                              ; Fail.
    LD   DE,keyBuf                      ; The key.
    LD   C,3                            ; Three words.
.word: ; One word.
    PUSH DE                             ; Keep the place.
    PUSH BC                             ; And the word count.
    LD   A,C                            ; Characters in it:
    DEC  A                              ; two in the last,
    LD   C,2                            ; three
    JR   Z,.last                        ; in
    INC  C                              ; the others.
.last: ; C characters into DE.
    LD   DE,0                           ; The word.
.char: ; word = word*40 + code.
    PUSH HL                             ; Keep the text.
    EX   DE,HL                          ; HL the word.
    ADD  HL,HL                          ; Times 2,
    ADD  HL,HL                          ; 4,
    ADD  HL,HL                          ; 8,
    LD   D,H                            ; kept,
    LD   E,L                            ; then
    ADD  HL,HL                          ; 16,
    ADD  HL,HL                          ; 32,
    ADD  HL,DE                          ; 40.
    EX   DE,HL                          ; DE the word.
    POP  HL                             ; The text.
    XOR  A                              ; Padding,
    INC  B                              ; unless characters
    DEC  B                              ; are left.
    JR   Z,.code                        ; None: zero.
    LD   A,(HL)                         ; The character.
    INC  HL                             ; Next.
    DEC  B                              ; Counted.
    PUSH BC                             ; Keep the counts.
    CALL c40                            ; Its code.
    POP  BC                             ; The counts.
    JR   C,.bad                         ; Not one.
.code: ; Add it.
    ADD  A,E                            ; Low.
    LD   E,A                            ; Kept.
    JR   NC,.nc                         ; No carry.
    INC  D                              ; Carry.
.nc: ; The next character.
    DEC  C                              ; In this word?
    JR   NZ,.char                       ; Yes.
    LD   A,B                            ; Characters left.
    POP  BC                             ; The word count.
    LD   B,A                            ; Characters left.
    EX   (SP),HL                        ; HL the key's place.
    CALL stDE                           ; The word,
    EX   (SP),HL                        ; HL the text.
    POP  DE                             ; The key's place.
    DEC  C                              ; Another word?
    JR   NZ,.word                       ; Yes.
    OR   A                              ; Packed.
    RET                                 ; No carry.
.bad: ; Not a name.
    POP  BC                             ; The word count.
    POP  DE                             ; The place.
    SCF                                 ; Fail.
    RET                                 ; Return.

;@ROUTINE IN A OUT A,CARRY
; The RADIX-40 code of an uppercase letter, digit or underscore; carry if
; it is none of them.

c40: ; A character's code.
    LD   C,A                            ; Keep it.
    CP   '_'                            ; Underscore:
    LD   A,37                           ; code 37.
    RET  Z                              ; That one.
    LD   A,C                            ; The character.
    SUB  'A'                            ; A letter?
    JR   C,.digit                       ; Below the letters.
    CP   26                             ; Within them?
    CCF                                 ; Carry if not.
    RET  C                              ; Not a letter.
    INC  A                              ; Codes 1 to 26.
    RET                                 ; No carry.
.digit: ; 0 to 9: codes 27 to 36.
    LD   A,C                            ; The character.
    SUB  '0'                            ; A digit?
    RET  C                              ; No.
    CP   10                             ; Within them?
    CCF                                 ; Carry if not.
    RET  C                              ; Not one.
    ADD  A,27                           ; Its code.
    RET                                 ; No carry.

;@ROUTINE IN HL OUT ZERO PRESERVES HL
; Z when the record at HL has keyBuf's name.

keyCmp: ; Compare names.
    PUSH HL                             ; Keep the record.
    LD   DE,keyBuf                      ; The key.
    LD   B,5                            ; Five whole bytes.
.byte: ; One.
    LD   A,(DE)                         ; The key's.
    CP   (HL)                           ; The same?
    JR   NZ,.out                        ; No.
    INC  HL                             ; Next.
    INC  DE                             ; Next.
    DJNZ .byte                          ; All five.
    LD   A,(HL)                         ; Byte 5's name bits.
    AND  7                              ; Only them.
    EX   DE,HL                          ; The key's.
    CP   (HL)                           ; The same?
.out: ; Z when equal.
    POP  HL                             ; The record.
    RET                                 ; Return.

;@ROUTINE OUT HL,CARRY
; The global named keyBuf: its value; carry if there is none.

gByKey: ; A global by name.
    LD   HL,0                           ; From the first.
.one: ; One global.
    LD   DE,(hdN)                       ; At the end?
    CALL cpHD                           ; with the count.
    CCF                                 ; Carry
    RET  C                              ; at the end.
    PUSH HL                             ; Keep the index.
    CALL gPtr                           ; Its record.
    CALL keyCmp                         ; This name?
    POP  DE                             ; The index.
    JR   Z,recVal                       ; Yes: its value.
    EX   DE,HL                          ; The index.
    INC  HL                             ; The next.
    JR   .one                           ; Again.

;@ROUTINE IN HL OUT HL PRESERVES BC
; The value of the record at HL; no carry.

recVal: ; A record's value.
    LD   DE,syValue                     ; Its value.
    ADD  HL,DE                          ; There.
    LD   A,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   H,(HL)                         ; Kept.
    LD   L,A                            ; Complete.
    OR   A                              ; No carry.
    RET                                 ; Return.

;@ROUTINE IN HL,B OUT HL,CARRY
; The value of the name of B characters at HL: a global; .name, a private
; of the scope at PC; or Owner.name, a private of Owner's scope. Carry if
; it is unknown.

symByNm: ; A name's value.
    LD   A,(dbgOk)                      ; Symbols?
    OR   A                              ; Test.
    SCF                                 ; None:
    RET  Z                              ; unknown.
    LD   D,H                            ; DE its start.
    LD   E,L                            ; Kept.
    LD   C,B                            ; Look for a period.
.scan: ; One character.
    LD   A,(HL)                         ; It.
    CP   '.'                            ; A period?
    JR   Z,.dot                         ; Yes.
    INC  HL                             ; Next.
    DEC  C                              ; Counted.
    JR   NZ,.scan                       ; More.
    EX   DE,HL                          ; A global: the name.
    CALL nmPack                         ; The key.
    RET  C                              ; Not a name.
    JR   gByKey                         ; Found or not.
.dot: ; HL the period, C the characters from it.
    PUSH HL                             ; Keep the place.
    PUSH BC                             ; And the count.
    LD   A,B                            ; The owner's length.
    SUB  C                              ; None?
    JR   NZ,.owner                      ; Owner.name.
    LD   HL,(rPC)                       ; .name: the scope at PC.
    CALL scopeOf                        ; Its owner's value.
    JR   .held                          ; Its privates.
.owner: ; The owner, a global label.
    LD   B,A                            ; Its length.
    EX   DE,HL                          ; Its name.
    CALL nmPack                         ; The key.
    JR   C,.fail                        ; Not a name.
    CALL gByKey                         ; Its value.
    JR   C,.fail                        ; Unknown.
    EX   DE,HL                          ; The scope.
.held: ; Its privates.
    CALL scGet                          ; Read.
    POP  BC                             ; The count from the period.
    POP  HL                             ; The period.
    INC  HL                             ; The name after it.
    DEC  C                              ; Its length.
    LD   B,C                            ; Kept.
    CALL nmPack                         ; The key.
    RET  C                              ; Not a name.
    LD   IY,keyCmp                      ; By name.
    CALL pvEach                         ; Found?
    SCF                                 ; Unknown
    RET  NZ                             ; if not.
    JR   recVal                         ; Its value.
.fail: ; Unknown.
    POP  BC                             ; Drop the count,
    POP  HL                             ; and the place.
    SCF                                 ; Unknown.
    RET                                 ; Return.

;@ROUTINE IN HL
; Print every symbol whose value is HL: the globals, then the privates of
; the scope there.

namesAt: ; The names of a value.
    LD   (nmWant),HL                    ; The value.
    XOR  A                              ; None
    LD   (nmAny),A                      ; printed yet.
    CALL runFrst                        ; The globals with it.
.glob: ; One.
    CALL runNext                        ; The next, carry when done.
    JR   C,.priv                        ; Done.
    CALL .name                          ; Printed.
    JR   .glob                          ; Again.
.priv: ; The privates there.
    LD   HL,(nmWant)                    ; The scope.
    CALL scopeOf                        ; Its owner.
    CALL scGet                          ; Its group.
    LD   IY,.pv                         ; Each with the value.
    CALL pvEach                         ; Printed.
    LD   A,(nmAny)                      ; Printed any?
    OR   A                              ; Test.
    RET  NZ                             ; Yes.
    LD   A,'-'                          ; None.
    JP   putc                           ; Said.
.pv: ; A private with the value?
    PUSH HL                             ; Keep the record.
    CALL recVal                         ; Its value.
    LD   DE,(nmWant)                    ; The one wanted?
    SBC  HL,DE                          ; No carry from recVal.
    POP  HL                             ; The record.
    RET  NZ                             ; No: on.
.name: ; Print it; NZ, so the walk goes on.
    CALL nmPrint                        ; Its name.
    CALL space                          ; A space.
    LD   A,1                            ; One
    LD   (nmAny),A                      ; printed.
    OR   A                              ; NZ.
    RET                                 ; Return.

;@ROUTINE IN IY OUT HL,CARRY,ZERO
; Walk the scope's privates held, calling IY with HL each record (BC and
; HL kept for it) until it returns Z: then Z, no carry, HL that record.
; NZ and carry when it never does.

pvEach: ; Each private.
    LD   HL,(scBase)                    ; From the first.
    LD   BC,(scN)                       ; Each.
.one: ; One.
    LD   A,B                            ; Any left?
    OR   C                              ; Test.
    JR   Z,.none                        ; No.
    PUSH BC                             ; Keep the count.
    PUSH HL                             ; And the record.
    CALL .call                          ; The test.
    POP  HL                             ; The record.
    POP  BC                             ; The count.
    JR   Z,.found                       ; It holds.
    LD   DE,8                           ; Eight on.
    ADD  HL,DE                          ; There.
    DEC  BC                             ; Counted.
    JR   .one                           ; Again.
.found: ; Z and no carry.
    CP   A                              ; So.
    RET                                 ; HL the record.
.none: ; NZ and carry.
    DEC  A                              ; NZ,
    SCF                                 ; carry.
    RET                                 ; Return.
.call: ; Call the test.
    JP   (IY)                           ; Its own RET returns.

;@ROUTINE IN HL
; Start a run over the globals whose value is HL; runNext gives them.

runFrst: ; Start a run.
    LD   (rnV),HL                       ; The value.
    CALL gFind                          ; The first at or above it.
    LD   (rnI),HL                       ; Kept.
    RET                                 ; Return.

;@ROUTINE OUT HL,CARRY PRESERVES BC
; The run's next global: HL its record; carry when the run is over.

runNext: ; The next of the run.
    LD   HL,(rnI)                       ; Its index.
    LD   DE,(hdN)                       ; Past the last?
    CALL cpHD                           ; with the count.
    CCF                                 ; Carry
    RET  C                              ; at the end.
    INC  HL                             ; The next one's,
    LD   (rnI),HL                       ; kept.
    DEC  HL                             ; This one.
    PUSH BC                             ; Keep BC.
    CALL gPtr                           ; Its record.
    POP  BC                             ; Restore BC.
    PUSH HL                             ; Keep it.
    CALL recVal                         ; Its value.
    LD   DE,(rnV)                       ; The run's?
    SBC  HL,DE                          ; No carry from recVal.
    POP  HL                             ; The record.
    RET  Z                              ; Yes: no carry.
    SCF                                 ; No: the run is over.
    RET                                 ; Return.

;@ROUTINE
; Around a reload, by label: bpNames keeps each breakpoint's label and
; offset in bpKeep; bpPlace sets each one kept to that label's new value
; plus its offset, or clears it when the label is gone. A breakpoint with
; no label stays where it was.

bpNames: ; Remember.
    XOR  A                              ; Keeping.
    JR   bpWalk                         ; Each.
bpPlace: ; Place them again.
    LD   A,1                            ; Placing.
bpWalk: ; Each slot.
    LD   (bpMode),A                     ; Which.
    LD   IX,bpTab                       ; The breakpoints.
    LD   IY,bpKeep                      ; Eight bytes each: name, offset.
    LD   B,NBP                          ; All slots.
.one: ; One slot.
    PUSH BC                             ; Keep the count.
    LD   A,(bpMode)                     ; Placing?
    OR   A                              ; Test.
    JR   NZ,.place                      ; Yes.
    LD   (IY+0),A                       ; No name yet:
    LD   (IY+1),A                       ; the address stays.
    LD   L,(IX+0)                       ; Its address.
    LD   H,(IX+1)                       ; Complete.
    LD   A,H                            ; Free?
    OR   L                              ; Test.
    JR   Z,.next                        ; Yes.
    PUSH HL                             ; Keep the address.
    CALL gBelow                         ; Its label.
    POP  DE                             ; The address.
    JR   C,.next                        ; None: by address.
    PUSH DE                             ; Keep the address.
    CALL gPtr                           ; Its record.
    PUSH IY                             ; Its name
    POP  DE                             ; to the slot's keep.
    LD   BC,6                           ; Six bytes.
    LDIR                                ; Copied; HL its value.
    LD   E,(HL)                         ; The value,
    INC  HL                             ; low
    LD   D,(HL)                         ; and high.
    POP  HL                             ; The address.
    OR   A                              ; Less the value:
    SBC  HL,DE                          ; the offset.
    LD   (IY+6),L                       ; Kept,
    LD   (IY+7),H                       ; whole.
    JR   .next                          ; On.
.place: ; A name?
    LD   A,(IY+0)                       ; Never zero
    OR   (IY+1)                         ; for one.
    JR   Z,.next                        ; No: the address stays.
    PUSH IY                             ; The name
    POP  HL                             ; into
    LD   DE,keyBuf                      ; the key.
    LD   BC,5                           ; Five bytes,
    LDIR                                ; then
    LD   A,(HL)                         ; byte 5's
    AND  7                              ; name bits.
    LD   (DE),A                         ; Kept.
    CALL gByKey                         ; Its value now.
    LD   DE,0                           ; Gone: cleared.
    JR   C,.set                         ; So.
    LD   E,(IY+6)                       ; Plus
    LD   D,(IY+7)                       ; the offset.
    ADD  HL,DE                          ; The address.
    EX   DE,HL                          ; In DE.
.set: ; Store it.
    LD   (IX+0),E                       ; Low.
    LD   (IX+1),D                       ; High.
.next: ; The next slot.
    LD   DE,8                           ; Eight on.
    ADD  IY,DE                          ; There.
    INC  IX                             ; Two on.
    INC  IX                             ; There.
    POP  BC                             ; The count.
    DJNZ .one                           ; All.
    RET                                 ; Done.

;@ROUTINE
; After the load scan: replace each group's lowest label with its owner's
; value, FFFFh when it has none.

grOwn: ; Owners.
    LD   HL,(downPtr)                   ; The downward list.
.ent: ; One entry.
    LD   DE,(downEnd)                   ; Compare
    CALL cpHD                           ; the end.
    RET  NC                             ; Done.
    LD   A,(HL)                         ; Its tag.
    LD   DE,4                           ; A length: 4 bytes.
    CP   2                              ; A group?
    JR   NZ,.skip                       ; No.
    PUSH HL                             ; Keep it.
    LD   DE,6                           ; Its lowest label.
    ADD  HL,DE                          ; There.
    PUSH HL                             ; Keep the place.
    LD   A,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   H,(HL)                         ; The label.
    LD   L,A                            ; Complete.
    AND  H                              ; None,
    INC  A                              ; FFFFh,
    LD   DE,$FFFF                       ; has no owner.
    JR   Z,.put                         ; So.
    CALL scopeOf                        ; Its owner's value.
.put: ; Store it.
    POP  HL                             ; The place.
    LD   (HL),E                         ; Low.
    INC  HL                             ; High.
    LD   (HL),D                         ; Kept.
    POP  HL                             ; The entry.
    LD   DE,8                           ; A group: 8 bytes.
.skip: ; Past it.
    ADD  HL,DE                          ; The next.
    JR   .ent                           ; Again.
