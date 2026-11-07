; Symbols: by value through the sorted
; globals and the private group of a
; scope, by name, and printed. A symbol
; record is Atom's 8 bytes: the packed
; name, flags in byte 5 (private 80h,
; label 10h, alias 08h), the value.
;
; A scope is named by its owner's value:
; the greatest global label at or below
; an address. The group it owns is read
; into the scratch space above the
; regions and the resident globals when
; it fits there.

;@ROUTINE IN HL OUT HL
; The first global whose value is HL or
; more: its index, or the count.
;
; Search by value.

gFind:
  ld (gWant),hl  ; The value.

; The first record whose first value is
; not below the one wanted.

; The index.

  ld de,(gIndex)
  ld bc,0        ; Record 0.

; One record.

.rec:
  ld hl,(gRecs)  ; Any left?
  or a           ; Compare
  sbc hl,bc      ; with the count.
  jr z,.from     ; No.
  ex de,hl       ; HL the index entry.
  call ldDE      ; Its first value,
  push hl        ; Keep it.
  ld hl,(gWant)  ; Compare: wanted -
                 ; first - 1,
  scf            ; with carry
  sbc hl,de      ; when first >= wanted.
  pop de         ; The next entry.
  jr c,.from     ; Not below: stop.
  inc bc         ; The next record.
  jr .rec        ; Again.

; From the record before, two records'
; globals at most.

.from:
  ld h,b         ; The record.
  ld l,c         ; Record 0?
  ld a,h         ; Test
  or l           ; it.
  jr z,.r0       ; Yes.
  dec hl         ; The one before.

; Its first index.

.r0:
  add hl,hl      ; Times
  add hl,hl      ; sixteen:
  add hl,hl      ; the first
  add hl,hl      ; global in it.
  ex de,hl       ; DE the start.
  ld hl,32       ; The end,
  add hl,de      ; 32 on,
  push hl        ; capped
  ld bc,(hdN)    ; at the count.
  or a           ; Clear carry.
  sbc hl,bc      ; Past it?
  pop hl         ; The end.
  jr c,.lin      ; No.
  ld h,b         ; Yes:
  ld l,c         ; the count.

; A linear search from DE to HL.

.lin:
  ex de,hl       ; HL the index, DE the
                 ; end.

; One global.

.step:
  call cpHD      ; Compare.
  ret nc         ; Yes.
  push de        ; Keep the end.
  call gVal      ; Its value in DE.
  push hl        ; Keep the index.
  ld hl,(gWant)  ; wanted - value - 1:
  scf            ; carry when
  sbc hl,de      ; value >= wanted.
  pop hl         ; The index.
  pop de         ; The end.
  ret c          ; Found.
  inc hl         ; The next.
  jr .step       ; Again.

;@ROUTINE IN HL OUT DE PRESERVES HL
; Global HL's value.
;
; A global's value.

gVal:
  push hl        ; Keep the index.
  call gPtr      ; Its record.
  ld de,syValue  ; Its value.
  add hl,de      ; There.
  ld e,(hl)      ; Low.
  inc hl         ; High.
  ld d,(hl)      ; Kept.
  pop hl         ; The index.
  ret            ; Return.

;@ROUTINE IN HL OUT HL,CARRY
; The greatest global label at or below
; HL: its index; carry if none.
;
; The label in force at HL.

gBelow:
  inc hl         ; The first above HL.
  ld a,h         ; HL was FFFFh:
  or l           ; every global
  jr nz,.find    ; is at or below.
  ld hl,(hdN)    ; From the last.
  jr .back       ; Back.

; Found by value.

.find:
  call gFind     ; The first above.

; Back to a label.

.back:
  ld a,h         ; At the first?
  or l           ; Test.
  scf            ; None if so.
  ret z          ; Return.
  dec hl         ; The one before.
  push hl        ; Keep it.
  call gPtr      ; Its record.
  call isLabel   ; A label?
  pop hl         ; The index.
  jr z,.back     ; No: further back.
  or a           ; Found.
  ret            ; No carry.

