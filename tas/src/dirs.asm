; The directives: ORG, DS, ALIGN, DB, DW
; and strings, plus END. Each handler is
; entered from operate with HL at its
; operands and ends at stmtEnd.

; Handlers by directive number; 0
; is EQU.

DIRTAB:   DW    doBad
  DW doOrg
  DW doDb
  DW doDw        ; 3, DW.
  DW doDs        ; 4, DS.
  DW doAlign     ; 5, ALIGN.
  DW doCstr      ; 6, CSTR.
  DW doPstr      ; 7, PSTR.
  DW doIstr      ; 8, ISTR.
  DW doIncb      ; 9, INCBIN.
  DW stmtEnd     ; 10, END: no output.

; doBad: EQU with no name before it
; reaches the directive table.

doBad:
  jp erUnk

; doIncb reports the unsupported
; directive error for INCBIN.

doIncb:
  jp erDir

; doOrg sets the cursor. Before any byte
; exists it only moves the base address,
; so several ORGs may precede the code.
; After bytes exist it may only go
; forward, and the gap fills with zeros
; in the output.

doOrg:
  call exprCon
  ld a,b         ; A driver cannot move
                 ; by a relocatable.
  call absQ      ; Kinds must be
                 ; absolute in a driver.
  push hl
  ld hl,(PTR)    ; Has anything been
                 ; emitted or reserved
                 ; yet?

; Same as the start: nothing yet.

  ld bc,(IMGBASE)
  or a
  sbc hl,bc
  jr nz,.later   ; Bytes exist: the
                 ; slower path.

; No: address DE will be at
; memory IMGBASE.

  ld hl,(IMGBASE)
  or a
  sbc hl,de      ; DELTA is memory less
                 ; address.
  ld (DELTA),hl  ; All later addresses
                 ; follow from this.
  pop hl
  jp stmtEnd

.later:
  push de
  call here      ; DE is the cursor's
                 ; address.
  pop bc         ; BC is the target
                 ; address.
  ld h,b
  ld l,c
  or a
  sbc hl,de      ; HL is the gap from
                 ; cursor to target.
  jp c,erBack    ; Backward is refused.
  ld b,h
  ld c,l         ; BC is the gap.
  pop hl
  jr gap         ; Zeros to the target,
                 ; then the line's end.

; doDs handles DS count and DS
; count,fill. Without a fill the bytes
; are a gap, which is zeros in the file
; and no statement. With one they
; are emitted.

doDs:
  call waitData  ; The waiting labels
                 ; are data.
  call exprCon
  ld a,b         ; A driver's sizes
                 ; cannot depend on its
                 ; page.
  call absQ      ; A kind is refused in
                 ; a driver.
  ld b,d
  ld c,e         ; BC is the count.
  call skipB
  cp ','         ; A comma means there
                 ; is a fill byte.
  jr nz,gap      ; No comma: a gap, with
                 ; no statement.
  inc hl         ; HL moves to the next
                 ; item.
  push bc
  call exprCon
  ld a,b
  call absQ      ; A kind is refused in
                 ; a driver.
  ld a,e         ; DS takes the low byte
                 ; of the fill.
  pop bc         ; BC is the count.
  jr fillD       ; Emit BC copies of the
                 ; low byte.

; gap reserves BC bytes of zeros.

gap:
  call hxGap
  xor a          ; Zero is the gap's
                 ; byte.
  jr fill

; fillD emits BC copies of A.

fillD:

; fill emits BC bytes of A at the
; cursor, then ends the statement. A run
; that would pass the room left goes to
; the window's hook. Takes HL at
; the source.

fill:
  ld (FILLB),a
  ld (SRCP),hl   ; HL is needed for
                 ; pointers here.
  ld a,b
  or c
  jr z,.done     ; A zero count is legal
                 ; and does nothing.
  ld hl,(PTR)    ; The new cursor,
                 ; unless memory wraps.
  add hl,bc
  jp c,fullFil   ; Past the top of
                 ; memory.
  ex de,hl

; Two pages stay free below the heap.

  ld hl,(HEAPLO)
  dec h
  dec h          ; Room for one line's
                 ; output must remain.
  or a
  sbc hl,de
  jp c,fullFil   ; It would reach the
                 ; heap.
  ld hl,(PTR)
  ld (PTR),de    ; The cursor moves past
                 ; all of it.
  ld a,(FILLB)   ; The fill byte.
  ld (hl),a      ; The first byte seeds
                 ; the fill.
  dec bc         ; LDIR copies it along
                 ; the other BC-1.
  ld a,b
  or c
  jr z,.done     ; A one-byte fill is
                 ; finished.
  ld d,h
  ld e,l
  inc de         ; DE one past HL.
  ldir           ; The ripple copy.

.done:
  ld hl,(SRCP)   ; Back to the source.
  jp stmtEnd

; doAlign pads with zeros up to the next
; multiple of the boundary. A boundary
; must be positive and a driver's must
; be absolute.

