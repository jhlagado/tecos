; Compiler scalar binding. Symbols live
; in the arena STINIT sets up in
; lines.asm. Scalar string descriptors
; emit after code.

; Resolve f32/string scalar DE/Akind.
; preserving source cursor HL. Reject
; arrays and selected timer identities.
; Inventory only in pass1; later lookup
; must find the frozen key. Return DE
; cell address (zero until pass1 binds
; it after the runtime).
; Other main registers/flags change.
; Owned packet is compiler scratch.

VCELL:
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

VSPACE:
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
  ld (CVROW),hl  ; the symbol row
  ld de,4        ; cell address field
  add hl,de      ; advance within arena
  ld e,(hl)      ; cell address low byte
  inc hl         ; word high byte
  ld d,(hl)      ; native cell or zero
  pop hl         ; source boundary
  ret

; Resolve the cell of the array named
; DE of kind A, as VCELL does. It holds
; the array's block address, zero until
; DIM or first use. Arrays have their
; own namespace.

ACELL:
  ld (CVPACK+2),a
  push hl        ; keep source boundary
  ld (CVPACK),de
  ld a,1         ; array namespace
  jr VSPACE

; Find or make the symbol row of INPUT
; statement number DE, in namespace 5,
; which holds no cell: its auxiliary
; word records where the statement
; ends. The row is left in CVROW.

ICELL:
  xor a          ; no kind
  ld (CVPACK+2),a
  push hl        ; keep source boundary
  ld (CVPACK),de
  ld a,5         ; statement namespace
  jr VSPACE

; Resolve the 3-byte cell of the DEF FN
; function named DE, as VCELL does; its
; row is left in CVROW. Functions have
; their own namespace, 4.

FCELL:
  xor a          ; numeric
  ld (CVPACK+2),a
  push hl        ; keep source boundary
  ld (CVPACK),de
  ld a,4         ; function namespace
  jr VSPACE

; Append zeroed static scalar cells.
; Pass1 binds each address; pass2 checks
; it. Records are
; frozen now, so their sorted pointers
; remain stable. Main registers change;
; EMIT owns checked output publication.

VCELLS:
  xor a          ; all but strings
  call VCSWEEP
  ld hl,(POS)
  ld (STRCELL0),hl
  ld a,1         ; string variables
  call VCSWEEP
  ld hl,(POS)
  ld de,(STRCELL0)
  or a           ; clear borrow
  sbc hl,de      ; their bytes
  ld (STRCLEN),hl
  ret

; Emit the cells of one phase: A is 1
; for string variables and 0 for the
; rest.

VCSWEEP:
  ld (VCPHASE),a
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
  inc hl
  inc hl         ; kind field
  ld a,(hl)
  inc hl
  ld c,a         ; kind
  ld a,(hl)      ; namespace field
  cp 5           ; a statement row?
  jr z,VCNEXT    ; it has no cell
  or c
  cp 2           ; a string variable?
  ld a,1
  jr z,VCPH
  xor a

VCPH:
  ld hl,VCPHASE
  cp (hl)        ; in this phase?
  jr nz,VCNEXT
  ld hl,(CVITER)
  ld de,4        ; cell address field
  add hl,de      ; address payload field
  ld a,(PASS)    ; current compiler scan
  cp 1           ; bind before emission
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
  ld hl,(CVITER)
  ld de,2        ; scalar kind field
  add hl,de
  ld b,(hl)      ; 0 f32, 1 integer
  inc hl         ; namespace field
  ld a,(hl)
  or a           ; an array?
  jr z,VCSCAL
  ld b,1         ; a block pointer
  cp 4           ; a function?
  jr nz,VCSCAL
  ld b,2         ; its 3-byte cell

VCSCAL:
  xor a          ; zero cell
  call EMIT
  call EMIT      ; integers take two
  dec b
  jr z,VCNEXT
  call EMIT      ; descriptors three
  inc b
  jr nz,VCNEXT
  call EMIT      ; f32 values four

VCNEXT:

; current symbol row

  ld hl,(CVITER)
  ld de,8        ; next sorted symbol
  add hl,de      ; advance within arena

; stable frozen cursor

  ld (CVITER),hl
  jp VCLOOP
