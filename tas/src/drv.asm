; A .SVC. Each byte to relocate is
; listed as it is settled, whenever that
; is, and at the end the list becomes a
; bitmap, so that order and duplicates
; cannot matter. A marked byte has 1
; taken off, which makes the image for
; page 0, and the gaps between marked
; bytes are written after the image.

; MARKF applies the relocation rules to
; one field. Takes A the field's kind, B
; its value's kind, DE the field in
; memory. Outside a driver it does
; nothing. In one it lists a byte to
; relocate, or refuses the value.

MARKF:
  ld c,a         ; C holds the field
                 ; kind.
  ld a,(DRVMODE)
  or a
  ret z
  ld a,c         ; The field kind again.
  ld hl,MARKT-1  ; MARKT is indexed from
                 ; field kind 1.
  add a,l        ; Add it to the table's
                 ; address.
  ld l,a
  jr nc,.nc
  inc h

.nc:
  ld a,(hl)      ; Two bits for each
                 ; kind of value.
  inc b          ; Shift them down by
                 ; the value's kind.

.shift:
  dec b
  jr z,.got      ; B counted down: the
                 ; rule is in the low
                 ; bits.
  rrca
  rrca
  jr .shift

.got:
  and 3          ; The rule, 0 to 3, for
                 ; this kind of value.
  ret z          ; Rule 0: no mark.
  dec a          ; Rule 1 marks the
                 ; field itself.
  jr z,.mark
  dec a          ; Rule 2 marks the byte
                 ; after it.
  jp nz,ERREL    ; Rule 3: no page
                 ; offset can correct
                 ; it.
  inc de         ; The field's high byte
                 ; is the marked one.

.mark:
  ld bc,4        ; A node: the next node
                 ; and the byte's
                 ; address.
  call ALLOC     ; The heap holds the
                 ; nodes.
  ld bc,(MARKS)  ; The node links to the
                 ; old head.
  ld (hl),c
  inc hl
  ld (hl),b
  inc hl         ; Then the address of
                 ; the marked byte.
  ld (hl),e
  inc hl
  ld (hl),d
  dec hl         ; HL back at the node's
                 ; start.
  dec hl
  dec hl
  ld (MARKS),hl  ; The list's head moves
                 ; to this node.
  ret

; Per field: kind 0 in the low two bits.

MARKT:    DB    $DC
  DB $D8         ; A word: its high byte
                 ; for a label.
  DB $F3         ; Relative: the target
                 ; must be a label.
  DB $FC         ; A displacement must
                 ; be absolute.
  DB $D0         ; DB's low byte stands;
                 ; a high byte is
                 ; marked.
  DB $F0         ; LOW of a label
                 ; stands; of a high
                 ; byte, no.
  DB $F4         ; HIGH of a label is
                 ; marked.

; LOOKSYM finds the name at HL, for the
; driver's labels. Returns DE its value
; less 0100h, an offset from the header.
; Carry if it is not defined.

LOOKSYM:
  xor a
  ld (PRIVF),a   ; Not a private name.
  call GETNAME   ; The name at HL, as
                 ; for a statement.
  call LOOKUP    ; LOOKUP makes it if
                 ; absent, then
                 ; undefined.
  bit 7,a        ; Bit 7 of the flags:
                 ; defined.
  scf
  ret z
  inc hl         ; HL moves to the
                 ; value.
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec d          ; Less 0100h: only the
                 ; high byte changes.
  or a           ; No carry: defined.
  ret

; DRVFIN turns the image into a driver.
; Fills in the header from INIT, REMOVE
; and DEPS, builds the bitmap under the
; heap, takes 1 from each marked byte,
; and leaves the gap list after the
; file, with PTR at its end.

