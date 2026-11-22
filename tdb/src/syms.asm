; Symbols: by value through the sorted
; globals and the private group of a
; scope, by name, and printed. A symbol
; record is format 1's 8 bytes: packed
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