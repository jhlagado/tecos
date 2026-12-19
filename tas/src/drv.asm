; A .SVC. Each byte to relocate is
; listed as it is settled, whenever that
; is. At the end the list is sorted by
; address, duplicates are skipped, each
; marked byte has 1 taken off for page
; 0, and the gaps between marked bytes
; are written after the image.

; markF applies the relocation rules to
; one field. Takes A the field's kind, B
; its value's kind, DE the field in
; memory. Outside a driver it does
; nothing. In one it lists a byte to
; relocate, or rejects the value.

markF:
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
  jp nz,erRel    ; Rule 3: no page
                 ; offset can correct
                 ; it.
  inc de         ; The field's high byte
                 ; is the marked one.

.mark:
  ld bc,4        ; A node: the next node
                 ; and the byte's
                 ; address.
  call alloc     ; The heap holds the
                 ; nodes.
  ex de,hl       ; DE: node, HL: marked
                 ; byte's address.
  ld c,l
  ld b,h         ; BC: address, kept by
                 ; linkHead.
  ld hl,MARKS
  call linkHead  ; The list's head moves
                 ; to this node.
  inc hl
  inc hl         ; Then the address of
                 ; the marked byte.
  ld (hl),c
  inc hl
  ld (hl),b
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

; lookSym finds the name at HL, for the
; driver's labels. Returns DE its value
; less 0100h, an offset from the header.
; Carry if it is not defined.

lookSym:
  xor a          ; Not a private name:
  call getNmA    ; the name at HL, as
                 ; for a statement.
  call lookup    ; lookup makes it if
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

; drvFin turns the image into a driver.
; Fills in the header from INIT, REMOVE
; and DEPS, sorts the mark list, takes 1
; from each marked byte, and leaves the
; gap list after the file, with PTR at
; its end.

drvFin:
  ld hl,(DELTA)  ; A driver is assembled
                 ; at 0100h.
  ld de,IMGD100
  or a
  sbc hl,de      ; DELTA must be its
                 ; value for 0100h.
  jp nz,erBase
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
  jr c,.erRel    ; Too short to be a
                 ; driver.
  ld hl,TXTREM
  call lookSym   ; Offset, in DE.
  jp c,erNeed    ; Both labels are
                 ; required.

; Offset 4: REMOVE from the
; header's start.

  ld (IMAGE+4),de
  ld hl,TxtInit
  call lookSym
  jp c,erNeed

; Offset 15: INIT likewise.

  ld (IMAGE+15),de
  ld hl,TxtDeps
  call lookSym
  jr c,.nodep    ; No DEPS label: no
                 ; dependencies.
  ld hl,(DRVN)
  or a
  sbc hl,de
  jr c,.erRel    ; DEPS must lie inside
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
  jr nc,.erRel   ; No carry: less than
                 ; an entry remained.
  inc c          ; C counts the entries.
  jr .dep

.erRel:
  jp erRel

.deps:
  ld a,c

; Offset 2: the count of them.

  ld (IMAGE+2),a

.nodep:
  ld hl,(DRVN)   ; The image's length,
                 ; with DEPS removed.

; Offset 6: header and image.

  ld (IMAGE+6),hl
  ld de,IMAGE
  add hl,de      ; Exclusive end of the
  ld (DRVN),hl   ; image in memory.
  ld hl,(MARKS)  ; Sort marks by byte
  ld a,2         ; address, using SBINS
  call reSort    ; on the idle WBUF.
  ld de,(PTR)    ; Append gaps here.
  ld bc,IMAGE+DHLEN-1

; BC holds the previous address. The
; first gap starts at the header's end.

.mark:
  push hl        ; Check before the
  ld hl,(HEAPLO)    ; first gap and after
                    ; each one.
  dec h          ; One page covers the
  or a           ; longest possible gap
  sbc hl,de      ; in the TPA.
  pop hl
  jp c,erFull
  ld a,h
  or l
  jr z,.fin
  push hl        ; Keep the node until
  inc hl         ; its gap is written.
  inc hl
  call nextHL    ; HL is the address.
  push de
  ld de,IMAGE+DHLEN
  or a
  sbc hl,de
  jr c,.erRel    ; Header bytes are
                 ; never relocated.
  add hl,de
  ld de,(DRVN)
  or a
  sbc hl,de
  jr nc,.erRel   ; Dependencies are
                 ; never relocated.
  add hl,de
  pop de         ; Output cursor.
  push hl
  or a
  sbc hl,bc      ; Gap from the last.
  pop bc         ; Address for next gap.
  jr z,.next     ; Skip duplicates.
  ld a,(bc)
  dec a          ; From page 1 to 0.
  ld (bc),a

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
  inc hl         ; Subtract 255 by
  dec h          ; adding 1 less 256.
  jr .big

.small:
  ld (de),a
  inc de         ; A gap below 255 ends
                 ; the entry.

.next:
  pop hl
  call nextHL
  jr .mark

.fin:
  ld hl,(PTR)
  ld (PTR),de    ; New end of file.
  ex de,hl
  or a
  sbc hl,de      ; Gap list length.

; Offset 10: the gaps' length.

  ld (IMAGE+10),hl
  ret

TXTREM:   DB    "REMOVE",0

TxtInit:
  DB "INIT",0

TxtDeps:
  DB "DEPS",0
