; Sorted editor-source index. Each entry
; holds line u16, raw record u24, record
; offset u8 and physical length u16.
; Callers supply the arena; this module
; neither allocates files nor calls
; BDOS. Table storage is released before
; the compiler's semantic tables are
; built.

; Initialize an empty index at DE with
; exclusive ceiling HL. Carry clear and
; A zero mean success; carry set and A
; one mean an inverted interval; prior
; state survives refusal. Equal
; bounds make a valid zero-capacity
; arena. Caller owns the arena and must
; keep it disjoint from code, stack,
; module state and input records.
; Changes AF, DE and HL; BC survives.

NINIT:
  push hl        ; keep proposed ceiling
  or a           ; unsigned comparison
  sbc hl,de      ; ceiling minus base
  pop hl
  jp c,NFULL     ; preserve prior state
  ld (NBASE),de  ; caller-owned arena
  ld (NEND),de   ; no retained lines
  ld (NLIMIT),hl
  xor a          ; valid empty index
  ret

; Insert/replace entry HL when A is one,
; or delete its numbered line when A is
; zero. Copy the eight input bytes
; before moving the index. Input must
; not alias table or scratch state. Only
; line numbers 0..63999 are accepted.
; Return A zero/carry clear on success,
; one/set on capacity, two/set on
; invalid input. Failure leaves table
; bytes and NEND unchanged. Changes AF,
; BC, DE and HL. Initialize successfully
; first; keep pointers and ordering
; intact. No BDOS or reentrancy.

NEDIT:
  cp 2           ; two editor operations
  jp nc,NBAD
  ld (NMODE),a   ; zero deletes a line
  ld de,NENTRY
  ld bc,8        ; copy before shifts
  ldir
  ld hl,(NENTRY)
  ld a,h
  cp $FA         ; reject line 64000 up
  jp nc,NBAD
  call NSEEK     ; sorted gap or match
  ld (NPOS),hl   ; shifts may change HL
  jr c,NABSENT
  ld a,(NMODE)
  or a           ; found replacement?
  jr z,NDELETE
  jr NCOPY       ; replace in place

NABSENT:
  ld a,(NMODE)
  or a           ; absent deletion is OK
  ret z
  ld hl,(NEND)
  ld de,8        ; exactly one new entry
  add hl,de
  jp c,NFULL     ; no wrapped arena end
  ld (NNEW),hl   ; check before shifting
  ex de,hl
  ld hl,(NLIMIT)
  or a           ; exclusive end check
  sbc hl,de
  jp c,NFULL     ; exact fit is allowed
  ld hl,(NEND)
  ld de,(NPOS)
  or a
  sbc hl,de      ; suffix bytes to shift
  ld b,h
  ld c,l
  ld a,b         ; full 16-bit count
  or c           ; zero skips LDDR
  jr z,NGROW
  ld hl,(NEND)
  ld de,7        ; last destination byte
  add hl,de
  ex de,hl
  ld hl,(NEND)
  dec hl         ; last occupied byte
  lddr           ; move overlap backward

NGROW:
  ld hl,(NNEW)
  ld (NEND),hl   ; publish new end

NCOPY:
  ld hl,NENTRY
  ld de,(NPOS)
  ld bc,8        ; all locator fields
  ldir
  xor a          ; success, carry clear
  ret

; Delete an existing entry. The suffix
; moves toward lower addresses; the old
; last entry becomes unowned storage.
; Called only after NSEEK found NPOS.
; Returns the NEDIT success contract.

NDELETE:
  ld hl,(NPOS)
  ld de,8        ; first following entry
  add hl,de
  push hl        ; retain source address
  ex de,hl
  ld hl,(NEND)
  or a
  sbc hl,de      ; suffix byte count
  ld b,h
  ld c,l
  pop hl
  ld a,b         ; full 16-bit count
  or c           ; zero skips LDIR
  jr z,NSHRINK
  ld de,(NPOS)
  ldir           ; overlap moves forward

NSHRINK:
  ld hl,(NEND)
  ld de,8        ; release one entry
  or a
  sbc hl,de
  ld (NEND),hl
  xor a          ; deletion succeeded
  ret

; Find NENTRY's line in the sorted
; index. Return HL at its entry, carry
; clear, or at the insertion point,
; carry set. A linear scan uses constant
; scratch; raw edit time is bounded by
; M*N rather than an invented fixed time
; ceiling. Changes AF, DE and HL; BC
; survives.

NSEEK:
  ld hl,(NBASE)

NLOOK:
  ld de,(NEND)
  push hl
  or a           ; test end before read
  sbc hl,de
  pop hl
  jr z,NMISS     ; never read end marker
  ld e,(hl)      ; little-endian line
  inc hl
  ld d,(hl)
  dec hl
  push hl        ; retain table cursor
  ld hl,(NENTRY)
  or a           ; unsigned line order
  sbc hl,de
  pop hl
  ret z          ; equal: carry clear
  ret c          ; before larger line
  ld de,8        ; next complete entry
  add hl,de
  jr NLOOK

NMISS:
  scf            ; absent: append here
  ret

; NEDIT refusal exits. A distinguishes
; arena exhaustion from invalid input;
; neither path changes retained entries.

NFULL:
  ld a,1         ; capacity refusal
  scf
  ret

; Reject bad input before table writes.
; Return A two and carry set.

NBAD:
  ld a,2         ; bad operation or line
  scf
  ret
NBASE:    DW    0
NEND:     DW    0
NLIMIT:   DW    0
NPOS:     DW    0
NNEW:     DW    0
NMODE:    DB    0
NENTRY:   DS    8
