; The directives: ORG, DS, ALIGN, DB, DW
; and strings, plus END. Each handler is
; entered from OPERATE with HL at its
; operands and ends at STMTEND.

; Handlers by directive number; 0
; is EQU.

DIRTAB:   DW    DOBAD
  DW DOORG
  DW DODB
  DW DODW        ; 3, DW.
  DW DODS        ; 4, DS.
  DW DOALIGN     ; 5, ALIGN.
  DW DOCSTR      ; 6, CSTR.
  DW DOPSTR      ; 7, PSTR.
  DW DOISTR      ; 8, ISTR.
  DW DOINCB      ; 9, INCBIN.
  DW STMTEND     ; 10, END: no output.

; DOBAD: EQU with no name before it
; reaches the directive table.

DOBAD:
  jp ERUNK

; DOINCB reports the unsupported
; directive error for INCBIN.

DOINCB:
  jp ERDIR

; DOORG sets the cursor. Before any byte
; exists it only moves the base address,
; so several ORGs may precede the code.
; After bytes exist it may only go
; forward, and the gap fills with zeros
; in the output.

DOORG:
  call EXPRCON
  ld a,b         ; A driver cannot move
                 ; by a relocatable.
  call ABSQ      ; Kinds must be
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
  jp STMTEND

.later:
  push de
  call HERE      ; DE is the cursor's
                 ; address.
  pop bc         ; BC is the target
                 ; address.
  ld h,b
  ld l,c
  or a
  sbc hl,de      ; HL is the gap from
                 ; cursor to target.
  jp c,ERBACK    ; Backward is refused.
  ld b,h
  ld c,l         ; BC is the gap.
  pop hl
  jr GAP         ; Zeros to the target,
                 ; then the line's end.

; DODS handles DS count and DS
; count,fill. Without a fill the bytes
; are a gap, which is zeros in the file
; and no statement. With one they
; are emitted.

DODS:
  call EXPRCON
  ld a,b         ; A driver's sizes
                 ; cannot depend on its
                 ; page.
  call ABSQ      ; A kind is refused in
                 ; a driver.
  ld b,d
  ld c,e         ; BC is the count.
  call SKIPB
  cp ','         ; A comma means there
                 ; is a fill byte.
  jr nz,GAP      ; No comma: a gap, with
                 ; no statement.
  inc hl         ; HL moves to the next
                 ; item.
  push bc
  call EXPRCON
  ld a,b
  call ABSQ      ; A kind is refused in
                 ; a driver.
  ld a,e         ; DS takes the low byte
                 ; of the fill.
  pop bc         ; BC is the count.
  jr FILLD       ; Emit BC copies of the
                 ; low byte.

; GAP reserves BC bytes of zeros, with
; no statement, then ends the statement.
; The break it leaves in the addresses
; starts a new region after it.

GAP:
  call HXGAP
  ld a,$FF       ; No kind can follow
                 ; this one.
  ld (DBGKIND),a
  xor a          ; Zero is the gap's
                 ; byte.

; Bytes after the gap on the same line
; start a statement of their own.

  ld (DBGDONE),a
  jr FILL

; FILLD emits BC copies of A and records
; them as data in the debug stream.

FILLD:
  push af        ; The byte waits for
                 ; the region's entry.
  ld a,b         ; Nothing to record for
                 ; no bytes.
  or c
  ld a,1         ; Kind 1: bytes.
  call nz,DBGITEM
  pop af

; FILL emits BC bytes of A at the
; cursor, then ends the statement. A run
; that would pass the room left goes to
; the window's hook. Takes HL at
; the source.

FILL:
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
  jp c,FULLFIL   ; Past the top of
                 ; memory.
  ex de,hl

; Two pages stay free below the heap.

  ld hl,(HEAPLO)
  dec h
  dec h          ; Room for one line's
                 ; output must remain.
  or a
  sbc hl,de
  jp c,FULLFIL   ; It would reach the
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
  jp STMTEND

; DOALIGN pads with zeros up to the next
; multiple of the boundary. A boundary
; must be positive and a driver's must
; be absolute.