;@ROUTINE IN HL OUT A,ZERO PRESERVES BC,DE,HL
; NZ when the record at HL is a label.
;
; Its label bit.

isLabel:
  ld a,$10       ; The label bit.

;@ROUTINE IN A,HL OUT A,ZERO PRESERVES BC,DE,HL
; Byte 5 of the record at HL masked
; by A.
;
; A record's flags.

recFlag:
  push hl        ; Keep the record.
  push de        ; And DE.
  ld de,5        ; Byte 5:
  add hl,de      ; the flags.
  and (hl)       ; Masked.
  pop de         ; Restore DE.
  pop hl         ; The record.
  ret            ; Return.

;@ROUTINE IN HL OUT DE
; The scope at HL: its owner's value,
; FFFFh when there is none.
;
; A scope.

scopeOf:
  call gBelow    ; The owner.
  ld de,$FFFF    ; None:
  ret c          ; FFFFh.
  jr gVal        ; Its value.

;@ROUTINE IN DE
; Read the private group of the scope DE
; into the scratch space: scN its
; records at scBase, none when it has no
; group or the group does not fit.
;
; The scope's privates.

scGet:
  ld hl,(scVal)  ; The one held?
  or a           ; Compare
  sbc hl,de      ; with it.
  ret z          ; Already.
  ld (scVal),de  ; This one now,
  ld hl,0        ; with none
  ld (scN),hl    ; until found.
  ld a,d         ; No scope?
  and e          ; FFFFh
  inc a          ; means none.
  ret z          ; None.

; The downward list.

  ld hl,(downPtr)

; One entry.

.ent:
  push hl        ; At its end?

; Compare

  ld bc,(downEnd)
  or a           ; with
  sbc hl,bc      ; the end.
  pop hl         ; The entry.
  ret nc         ; No group.
  ld a,(hl)      ; Its tag.
  cp 2           ; A group?
  ld bc,4        ; A length is 4 bytes.
  jr nz,.skip    ; No.
  push hl        ; Keep it.
  ld bc,6        ; Its owner.
  add hl,bc      ; There.
  ld a,(hl)      ; Low.
  inc hl         ; High.
  ld h,(hl)      ; The owner's value.
  ld l,a         ; Complete.
  or a           ; This scope's?
  sbc hl,de      ; Compare.
  pop hl         ; The entry.
  ld bc,8        ; A group is 8 bytes.
  jr z,.mine     ; Yes.

; The next entry.

.skip:
  add hl,bc      ; Past it.
  jr .ent        ; Again.

; Its count first: does it fit?

.mine:
  push hl        ; Keep the entry.
  ld bc,4        ; The count.
  add hl,bc      ; There.
  ld c,(hl)      ; Low.
  inc hl         ; High.
  ld b,(hl)      ; Kept.
  ld h,b         ; Its bytes:
  ld l,c         ; the count
  add hl,hl      ; times
  add hl,hl      ; eight.
  add hl,hl      ; Done.
  push hl        ; Keep them.

; The room: from the base

  ld de,(scBase)
  add hl,de      ; to the downward list.

; Past it?

  ld de,(downPtr)
  or a           ; Compare,
  sbc hl,de      ; carry when it fits.
  pop de         ; The bytes.
  pop hl         ; The entry.
  ret nc         ; No room: no privates.
  ld a,d         ; None at all?
  or e           ; Test.
  ret z          ; Then none.
  push bc        ; Keep the count.
  push de        ; And the bytes.
  inc hl         ; The position: record,
  call ldDE      ; low
  ld a,(hl)      ; the offset.
  call sSave     ; Keep the stream's
                 ; place.
  ex de,hl       ; The group's record
  call sSeek     ; and offset.
  pop bc         ; The bytes.

; Into the scratch.

  ld hl,(scBase)

; One byte.

