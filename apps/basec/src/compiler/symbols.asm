; The symbol arena: a sorted array of
; eight-byte records from SBase to Send,
; which may grow up to SLimit. A record
; is a four-byte key and a four-byte
; payload:
;   +0 the name's first character
;   +1 its second, or zero
;   +2 the kind: 0 f32, 1 integer,
;      2 string
;   +3 the namespace: 0 scalar, 1 array,
;      4 function, 5 INPUT statement
;   +4 DW the cell's address
;   +6 DW an auxiliary word
; Records are in ascending order of
; their keys, compared byte by byte from
; +0, so a binary search finds one with
; no index. A key never changes once
; stored. An insertion moves the records
; above it, so a record's address holds
; only until the next insertion.

; The routines take a caller's record,
; the packet, by its address in HL, and
; first copy it to Srec, so the packet
; may lie anywhere, even in the arena.
; Results come in A and the carry:
;   A=0, carry clear: found, HL at it
;   A=1: absent (see each routine)
;   A=2, carry set: the arena is full
;   A=3, carry set: invalid bounds
; Slo, Shi, Smid and Srec are private
; scratch, so nothing here is
; reentrant. IX, IY and the alternate
; registers survive every routine.

; Set up an empty arena from HL to the
; exclusive limit DE. Any records in it
; are dropped, not cleared. Refuse a
; base in page zero or above the limit
; with A=3 and carry set, leaving the
; old bounds. Otherwise return A=0 and
; carry clear. Only AF changes.

sInit:
  ld a,h
  or a           ; in page zero?
  jr z,siBad
  push hl        ; the base
  or a
  sbc hl,de      ; base against limit
  pop hl
  jr c,siOk      ; below it
  jr nz,siBad    ; above it

siOk:
  ld (SBase),hl
  ld (Send),hl   ; no records yet
  ld (SLimit),de
  xor a          ; A=0, carry clear
  ret

siBad:
  ld a,3         ; invalid bounds
  scf
  ret

; Find the record whose key matches the
; packet at HL. Return A=0 and carry
; clear with HL at it, or A=1 and carry
; set with HL where it would be
; inserted, or A=3 and carry set for
; invalid bounds. The arena does not
; change. AF, BC, DE and HL change.

sLookup:
  call sCopy     ; the packet to Srec
  jp sLocate

; Find the packet at HL's key, or else
; insert the packet. A key already
; present keeps its old payload: A=0,
; carry clear. A new record returns A=1
; with carry clear. Either way HL is at
; the record. With no room for a whole
; record it is A=2, carry set, and with
; invalid bounds A=3, carry set, and
; nothing changes. AF, BC, DE and HL
; change.

sEnter:
  call sCopy     ; the packet may be in
  call sLocate   ; the rows that move
  jr nc,sExist
  cp 1           ; absent, so insert
  jr z,sMissing
  scf            ; A=3 stays a failure
  ret

sExist:
  xor a          ; A=0, payload kept
  ret            ; HL at the record

; The new record goes at Smid, where
; sLocate stopped.

sMissing:
  ld (Smid),hl

; Is there room for one more record
; between Send and SLimit?

  ld hl,(SLimit)
  ld de,(Send)
  or a
  sbc hl,de      ; the free bytes
  ld bc,8        ; one record
  or a
  sbc hl,bc      ; less one record
  jr c,sFull     ; not a whole record

; Move the records from Smid to Send up
; eight bytes, from the top down since
; the two spans overlap.

  ld hl,(Send)
  ld de,(Smid)
  or a
  sbc hl,de      ; the bytes to move
  ld b,h         ; BC = that count
  ld c,l
  ld a,b
  or c           ; none, at the end?
  jr z,sStore    ; LDDR can't move 0
  ld hl,(Send)
  ld de,7        ; the last byte's new
  add hl,de      ; place
  ex de,hl
  ld hl,(Send)
  dec hl         ; the last byte now
  lddr           ; open the gap

sStore:
  ld hl,Srec     ; the packet's copy
  ld de,(Smid)   ; into the gap
  ld bc,8        ; the whole packet
  ldir
  ld hl,(Send)
  ld de,8        ; one record more
  add hl,de
  ld (Send),hl
  ld hl,(Smid)   ; HL = the new record
  jp retNz1      ; A 1, NZ, NC

sFull:
  ld a,2         ; the arena is full
  scf
  ret

; Copy the eight-byte packet at HL to
; Srec, before a search or a move that
; could overwrite it. A survives. BC,
; DE, HL and the flags change.

sCopy:
  ld de,Srec
  ld bc,8        ; key and payload
  ldir
  ret

; Check the bounds: SBase set, out of
; page zero, SBase <= Send <= SLimit,
; and the records between SBase and
; Send whole ones. Return A=0 and carry
; clear, or A=3 and carry set. Only the
; bound words are read. AF, DE and HL
; change.

sRange:
  ld hl,(SBase)
  ld a,h
  or a           ; never set up?
  jr z,siBad
  ld de,(Send)
  or a
  sbc hl,de      ; SBase <= Send?
  jr c,srLimit   ; below it
  jp nz,siBad    ; above it

srLimit:
  ld hl,(Send)
  ld de,(SLimit)
  or a
  sbc hl,de      ; Send <= SLimit?
  jr c,sralign   ; below it
  jp nz,siBad    ; above it

; The span must be a whole number of
; records.

sralign:
  ld hl,(Send)
  ld de,(SBase)
  or a
  sbc hl,de      ; the span's size
  ld a,l
  and 7          ; a part record?
  jp nz,siBad
  xor a          ; A=0, carry clear
  ret

; Binary search for Srec's key between
; SBase and Send. Return A=0 and carry
; clear with HL at the record, or A=1
; and carry set with HL at the first
; record whose key is greater, where it
; would be inserted. Invalid bounds give
; A=3, carry set. The midpoint is Slo
; plus half the span, cut to a whole
; record, so no sum can wrap. AF, BC, DE
; and HL change.

sLocate:
  call sRange
  ret c          ; invalid bounds
  ld hl,(SBase)
  ld (Slo),hl    ; search all of it
  ld hl,(Send)
  ld (Shi),hl    ; the upper bound

sLoop:
  ld hl,(Shi)
  ld de,(Slo)
  or a           ; Shi less Slo
  sbc hl,de      ; the span left
  ld a,h
  or l           ; nothing left?
  jr z,sAbsent
  srl h          ; half of it
  rr l
  ld a,l
  and $F8        ; a whole record
  ld l,a
  add hl,de      ; the midpoint
  ld (Smid),hl
  ld de,Srec     ; the key sought
  ld b,4         ; four key bytes

sCmp:
  ld a,(de)
  cp (hl)        ; sought against row
  jr c,slower
  jr nz,sHigher
  inc de
  inc hl
  djnz sCmp      ; equal so far
  ld hl,(Smid)   ; all four agree
  xor a          ; A=0, carry clear
  ret

slower:
  ld hl,(Smid)   ; below the midpoint
  ld (Shi),hl
  jr sLoop

sHigher:
  ld hl,(Smid)   ; above the midpoint:
  ld de,8        ; past this record
  add hl,de
  ld (Slo),hl
  jr sLoop

sAbsent:
  ld hl,(Slo)    ; where it would go
  ld a,1         ; A=1, absent
  scf
  ret
SBase:    DW    0
Send:     DW    0
SLimit:   DW    0
Slo:      DW    0
Shi:      DW    0
Smid:     DW    0
Srec:     DS    8