doAlign:
  call exprCon
  ld a,c
  or a
  jp nz,erRng    ; A negative boundary
                 ; is refused.
  ld a,d
  or e
  jp z,erRng     ; So is zero.
  ld a,b
  call absQ      ; A kind is refused in
                 ; a driver.
  push hl
  push de
  call here      ; The cursor's address,
                 ; in DE.
  pop bc         ; BC is the boundary.
  push bc
  call modu16    ; HL becomes the cursor
                 ; modulo the boundary.
  pop bc         ; BC is the boundary
                 ; again.
  ld a,h
  or l
  jr z,.none     ; Already on a
                 ; boundary: no padding
                 ; at all.
  ex de,hl       ; The padding is the
                 ; boundary less
                 ; remainder.
  ld h,b
  ld l,c
  or a
  sbc hl,de      ; Boundary less
                 ; remainder.
  ld b,h
  ld c,l         ; BC is the padding.

.none:
  ld a,h         ; Zero here only when
                 ; no padding is needed.
  or l
  pop hl         ; HL returns to the
                 ; source text.
  jp z,stmtEnd   ; No padding: nothing
                 ; is emitted.
  xor a          ; The padding is
                 ; zeros, and is
                 ; emitted.
  call hxGap     ; HEX reserves this
                 ; implicit padding.
  jp fillD

; modu16 sets HL to DE modulo BC, both
; unsigned, by restoring division.
; Sixteen rounds shift DE's bits into
; HL. Changes A and DE; keeps BC.

modu16:
  ld a,16
  ld hl,0        ; The remainder starts
                 ; empty.

.loop:
  ex de,hl       ; Next dividend bit
                 ; moves into the
                 ; remainder.
  add hl,hl
  ex de,hl       ; The bit goes out
                 ; through carry.
  adc hl,hl      ; Into the remainder.
  jr c,.sub      ; A remainder past 16
                 ; bits must exceed BC.
  or a
  sbc hl,bc      ; Try subtracting the
                 ; divisor.
  jr nc,.next
  add hl,bc      ; It did not fit: the
                 ; divisor goes back.
  jr .next       ; The next round.

.sub:
  or a
  sbc hl,bc      ; Subtract: the bit
                 ; past 16 said it fits.

.next:
  dec a
  jr nz,.loop    ; Sixteen rounds of the
                 ; division.
  ret

; absQ takes a value's kind in A. A
; driver build refuses anything but
; absolute; other builds accept every
; kind. Changes A.

absQ:
  or a
  ret z          ; Absolute passes
                 ; always.
  ld a,(DRVMODE)
  or a
  ret z          ; Not a driver: any
                 ; kind passes.
  jp erRel       ; Refused in a driver.

; doDb emits a list of bytes and
; strings. A forward value leaves a zero
; and a pending reference; a known one
; gives its low byte. $ moves item
; by item.

doDb:
  call waitData  ; The waiting labels
                 ; are data.

.item:
  call roomQ     ; A long line needs
                 ; room item by item.
  call skipB     ; Each item starts
                 ; here.
  cp '"'         ; A double quote starts
                 ; a string item.
  jr nz,.value
  xor a          ; Mode 0 is a plain
                 ; string with no
                 ; ending.
  call string    ; string emits and
                 ; leaves HL after the
                 ; quote.
  jr .more

.value:
  call expr      ; A value item.
  push hl        ; HL is kept while the
                 ; field is made.
  bit 7,b        ; Bit 7 of the kind: a
                 ; forward reference.
  jr nz,.fwd
  ld a,e
  ld de,(PTR)    ; The cursor, for the
                 ; byte.
  ld (de),a      ; Its low byte goes
                 ; out, whatever the
                 ; range.
  inc b          ; Only a non-absolute
                 ; value can need a
                 ; mark.
  dec b          ; Z if absolute.
  ld a,FK_TRNC
  call nz,markF
  ld de,(PTR)
  inc de
  ld (PTR),de    ; The cursor passes the
                 ; byte.
  jr .next

.fwd:
  ld de,(PTR)    ; The field waits for
                 ; the symbol with a
                 ; zero.
  xor a
  ld (de),a      ; Zero until the symbol
                 ; is defined.
  ld a,FK_TRNC
  call pendData
  ld hl,(PTR)
  inc hl
  ld (PTR),hl    ; The cursor passes the
                 ; byte.

.next:
  pop hl         ; The source pointer
                 ; again.

.more:
  call skipB     ; The next byte after
                 ; the item.
  cp ','         ; A comma means another
                 ; item must follow.
  jp nz,stmtEnd  ; No comma: the
                 ; statement ends.
  inc hl
  jr .item

; doDw emits a list of words,
; little-endian. No strings; a forward
; value leaves two zero bytes and a
; pending reference.