.copy:
  call sByte     ; It.
  ld (hl),a      ; Kept.
  inc hl         ; Next.
  dec bc         ; Counted.
  ld a,b         ; All?
  or c           ; Test.
  jr nz,.copy    ; No.
  pop hl         ; The count.
  ld (scN),hl    ; Held.
  jp sRest       ; The stream's place
                 ; back.

;@ROUTINE IN HL OUT DE PRESERVES HL
; Hash the six-byte packed name at HL as
; the writer does: h = h*33 + byte from
; 5381, byte 5 masked to 87h.
;
; A name's hash.

nmHash:
  push hl        ; Keep the name.
  push bc        ; And BC.
  ld de,5381     ; The hash.
  ld b,6         ; Six bytes.

; One byte.

.byte:
  push hl        ; Keep the place.
  ld h,d         ; h,
  ld l,e         ; times
  add hl,hl      ; 2,
  add hl,hl      ; 4,
  add hl,hl      ; 8,
  add hl,hl      ; 16,
  add hl,hl      ; 32,
  add hl,de      ; 33.
  ex de,hl       ; In DE.
  pop hl         ; The place.
  ld a,b         ; The last byte,
  dec a          ; at B = 1?
  ld a,(hl)      ; The byte.
  jr nz,.plain   ; Not the last.
  and $87        ; The last: masked.

; Add it.

.plain:
  add a,e        ; Low.
  ld e,a         ; Kept.
  jr nc,.nc      ; No carry.
  inc d          ; Carry.

; The next.

.nc:
  inc hl         ; On.
  djnz .byte     ; All six.
  pop bc         ; Restore BC.
  pop hl         ; The name.
  ret            ; Return.

;@ROUTINE IN HL PRESERVES BC,HL
; Print the name of the record at HL,
; with a period for a private.
;
; A name.

nmPrint:
  push bc        ; Keep BC.
  ld a,$80       ; Private?
  call recFlag   ; Test.
  push hl        ; Kept for the caller.
  ld a,'.'       ; A period
  call nz,putc   ; for a private.
  ld b,3         ; Three words.

; One word.

.word:
  call ldDE      ; Low.
  push hl        ; Keep the place.
  push bc        ; And the count.
  ex de,hl       ; HL the word.
  dec b          ; The last word?
  jr nz,.three   ; No.
  ld a,h         ; Eleven bits:
  and 7          ; drop the flags.
  ld h,a         ; c7*40 + c8.
  call div40     ; c8 in A, c7 in HL.
  jr .two        ; Print them.

; c1*1600 + c2*40 + c3.

.three:
  call div40     ; c3 in A, the rest in
                 ; HL.
  push af        ; Keep c3.
  call div40     ; c2 in A, c1 in HL.
  push af        ; Keep c2.
  ld a,l         ; c1.
  call r40       ; Printed.
  pop af         ; c2.
  call r40       ; Printed.
  pop af         ; c3.
  call r40       ; Printed.
  jr .done       ; The next word.

; c7 then c8.

.two:
  push af        ; Keep c8.
  ld a,l         ; c7.
  call r40       ; Printed.
  pop af         ; c8.
  call r40       ; Printed.

; The next word.

.done:
  pop bc         ; The count.
  pop hl         ; The place.
  djnz .word     ; All three.
  pop hl         ; The record.
  pop bc         ; Restore BC.
  ret            ; Return.

;@ROUTINE IN HL OUT A,HL PRESERVES BC,DE
; Divide HL by 40: the remainder in A,
; the quotient in HL.
;
; HL / 40.

div40:
  push bc        ; Keep BC.
  ld b,16        ; Sixteen bits.
  xor a          ; The remainder.

; One bit.

.bit:
  add hl,hl      ; Shift a bit out
  rla            ; into the remainder.
  cp 40          ; At least 40?
  jr c,.no       ; No.
  sub 40         ; Take it off,
  inc l          ; and set the
                 ; quotient's bit.

; The next bit.

.no:
  djnz .bit      ; All sixteen.
  pop bc         ; Restore BC.
  ret            ; A remainder, HL
                 ; quotient.

