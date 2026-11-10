; The symbol arena: a sorted array of
; eight-byte records from SBASE to SEND,
; which may grow up to SLIMIT. A record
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
; first copy it to SREC, so the packet
; may lie anywhere, even in the arena.
; Results come in A and the carry:
;   A=0, carry clear: found, HL at it
;   A=1: absent (see each routine)
;   A=2, carry set: the arena is full
;   A=3, carry set: invalid bounds
; SLO, SHI, SMID and SREC are private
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

SINIT:
  ld a,h
  or a           ; in page zero?
  jr z,SIBAD
  push hl        ; the base
  or a
  sbc hl,de      ; base against limit
  pop hl
  jr c,SIOK      ; below it
  jr nz,SIBAD    ; above it

SIOK:
  ld (SBASE),hl
  ld (SEND),hl   ; no records yet
  ld (SLIMIT),de
  xor a          ; A=0, carry clear
  ret

SIBAD:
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

SLOOKUP:
  call SCOPY     ; the packet to SREC
  jp SLOCATE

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

SENTER:
  call SCOPY     ; the packet may be in
  call SLOCATE   ; the rows that move
  jr nc,SEXIST
  cp 1           ; absent, so insert
  jr z,SMISSING
  scf            ; A=3 stays a failure
  ret

SEXIST:
  xor a          ; A=0, payload kept
  ret            ; HL at the record

; The new record goes at SMID, where
; SLOCATE stopped.

SMISSING:
  ld (SMID),hl

; Is there room for one more record
; between SEND and SLIMIT?

  ld hl,(SLIMIT)
  ld de,(SEND)
  or a
  sbc hl,de      ; the free bytes
  ld bc,8        ; one record
  or a
  sbc hl,bc      ; less one record
  jr c,SFULL     ; not a whole record

; Move the records from SMID to SEND up
; eight bytes, from the top down since
; the two spans overlap.

  ld hl,(SEND)
  ld de,(SMID)
  or a
  sbc hl,de      ; the bytes to move
  ld b,h         ; BC = that count
  ld c,l
  ld a,b
  or c           ; none, at the end?
  jr z,SSTORE    ; LDDR can't move 0
  ld hl,(SEND)
  ld de,7        ; the last byte's new
  add hl,de      ; place
  ex de,hl
  ld hl,(SEND)
  dec hl         ; the last byte now
  lddr           ; open the gap

SSTORE:
  ld hl,SREC     ; the packet's copy
  ld de,(SMID)   ; into the gap
  ld bc,8        ; the whole packet
  ldir
  ld hl,(SEND)
  ld de,8        ; one record more
  add hl,de
  ld (SEND),hl
  ld hl,(SMID)   ; HL = the new record
  ld a,1         ; A=1, carry clear
  or a
  ret

SFULL:
  ld a,2         ; the arena is full
  scf
  ret

; Copy the eight-byte packet at HL to
; SREC, before a search or a move that
; could overwrite it. A survives. BC,
; DE, HL and the flags change.

SCOPY:
  ld de,SREC
  ld bc,8        ; key and payload
  ldir
  ret

; Check the bounds: SBASE set, out of
; page zero, SBASE <= SEND <= SLIMIT,
; and the records between SBASE and
; SEND whole ones. Return A=0 and carry
; clear, or A=3 and carry set. Only the
; bound words are read. AF, DE and HL
; change.

SRANGE:
  ld hl,(SBASE)
  ld a,h
  or a           ; never set up?
  jr z,SIBAD
  ld de,(SEND)
  or a
  sbc hl,de      ; SBASE <= SEND?
  jr c,SRLIMIT   ; below it
  jp nz,SIBAD    ; above it

SRLIMIT:
  ld hl,(SEND)
  ld de,(SLIMIT)
  or a
  sbc hl,de      ; SEND <= SLIMIT?
  jr c,SRALIGN   ; below it
  jp nz,SIBAD    ; above it

; The span must be a whole number of
; records.

SRALIGN:
  ld hl,(SEND)
  ld de,(SBASE)
  or a
  sbc hl,de      ; the span's size
  ld a,l
  and 7          ; a part record?
  jp nz,SIBAD
  xor a          ; A=0, carry clear
  ret

; Binary search for SREC's key between
; SBASE and SEND. Return A=0 and carry
; clear with HL at the record, or A=1
; and carry set with HL at the first
; record whose key is greater, where it
; would be inserted. Invalid bounds give
; A=3, carry set. The midpoint is SLO
; plus half the span, cut to a whole
; record, so no sum can wrap. AF, BC, DE
; and HL change.

SLOCATE:
  call SRANGE
  ret c          ; invalid bounds
  ld hl,(SBASE)
  ld (SLO),hl    ; search all of it
  ld hl,(SEND)
  ld (SHI),hl    ; the upper bound

SLOOP:
  ld hl,(SHI)
  ld de,(SLO)
  or a           ; SHI less SLO
  sbc hl,de      ; the span left
  ld a,h
  or l           ; nothing left?
  jr z,SABSENT
  srl h          ; half of it
  rr l
  ld a,l
  and $F8        ; a whole record
  ld l,a
  add hl,de      ; the midpoint
  ld (SMID),hl
  ld de,SREC     ; the key sought
  ld b,4         ; four key bytes

SCMP:
  ld a,(de)
  cp (hl)        ; sought against row
  jr c,SLOWER
  jr nz,SHIGHER
  inc de
  inc hl
  djnz SCMP      ; equal so far
  ld hl,(SMID)   ; all four agree
  xor a          ; A=0, carry clear
  ret

SLOWER:
  ld hl,(SMID)   ; below the midpoint
  ld (SHI),hl
  jr SLOOP

SHIGHER:
  ld hl,(SMID)   ; above the midpoint:
  ld de,8        ; past this record
  add hl,de
  ld (SLO),hl
  jr SLOOP

SABSENT:
  ld hl,(SLO)    ; where it would go
  ld a,1         ; A=1, absent
  scf
  ret
SBASE:    DW    0
SEND:     DW    0
SLIMIT:   DW    0
SLO:      DW    0
SHI:      DW    0
SMID:     DW    0
SREC:     DS    8