DOALIGN:
  call EXPRCON
  ld a,c
  or a
  jp nz,ERRNG    ; A negative boundary
                 ; is refused.
  ld a,d
  or e
  jp z,ERRNG     ; So is zero.
  ld a,b
  call ABSQ      ; A kind is refused in
                 ; a driver.
  push hl
  push de
  call HERE      ; The cursor's address,
                 ; in DE.
  pop bc         ; BC is the boundary.
  push bc
  call MODU16    ; HL becomes the cursor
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
  jp z,STMTEND   ; No padding: nothing
                 ; is emitted.
  xor a          ; The padding is
                 ; zeros, and is
                 ; emitted.
  call HXGAP     ; HEX reserves this
                 ; implicit padding.
  jp FILLD

; MODU16 sets HL to DE modulo BC, both
; unsigned, by restoring division.
; Sixteen rounds shift DE's bits into
; HL. Changes A and DE; keeps BC.

MODU16:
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

; ABSQ takes a value's kind in A. A
; driver build refuses anything but
; absolute; other builds accept every
; kind. Changes A.

ABSQ:
  or a
  ret z          ; Absolute passes
                 ; always.
  ld a,(DRVMODE)
  or a
  ret z          ; Not a driver: any
                 ; kind passes.
  jp ERREL       ; Refused in a driver.

; DODB emits a list of bytes and
; strings. A forward value leaves a zero
; and a pending reference; a known one
; gives its low byte. $ moves item
; by item.

DODB:

.item:
  call ROOMQ     ; A long line needs
                 ; room item by item.
  call SKIPB     ; Each item starts
                 ; here.
  cp '"'         ; A double quote starts
                 ; a string item.
  jr nz,.value
  xor a          ; Mode 0 is a plain
                 ; string with no
                 ; ending.
  call STRING    ; STRING emits and
                 ; leaves HL after the
                 ; quote.
  jr .more

.value:
  call EXPR      ; A value item.
  ld a,1         ; Kind 1 for the debug
                 ; file: bytes.
  call DBGITEM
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
  call nz,MARKF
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
  call PENDDATA
  ld hl,(PTR)
  inc hl
  ld (PTR),hl    ; The cursor passes the
                 ; byte.

.next:
  pop hl         ; The source pointer
                 ; again.

.more:
  call SKIPB     ; The next byte after
                 ; the item.
  cp ','         ; A comma means another
                 ; item must follow.
  jp nz,STMTEND  ; No comma: the
                 ; statement ends.
  inc hl
  jr .item

; DODW emits a list of words,
; little-endian. No strings; a forward
; value leaves two zero bytes and a
; pending reference.

DODW:
  call ROOMQ     ; A long line needs
                 ; room item by item.
  call EXPR      ; Each value of the
                 ; list in turn.
  ld a,2         ; Kind 2 for the debug
                 ; file: words.
  call DBGITEM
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
  call nz,MARKF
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
  call PENDDATA

.next:
  pop hl
  call SKIPB     ; What follows this
                 ; value?
  cp ','
  jp nz,STMTEND  ; No comma: the
                 ; statement ends.
  inc hl
  jr DODW        ; The comma is passed:
                 ; the next word
                 ; follows.

; PENDDATA queues a pending reference
; for a data item. Takes A the field's
; kind if plain, DE the field, B the
; value's kind, and FSYM, FADD and FCOL
; from EXPR.

PENDDATA:
  ld c,a         ; In a driver the
                 ; addend must be
                 ; absolute.
  ld a,b
  and 3          ; Bits 0 and 1 of the
                 ; kind.
  push bc
  call ABSQ      ; ABSQ uses A; the kind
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
  jp PENDH       ; Queues the reference.

; DOCSTR, DOPSTR and DOISTR handle one
; string on a statement, each with its
; own ending mode for STRING: 1 a zero,
; 2 a leading count, 3 bit 7 set on
; the last byte.

DOCSTR:
  ld a,1         ; Mode 1 for STRING.
  jr ALONE

; DOPSTR is PSTR, with a count before
; the text.

DOPSTR:
  ld a,2         ; Mode 2 for STRING.
  jr ALONE

; DOISTR is ISTR, with bit 7 on the
; last byte.

DOISTR:
  ld a,3         ; Mode 3 for STRING.

; ALONE requires the one quoted string,
; A its mode, and ends the statement.

ALONE:
  ld b,a         ; B is the mode over
                 ; SKIPB.
  call SKIPB     ; The quote must come
                 ; first.
  cp '"'         ; A string form without
                 ; a string is an error.
  jp nz,ERSTR
  ld a,b
  call STRING    ; The string's bytes go
                 ; out.
  jp STMTEND     ; The statement ends
                 ; here.