;@ROUTINE IN A PRESERVES BC,DE,HL
; Print RADIX-40 code A; code 0 is
; padding and prints nothing.
;
; One character.

r40:
  or a           ; Padding?
  ret z          ; Nothing.
  add a,'A'-1    ; 1 to 26: A to Z.
  cp 'Z'+1       ; A letter?
  jr c,.out      ; Yes.
  sub 'Z'+1-'0'  ; 27 to 36: 0 to 9.
  cp '9'+1       ; A digit?
  jr c,.out      ; Yes.
  ld a,'_'       ; 37: the underscore.

; Print it.

.out:
  jp putc        ; Printed.

;@ROUTINE IN HL,B OUT CARRY
; Pack B characters at HL into the
; six-byte key at keyBuf, as Atom does.
; Carry when they cannot be a name.
;
; Pack a name.

nmPack:
  ld a,b         ; One to eight
                 ; characters.
  or a           ; None?
  scf            ; Fail.
  ret z          ; Return.
  cp 9           ; More than eight?
  ccf            ; Carry if so.
  ret c          ; Fail.
  ld de,keyBuf   ; The key.
  ld c,3         ; Three words.

; One word.

.word:
  push de        ; Keep the place.
  push bc        ; And the word count.
  ld a,c         ; Characters in it:
  dec a          ; two in the last,
  ld c,2         ; three
  jr z,.last     ; in
  inc c          ; the others.

; C characters into DE.

.last:
  ld de,0        ; The word.

; word = word*40 + code.

.char:
  push hl        ; Keep the text.
  ex de,hl       ; HL the word.
  add hl,hl      ; Times 2,
  add hl,hl      ; 4,
  add hl,hl      ; 8,
  ld d,h         ; kept,
  ld e,l         ; then
  add hl,hl      ; 16,
  add hl,hl      ; 32,
  add hl,de      ; 40.
  ex de,hl       ; DE the word.
  pop hl         ; The text.
  xor a          ; Padding,
  inc b          ; unless characters
  dec b          ; are left.
  jr z,.code     ; None: zero.
  ld a,(hl)      ; The character.
  inc hl         ; Next.
  dec b          ; Counted.
  push bc        ; Keep the counts.
  call c40       ; Its code.
  pop bc         ; The counts.
  jr c,.bad      ; Not one.

; Add it.

.code:
  add a,e        ; Low.
  ld e,a         ; Kept.
  jr nc,.nc      ; No carry.
  inc d          ; Carry.

; The next character.

.nc:
  dec c          ; In this word?
  jr nz,.char    ; Yes.
  ld a,b         ; Characters left.
  pop bc         ; The word count.
  ld b,a         ; Characters left.
  ex (sp),hl     ; HL the key's place.
  call stDE      ; The word,
  ex (sp),hl     ; HL the text.
  pop de         ; The key's place.
  dec c          ; Another word?
  jr nz,.word    ; Yes.
  or a           ; Packed.
  ret            ; No carry.

; Not a name.

.bad:
  pop bc         ; The word count.
  pop de         ; The place.
  scf            ; Fail.
  ret            ; Return.

;@ROUTINE IN A OUT A,CARRY
; The RADIX-40 code of an uppercase
; letter, digit or underscore; carry if
; it is none of them.
;
; A character's code.

c40:
  ld c,a         ; Keep it.
  cp '_'         ; Underscore:
  ld a,37        ; code 37.
  ret z          ; That one.
  ld a,c         ; The character.
  sub 'A'        ; A letter?
  jr c,.digit    ; Below the letters.
  cp 26          ; Within them?
  ccf            ; Carry if not.
  ret c          ; Not a letter.
  inc a          ; Codes 1 to 26.
  ret            ; No carry.

; 0 to 9: codes 27 to 36.

.digit:
  ld a,c         ; The character.
  sub '0'        ; A digit?
  ret c          ; No.
  cp 10          ; Within them?
  ccf            ; Carry if not.
  ret c          ; Not one.
  add a,27       ; Its code.
  ret            ; No carry.