DRVFIN:
  ld hl,(DELTA)  ; A driver is assembled
                 ; at 0100h.
  ld de,IMGD100
  or a
  sbc hl,de      ; DELTA must be its
                 ; value for 0100h.
  jp nz,ERBASE
  ld hl,(PTR)
  ld de,IMAGE    ; IMAGE: nothing has
                 ; slid in a driver.
  or a
  sbc hl,de
  ld (DRVN),hl   ; Everything so far is
                 ; the image, until
                 ; DEPS.
  ld de,DHLEN    ; It must at least hold
                 ; a header.
  or a
  sbc hl,de
  jp c,ERREL     ; Too short to be a
                 ; driver.
  ld hl,TXTREM
  call LOOKSYM   ; Offset, in DE.
  jp c,ERNEED    ; Both labels are
                 ; required.

; Offset 4: REMOVE from the
; header's start.

  ld (IMAGE+4),de
  ld hl,TXTINIT
  call LOOKSYM
  jp c,ERNEED

; Offset 15: INIT likewise.

  ld (IMAGE+15),de
  ld hl,TXTDEPS
  call LOOKSYM
  jr c,.nodep    ; No DEPS label: no
                 ; dependencies.
  ld hl,(DRVN)
  or a
  sbc hl,de
  jp c,ERREL     ; DEPS must lie inside
                 ; what was assembled.
  ld (DRVN),de   ; The image ends at
                 ; DEPS.
  ld c,0         ; What follows must be
                 ; whole 9-byte entries.

; Negative nine, to step by adding.

  ld de,0-DEPLEN

.dep:
  ld a,h         ; HL counts what
                 ; remains, to zero
                 ; exactly.
  or l
  jr z,.deps
  add hl,de      ; Carry: a whole entry
                 ; was there.
  jp nc,ERREL    ; No carry: less than
                 ; an entry remained.
  inc c          ; C counts the entries.
  jr .dep

.deps:
  ld a,c

; Offset 2: the count of them.

  ld (IMAGE+2),a

.nodep:
  ld hl,(DRVN)   ; The image's length,
                 ; with DEPS removed.

; Offset 6: header and image.

  ld (IMAGE+6),hl
  ld de,8        ; A byte of bitmap for
                 ; each eight of image.
  add hl,de      ; HL+8 over 8 is a safe
                 ; size.
  srl h
  rr l
  srl h
  rr l
  srl h          ; Three shifts divide
                 ; by eight.
  rr l
  push hl        ; The size, kept for
                 ; clearing below.
  ld b,h
  ld c,l         ; BC bytes more from
                 ; the heap.
  call ALLOC     ; The bitmap sits under
                 ; the heap.

; Gaps grow up from the file towards it.

  ld (BITMAP),hl
  pop bc         ; BC is the size.
  ld d,h
  ld e,l
  inc de         ; DE one ahead of HL
                 ; for a ripple clear.
  ld (hl),0      ; The first byte seeds
                 ; the clear.
  dec bc
  ld a,b
  or c           ; One byte long:
                 ; nothing to ripple.
  jr z,.walk
  ldir           ; Zero through the map.

.walk:
  ld hl,(MARKS)  ; The newest mark
                 ; first; order is no
                 ; matter.

.mark:
  ld a,h         ; For each listed byte,
                 ; set its bit.
  or l           ; A zero link ends the
                 ; list.
  jr z,.gaps
  ld e,(hl)
  inc hl
  ld d,(hl)      ; The next node, kept
                 ; on the stack.
  inc hl
  push de        ; The list's next node.
  ld e,(hl)
  inc hl         ; The byte's memory
                 ; address.
  ld d,(hl)
  ld hl,IMGNEG   ; The byte's offset in
                 ; the image.
  add hl,de      ; HL is the offset.
  push hl
  ld de,DHLEN    ; None may fall in the
                 ; header.
  or a
  sbc hl,de
  jp c,ERREL     ; Header bytes are
                 ; never relocated.
  pop hl
  push hl
  ld de,(DRVN)   ; Nor past the image,
                 ; in the dependencies.
  or a
  sbc hl,de
  jp nc,ERREL    ; Dependencies are
                 ; never relocated.
  pop hl
  ld a,l         ; The bit's number
                 ; within its byte.
  and 7
  ld b,a
  srl h          ; Eight offsets a byte:
                 ; shift by three.
  rr l
  srl h
  rr l
  srl h
  rr l           ; HL is the bitmap
                 ; byte's offset.

