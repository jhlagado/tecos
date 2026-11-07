; Compiler symbol/line arena binding.
; Reuse the known retained editor count:
; four bytes per line first, then sorted
; eight-byte compiler symbols. Scalar
; string descriptors emit after code.

; Split the released editor arena into
; exact line capacity and remaining
; symbol space. No input; main registers
; change. Failure ends compilation.
; All objects stay below actual0006h.

STINIT:
  ld hl,(NEND)   ; old editor index end
  ld de,(NBASE)  ; old editor arena base
  or a           ; clear compare borrow
  sbc hl,de      ; retained count times8
  jp c,CHANGED
  ld a,l         ; test record alignment
  and 7          ; whole editor records
  jp nz,CHANGED
  srl h
  rr l           ; exact line bytes:4*N
  ld de,COMEND
  add hl,de      ; advance within arena
  jp c,CAPACITY

; retain arena split

  ld (VSTART),hl
  call LINIT     ; reset index state

; symbol arena base

  ld hl,(VSTART)

; line writes stop before symbols

  ld (NLIMIT),hl
  ld de,(6)      ; symbol arena limit
  call SINIT
  jp c,CAPACITY
  ret

; Resolve f32/string scalar DE/Akind.
; preserving source cursor HL. Reject
; arrays and selected timer identities.
; Inventory only in pass1; later lookup
; must find the frozen key. Return DE
; cell address (zero until pass2 binds).
; Other main registers/flags change.
; Owned packet is compiler scratch.

VCELL:
  cp 1           ; integer cells pending
  jp z,SLICE
  cp 3
  jp nc,CHANGED
  ld (CVPACK+2),a
  ld a,(hl)      ; source boundary byte
  cp '('         ; arrays still pending
  jp z,SLICE
  ld a,e         ; first canonical char
  cp 'T'         ; TI$ is excluded timer
  jr nz,VKEYOK
  ld a,d         ; second canonical char
  cp 'I'
  jp z,TIMEERR

VKEYOK:
  push hl        ; keep source boundary

; canonical name bytes

  ld (CVPACK),de
  xor a

; scalar namespace

  ld (CVPACK+3),a
  ld hl,0        ; address not bound yet

; unbound cell word

  ld (CVPACK+4),hl

; unused auxiliary word

  ld (CVPACK+6),hl
  ld hl,CVPACK   ; owned symbol packet
  ld a,(PASS)    ; current compiler scan
  cp 1           ; inventory is mutable
  jr nz,VFIND
  call SENTER    ; inventory get/insert
  jp c,CAPACITY
  jr VFOUND

VFIND:
  call SLOOKUP   ; frozen key lookup
  jp c,CHANGED   ; no late symbols

VFOUND:
  ld de,4        ; cell address field
  add hl,de      ; advance within arena
  ld e,(hl)      ; cell address low byte
  inc hl         ; word high byte
  ld d,(hl)      ; native cell or zero
  pop hl         ; source boundary
  ret

; Append zeroed static scalar cells.
; Pass2 binds each address; pass3 checks
; it. Pass1 only counts. Records are
; frozen now, so their sorted pointers
; remain stable. Main registers change;
; EMIT owns checked output publication.

VCELLS:
  ld hl,(SBASE)  ; first sorted symbol

; stable frozen cursor

  ld (CVITER),hl

VCLOOP:

; current symbol row

  ld hl,(CVITER)
  ld de,(SEND)   ; past last symbol
  or a           ; clear compare borrow
  sbc hl,de      ; all symbols visited?
  ret z
  jp nc,CHANGED

; current symbol row

  ld hl,(CVITER)
  ld de,4        ; cell address field
  add hl,de      ; address payload field
  ld a,(PASS)    ; current compiler scan
  cp 1
  jr z,VCZERO
  cp 2           ; bind before emission
  jr nz,VCCHECK
  ld de,(POS)    ; bind next image byte
  ld (hl),e      ; store cell low byte
  inc hl         ; word high byte
  ld (hl),d      ; store cell high byte
  jr VCZERO

VCCHECK:
  ld e,(hl)      ; cell address low byte
  inc hl         ; word high byte
  ld d,(hl)      ; cell high byte
  ld hl,(POS)    ; expected cell address
  or a           ; clear compare borrow
  sbc hl,de      ; cell address stable
  jp nz,CHANGED

VCZERO:
  xor a          ; empty descriptor
  call EMIT
  call EMIT
  call EMIT
  ld hl,(CVITER)
  ld de,2        ; scalar kind field
  add hl,de
  ld a,(hl)
  or a           ; f32 needs fourth zero
  jr nz,VCNEXT
  call EMIT

VCNEXT:

; current symbol row

  ld hl,(CVITER)
  ld de,8        ; next sorted symbol
  add hl,de      ; advance within arena

; stable frozen cursor

  ld (CVITER),hl
  jr VCLOOP