;@ROUTINE IN HL OUT ZERO PRESERVES HL
; Z when the record at HL has
; keyBuf's name.
;
; Compare names.

keyCmp:
  push hl        ; Keep the record.
  ld de,keyBuf   ; The key.
  ld b,5         ; Five whole bytes.

; One.

.byte:
  ld a,(de)      ; The key's.
  cp (hl)        ; The same?
  jr nz,.out     ; No.
  inc hl         ; Next.
  inc de         ; Next.
  djnz .byte     ; All five.
  ld a,(hl)      ; Byte 5's name bits.
  and 7          ; Only them.
  ex de,hl       ; The key's.
  cp (hl)        ; The same?

; Z when equal.

.out:
  pop hl         ; The record.
  ret            ; Return.

;@ROUTINE OUT HL,CARRY
; The global named keyBuf: its value;
; carry if there is none.
;
; A global by name.

gByKey:
  ld hl,0        ; From the first.

; One global.

.one:
  ld de,(hdN)    ; At the end?
  call cpHD      ; with the count.
  ccf            ; Carry
  ret c          ; at the end.
  push hl        ; Keep the index.
  call gPtr      ; Its record.
  call keyCmp    ; This name?
  pop de         ; The index.
  jr z,recVal    ; Yes: its value.
  ex de,hl       ; The index.
  inc hl         ; The next.
  jr .one        ; Again.

;@ROUTINE IN HL OUT HL PRESERVES BC
; The value of the record at HL;
; no carry.
;
; A record's value.

recVal:
  ld de,syValue  ; Its value.
  add hl,de      ; There.
  ld a,(hl)      ; Low.
  inc hl         ; High.
  ld h,(hl)      ; Kept.
  ld l,a         ; Complete.
  or a           ; No carry.
  ret            ; Return.

;@ROUTINE IN HL,B OUT HL,CARRY
; The value of the name of B characters
; at HL: a global; .name, a private of
; the scope at PC; or Owner.name, a
; private of Owner's scope. Carry if it
; is unknown.
;
; A name's value.

symByNm:
  ld a,(dbgOk)   ; Symbols?
  or a           ; Test.
  scf            ; None:
  ret z          ; unknown.
  ld d,h         ; DE its start.
  ld e,l         ; Kept.
  ld c,b         ; Look for a period.

; One character.

.scan:
  ld a,(hl)      ; It.
  cp '.'         ; A period?
  jr z,.dot      ; Yes.
  inc hl         ; Next.
  dec c          ; Counted.
  jr nz,.scan    ; More.
  ex de,hl       ; A global: the name.
  call nmPack    ; The key.
  ret c          ; Not a name.
  jr gByKey      ; Found or not.

; HL the period, C the characters
; from it.

.dot:
  push hl        ; Keep the place.
  push bc        ; And the count.
  ld a,b         ; The owner's length.
  sub c          ; None?
  jr nz,.owner   ; Owner.name.
  ld hl,(rPC)    ; .name: the scope at
                 ; PC.
  call scopeOf   ; Its owner's value.
  jr .held       ; Its privates.

; The owner, a global label.

.owner:
  ld b,a         ; Its length.
  ex de,hl       ; Its name.
  call nmPack    ; The key.
  jr c,.fail     ; Not a name.
  call gByKey    ; Its value.
  jr c,.fail     ; Unknown.
  ex de,hl       ; The scope.

; Its privates.

.held:
  call scGet     ; Read.
  pop bc         ; The count from the
                 ; period.
  pop hl         ; The period.
  inc hl         ; The name after it.
  dec c          ; Its length.
  ld b,c         ; Kept.
  call nmPack    ; The key.
  ret c          ; Not a name.
  ld iy,keyCmp   ; By name.
  call pvEach    ; Found?
  scf            ; Unknown
  ret nz         ; if not.
  jr recVal      ; Its value.

; Unknown.