; The bitmap's byte.

  ld de,(BITMAP)
  add hl,de
  inc b
  ld a,$80       ; The bit to set,
                 ; rotated from bit 7.

.bit:
  rlca           ; One rotation per bit
                 ; number, plus one.
  djnz .bit
  or (hl)        ; A duplicate just sets
                 ; the same bit.
  ld (hl),a
  pop hl         ; Back to the next
                 ; node.
  jr .mark

.gaps:
  ld hl,(PTR)    ; The gaps go straight
                 ; after the file.
  ld (OUTP),hl   ; OUTP walks the gap
                 ; list as it is built.
  ld hl,DHLEN-1  ; Offset 24 is the
                 ; header's last byte.

; The first gap counts from it.

  ld (DRVLAST),hl
  ld hl,DHLEN    ; Scan from the image's
                 ; first byte.

.scan:
  ld de,(DRVN)   ; Scan each byte of the
                 ; image for its bit.
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,.fin     ; Past the end: all
                 ; scanned.
  push hl
  ld a,l         ; The bit's number
                 ; within its byte.
  and 7
  ld b,a         ; B is the bit's place
                 ; in its byte.
  srl h          ; Eight offsets a byte,
                 ; as before.
  rr l
  srl h
  rr l
  srl h
  rr l           ; HL is the bitmap
                 ; byte's offset.

; HL becomes that byte in the bitmap.

  ld de,(BITMAP)
  add hl,de
  inc b
  ld a,(hl)

.tst:
  rrca           ; The last RRCA leaves
                 ; the bit in carry.
  djnz .tst
  pop hl         ; HL back at the
                 ; offset.
  jr nc,.nextb   ; No carry: not marked,
                 ; next byte.
  push hl
  ld de,IMAGE
  add hl,de      ; HL at the marked byte
                 ; in the image.
  dec (hl)       ; 1 less: assembled at
                 ; 0100h, for page 0.
  pop hl         ; HL is the offset
                 ; again.

; The gap from the last marked byte.

  ld de,(DRVLAST)

; This byte is the new last.

  ld (DRVLAST),hl
  push hl
  or a
  sbc hl,de
  ld de,(OUTP)

.big:
  ld a,h         ; Each 255 of a gap is
                 ; a byte of 255.
  or a
  jr nz,.bump    ; Above 255 by the high
                 ; byte.
  ld a,l
  cp 255
  jr c,.small    ; Below 255: the plain
                 ; case.

.bump:
  ld a,255
  ld (de),a
  inc de
  ld bc,0-255
  add hl,bc      ; 255 is subtracted and
                 ; the loop tries again.
  jr .big

.small:
  ld (de),a
  inc de         ; A gap below 255 ends
                 ; the entry.
  ld (OUTP),de   ; The list pointer
                 ; moves.

; The gaps must not meet the bitmap.

  ld hl,(BITMAP)
  dec h
  or a
  sbc hl,de
  jp c,ERFULL
  pop hl         ; The offset again.

.nextb:
  inc hl         ; On to the next image
                 ; byte.
  jr .scan

.fin:
  ld hl,(OUTP)
  ld de,(PTR)    ; The list began at the
                 ; file's end.
  or a
  sbc hl,de

; Offset 10: the gaps' length.

  ld (IMAGE+10),hl
  ld hl,(OUTP)
  ld (PTR),hl    ; The file now ends
                 ; after the gaps.
  ret
TXTREM:   DB    "REMOVE",0

TXTINIT:
  DB "INIT",0

TXTDEPS:
  DB "DEPS",0