doDw:
  call waitData  ; The waiting labels
                 ; are data.
  call roomQ     ; A long line needs
                 ; room item by item.
  call expr      ; Each value of the
                 ; list in turn.
  push hl
  bit 7,b        ; Bit 7 of the kind: a
                 ; forward reference.
  jr nz,.fwd
  ld hl,(PTR)
  ld (hl),e      ; Words are
                 ; little-endian in the
                 ; image.
  inc hl
  ld (hl),d      ; Then high byte.
  inc hl
  ld de,(PTR)    ; The field's start,
                 ; for a driver's mark.
  ld (PTR),hl    ; The cursor moves past
                 ; both.
  inc b          ; Only a non-absolute
                 ; value can need a
                 ; mark.
  dec b          ; Z if absolute.
  ld a,FK_WORD
  call nz,markF
  jr .next

.fwd:
  ld hl,(PTR)    ; The field waits for
                 ; the symbol with
                 ; zeros.
  xor a
  ld (hl),a      ; Placeholders, both
                 ; bytes.
  inc hl
  ld (hl),a
  inc hl
  ld de,(PTR)
  ld (PTR),hl    ; The cursor moves past
                 ; both.
  ld a,FK_WORD
  call pendData

.next:
  pop hl
  call skipB     ; What follows this
                 ; value?
  cp ','
  jp nz,stmtEnd  ; No comma: the
                 ; statement ends.
  inc hl
  jr doDw        ; The comma is passed:
                 ; the next word
                 ; follows.

; pendData queues a pending reference
; for a data item. Takes A the field's
; kind if plain, DE the field, B the
; value's kind, and FSYM, FADD and FCOL
; from expr.

pendData:
  ld c,a         ; In a driver the
                 ; addend must be
                 ; absolute.
  ld a,b
  and 3          ; Bits 0 and 1 of the
                 ; kind.
  push bc
  call absQ      ; absQ uses A; the kind
                 ; is kept.
  pop bc
  ld a,b

; LOW(F) or HIGH(F) replaces the
; plain kind.

  and VK_LOW+VK_HI
  jr z,.plain
  ld c,FK_LOW
  and VK_LOW     ; LOW has its bit set.
  jr nz,.plain
  ld c,FK_HIGH

.plain:
  ld a,c
  ld hl,(FSYM)   ; The symbol the field
                 ; waits on.
  ld bc,(FADD)   ; Addend into C and
                 ; column into B
                 ; together.
  jp pendH       ; Queues the reference.

; doCstr, doPstr and doIstr handle one
; string on a statement, each with its
; own ending mode for string: 1 a zero,
; 2 a leading count, 3 bit 7 set on
; the last byte.

doCstr:
  call waitData  ; The waiting labels
                 ; are data.
  ld a,1         ; Mode 1 for string.
  jr alone

; doPstr is PSTR, with a count before
; the text.

doPstr:
  call waitData  ; The waiting labels
                 ; are data.
  ld a,2         ; Mode 2 for string.
  jr alone

; doIstr is ISTR, with bit 7 on the
; last byte.

doIstr:
  call waitData  ; The waiting labels
                 ; are data.
  ld a,3         ; Mode 3 for string.

; alone requires the one quoted string,
; A its mode, and ends the statement.

alone:
  ld b,a         ; B is the mode over
                 ; skipB.
  call skipB     ; The quote must come
                 ; first.
  cp '"'         ; A string form without
                 ; a string is an error.
  jp nz,erStr
  ld a,b
  call string    ; The string's bytes go
                 ; out.
  jp stmtEnd     ; The statement ends
                 ; here.

; waitAdd makes the global label whose
; record is HL wait for its class. A
; private label is not in the file. HL
; and the other registers are kept.

waitAdd:
  push af
  push bc
  push de
  ld b,h         ; BC is the record.
  ld c,l
  ld a,(PRIVF)
  or a
  jr nz,.keep    ; Private: no class.
  ld a,(WAITC)
  cp WAIT_MAX
  jr nc,.keep    ; A full run: the rest
                 ; read as code.
  add a,a        ; Two bytes an entry.
  ld e,a
  ld d,0
  ld hl,WAITN
  add hl,de      ; HL at the new entry.
  ld (hl),c
  inc hl
  ld (hl),b
  ld hl,WAITC
  inc (hl)       ; One more label waits.

.keep:
  ld h,b         ; HL is the record.
  ld l,c
  pop de
  pop bc
  pop af
  ret

; waitCode ends every wait: the labels
; before an instruction are code. A is
; kept.

waitCode:
  push af
  xor a
  ld (WAITC),a
  pop af
  ret

; waitData marks the labels waiting for
; their class as data, and ends the
; wait. Every register is kept.

waitData:
  push af
  push bc
  push de
  push hl
  ld a,(WAITC)
  or a
  jr z,.done
  ld b,a         ; B counts the entries.
  ld hl,WAITN

.loop:
  ld e,(hl)      ; DE is the record.
  inc hl
  ld d,(hl)
  inc hl
  push hl        ; The next entry waits.
  ex de,hl       ; HL is the record.
  ld de,RFLAG
  add hl,de      ; HL at its flags.
  set 0,(hl)     ; FLDATA: data.
  pop hl         ; The next entry.
  djnz .loop
  xor a
  ld (WAITC),a

.done:
  pop hl
  pop de
  pop bc
  pop af
  ret