.fail:
  pop bc         ; Drop the count,
  pop hl         ; and the place.
  scf            ; Unknown.
  ret            ; Return.

;@ROUTINE IN HL
; Print every symbol whose value is HL:
; the globals, then the privates of the
; scope there.
;
; The names of a value.

namesAt:

; The value.

  ld (nmWant),hl
  xor a          ; None
  ld (nmAny),a   ; printed yet.
  call runFrst   ; The globals with it.

; One.

.glob:
  call runNext   ; The next, carry when
                 ; done.
  jr c,.priv     ; Done.
  call .name     ; Printed.
  jr .glob       ; Again.

; The privates there.

.priv:

; The scope.

  ld hl,(nmWant)
  call scopeOf   ; Its owner.
  call scGet     ; Its group.
  ld iy,.pv      ; Each with the value.
  call pvEach    ; Printed.
  ld a,(nmAny)   ; Printed any?
  or a           ; Test.
  ret nz         ; Yes.
  ld a,'-'       ; None.
  jp putc        ; Said.

; A private with the value?

.pv:
  push hl        ; Keep the record.
  call recVal    ; Its value.

; The one wanted?

  ld de,(nmWant)
  sbc hl,de      ; No carry from recVal.
  pop hl         ; The record.
  ret nz         ; No: on.

; Print it; NZ, so the walk goes on.

.name:
  call nmPrint   ; Its name.
  call space     ; A space.
  ld a,1         ; One
  ld (nmAny),a   ; printed.
  or a           ; NZ.
  ret            ; Return.

;@ROUTINE IN IY OUT HL,CARRY,ZERO
; Walk the scope's privates held,
; calling IY with HL each record (BC and
; HL kept for it) until it returns Z:
; then Z, no carry, HL that record. NZ
; and carry when it never does.
;
; Each private.

pvEach:

; From the first.

  ld hl,(scBase)
  ld bc,(scN)    ; Each.

; One.

.one:
  ld a,b         ; Any left?
  or c           ; Test.
  jr z,.none     ; No.
  push bc        ; Keep the count.
  push hl        ; And the record.
  call .call     ; The test.
  pop hl         ; The record.
  pop bc         ; The count.
  jr z,.found    ; It holds.
  ld de,8        ; Eight on.
  add hl,de      ; There.
  dec bc         ; Counted.
  jr .one        ; Again.

; Z and no carry.

.found:
  cp a           ; So.
  ret            ; HL the record.

; NZ and carry.

.none:
  dec a          ; NZ,
  scf            ; carry.
  ret            ; Return.

; Call the test.

.call:
  jp (iy)        ; Its own RET returns.

;@ROUTINE IN HL
; Start a run over the globals whose
; value is HL; runNext gives them.
;
; Start a run.

runFrst:
  ld (rnV),hl    ; The value.
  call gFind     ; The first at or above
                 ; it.
  ld (rnI),hl    ; Kept.
  ret            ; Return.

;@ROUTINE OUT HL,CARRY PRESERVES BC
; The run's next global: HL its record;
; carry when the run is over.
;
; The next of the run.

runNext:
  ld hl,(rnI)    ; Its index.
  ld de,(hdN)    ; Past the last?
  call cpHD      ; with the count.
  ccf            ; Carry
  ret c          ; at the end.
  inc hl         ; The next one's,
  ld (rnI),hl    ; kept.
  dec hl         ; This one.
  push bc        ; Keep BC.
  call gPtr      ; Its record.
  pop bc         ; Restore BC.
  push hl        ; Keep it.
  call recVal    ; Its value.
  ld de,(rnV)    ; The run's?
  sbc hl,de      ; No carry from recVal.
  pop hl         ; The record.
  ret z          ; Yes: no carry.
  scf            ; No: the run is over.
  ret            ; Return.

;@ROUTINE
; Around a reload, by label: bpNames
; keeps each breakpoint's label and
; offset in bpKeep; bpPlace sets each
; one kept to that label's new value
; plus its offset, or clears it when the
; label is gone. A breakpoint with no
; label stays where it was.
;
; Remember.

bpNames:
  xor a          ; Keeping.
  jr bpWalk      ; Each.

; Place them again.

bpPlace:
  ld a,1         ; Placing.

; Each slot.

bpWalk:
  ld (bpMode),a  ; Which.
  ld ix,bpTab    ; The breakpoints.
  ld iy,bpKeep   ; Eight bytes each:
                 ; name, offset.
  ld b,NBP       ; All slots.

; One slot.

.one:
  push bc        ; Keep the count.
  ld a,(bpMode)  ; Placing?
  or a           ; Test.
  jr nz,.place   ; Yes.
  ld (iy+0),a    ; No name yet:
  ld (iy+1),a    ; the address stays.
  ld l,(ix+0)    ; Its address.
  ld h,(ix+1)    ; Complete.
  ld a,h         ; Free?
  or l           ; Test.
  jr z,.next     ; Yes.
  push hl        ; Keep the address.
  call gBelow    ; Its label.
  pop de         ; The address.
  jr c,.next     ; None: by address.
  push de        ; Keep the address.
  call gPtr      ; Its record.
  push iy        ; Its name
  pop de         ; to the slot's keep.
  ld bc,6        ; Six bytes.
  ldir           ; Copied; HL its value.
  ld e,(hl)      ; The value,
  inc hl         ; low
  ld d,(hl)      ; and high.
  pop hl         ; The address.
  or a           ; Less the value:
  sbc hl,de      ; the offset.
  ld (iy+6),l    ; Kept,
  ld (iy+7),h    ; whole.
  jr .next       ; On.

; A name?

.place:
  ld a,(iy+0)    ; Never zero
  or (iy+1)      ; for one.
  jr z,.next     ; No: the address
                 ; stays.
  push iy        ; The name
  pop hl         ; into
  ld de,keyBuf   ; the key.
  ld bc,5        ; Five bytes,
  ldir           ; then
  ld a,(hl)      ; byte 5's
  and 7          ; name bits.
  ld (de),a      ; Kept.
  call gByKey    ; Its value now.
  ld de,0        ; Gone: cleared.
  jr c,.set      ; So.
  ld e,(iy+6)    ; Plus
  ld d,(iy+7)    ; the offset.
  add hl,de      ; The address.
  ex de,hl       ; In DE.

; Store it.

.set:
  ld (ix+0),e    ; Low.
  ld (ix+1),d    ; High.

; The next slot.

.next:
  ld de,8        ; Eight on.
  add iy,de      ; There.
  inc ix         ; Two on.
  inc ix         ; There.
  pop bc         ; The count.
  djnz .one      ; All.
  ret            ; Done.

;@ROUTINE
; After the load scan: replace each
; group's lowest label with its owner's
; value, FFFFh when it has none.
;
; Owners.

grOwn:

; The downward list.

  ld hl,(downPtr)

; One entry.

.ent:

; Compare

  ld de,(downEnd)
  call cpHD      ; the end.
  ret nc         ; Done.
  ld a,(hl)      ; Its tag.
  ld de,4        ; A length: 4 bytes.
  cp 2           ; A group?
  jr nz,.skip    ; No.
  push hl        ; Keep it.
  ld de,6        ; Its lowest label.
  add hl,de      ; There.
  push hl        ; Keep the place.
  ld a,(hl)      ; Low.
  inc hl         ; High.
  ld h,(hl)      ; The label.
  ld l,a         ; Complete.
  and h          ; None,
  inc a          ; FFFFh,
  ld de,$FFFF    ; has no owner.
  jr z,.put      ; So.
  call scopeOf   ; Its owner's value.

; Store it.

.put:
  pop hl         ; The place.
  ld (hl),e      ; Low.
  inc hl         ; High.
  ld (hl),d      ; Kept.
  pop hl         ; The entry.
  ld de,8        ; A group: 8 bytes.

; Past it.

.skip:
  add hl,de      ; The next.
  jr .ent        ; Again.
