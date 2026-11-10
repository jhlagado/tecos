; Binding names to cells. Every
; variable, array, DEF FN function and
; INPUT statement has a record in the
; symbol arena (SYMBOLS.ASM), whose
; payload's first word is its cell's
; address. Pass 1 enters each name as
; it is met. Its cells are only placed
; at the end of pass 1, after the
; runtime, by VCELLS, so in pass 1 every
; cell address reads as zero. Pass 2
; finds each name already there, with
; its real address, and a name not
; there means the source changed.

; Find the cell of the scalar named DE
; (E the first character, D the second
; or zero) of kind A: 0 f32, 1 integer,
; 2 string. HL is the source cursor
; after the name, and survives. A
; bracket there is an array, which the
; callers send to ACELL, so here it is
; SLICE. Return DE the cell's address,
; zero in pass 1, with its row in
; CVROW. A full arena is CAPACITY, and a
; kind above 2 or a name new in pass 2
; is CHANGED. AF and BC change.

VCELL:
  cp 3           ; a kind above string
  jp nc,CHANGED  ; is a compiler fault
  ld (CVPACK+2),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,SLICE
  push hl        ; the source cursor
  ld (CVPACK),de
  xor a          ; the scalar namespace

; Shared by all four: the namespace in
; A, the cursor on the stack. The
; payload starts at zero.

VSPACE:
  ld (CVPACK+3),a
  ld hl,0        ; a zero payload
  ld (CVPACK+4),hl
  ld (CVPACK+6),hl
  ld hl,CVPACK   ; the packet
  ld a,(PASS)
  cp 1           ; pass 1 may enter it
  jr nz,VFIND
  call SENTER    ; find or insert
  jp c,CAPACITY
  jr VFOUND      ; DE = its cell

VFIND:
  call SLOOKUP   ; it must be there
  jp c,CHANGED

VFOUND:
  ld (CVROW),hl  ; the symbol's row
  ld de,4        ; the cell word
  add hl,de
  ld e,(hl)      ; DE = the cell
  inc hl
  ld d,(hl)
  pop hl         ; the source cursor
  ret            ; HL as it was

; Find the cell of the array named DE of
; kind A, as VCELL does. Arrays have
; their own namespace, 1. The cell holds
; the address of the array's block,
; zero until DIM or its first use
; makes it.

ACELL:
  ld (CVPACK+2),a
  push hl        ; the source cursor
  ld (CVPACK),de
  ld a,1         ; array namespace
  jr VSPACE

; Find or enter the row of INPUT
; statement number DE, in namespace 5,
; as VCELL does. It has no cell: its
; auxiliary word records where the
; statement ends. The row is left in
; CVROW.

ICELL:
  xor a          ; no kind
  ld (CVPACK+2),a
  push hl        ; the source cursor
  ld (CVPACK),de
  ld a,5         ; statement namespace
  jr VSPACE

; Find the three-byte cell of the DEF FN
; function named DE, as VCELL does, in
; namespace 4. Its row is left in
; CVROW.

FCELL:
  xor a          ; numeric
  ld (CVPACK+2),a
  push hl        ; the source cursor
  ld (CVPACK),de
  ld a,4         ; function namespace
  jr VSPACE

; Find the three-byte cell of the call
; name DE, as FCELL does, with kind 3 in
; the function namespace, so it never
; meets a DEF FN of the same name.

CCELL:
  ld a,3         ; a call name
  ld (CVPACK+2),a
  push hl        ; the source cursor
  ld (CVPACK),de
  ld a,4         ; function namespace
  jr VSPACE

; Emit every cell, zeroed, at POS: first
; all but the string variables, then the
; string variables' descriptors, so
; STRCELL0 and STRCLEN give the string
; collector their address and size.
; Pass 1 binds each cell's address and
; pass 2 checks it, else CHANGED. No
; name is entered now, so no row moves.
; Cells go out through EMIT, so IX, IY
; and the alternates may change. Main
; registers change.

VCELLS:
  xor a          ; all but strings
  call VCSWEEP
  ld hl,(POS)
  ld (STRCELL0),hl
  ld a,1         ; string variables
  call VCSWEEP
  ld hl,(POS)
  ld de,(STRCELL0)
  or a
  sbc hl,de      ; their bytes
  ld (STRCLEN),hl
  ret

; Emit the cells of one sweep, in the
; arena's order: A is 1 for the string
; variables and 0 for the rest.

VCSWEEP:
  ld (VCPHASE),a
  ld hl,(SBASE)  ; the first row
  ld (CVITER),hl

VCLOOP:
  ld hl,(CVITER)
  ld de,(SEND)   ; past the last row
  or a
  sbc hl,de      ; every row seen?
  ret z          ; then done
  jp nc,CHANGED  ; past the end

; A statement row has no cell. A
; string variable is the one row whose
; kind OR namespace is 2.

  ld hl,(CVITER)
  inc hl
  inc hl         ; the kind
  ld a,(hl)
  inc hl
  ld c,a         ; C = the kind
  ld a,(hl)      ; the namespace
  cp 5           ; a statement row?
  jr z,VCNEXT
  or c
  cp 2           ; a string variable?
  ld a,1         ; 1: the string sweep
  jr z,VCPH
  xor a          ; 0: the other sweep

VCPH:
  ld hl,VCPHASE
  cp (hl)        ; in this sweep?
  jr nz,VCNEXT
  ld hl,(CVITER)
  ld de,4        ; the cell word
  add hl,de
  ld a,(PASS)
  cp 1           ; pass 1 binds it
  jr nz,VCCHECK
  ld de,(POS)    ; the cell goes here
  ld (hl),e
  inc hl
  ld (hl),d
  jr VCZERO      ; then zero it

VCCHECK:
  ld e,(hl)      ; DE = pass 1's address
  inc hl
  ld d,(hl)
  ld hl,(POS)
  or a
  sbc hl,de      ; the same here?
  jp nz,CHANGED

; B picks the cell's size: 0 for four
; bytes (f32), 1 for two (an integer or
; an array's block address), 2 for
; three (a string descriptor or a
; function's cell).

VCZERO:
  ld hl,(CVITER)
  ld de,2        ; the kind
  add hl,de
  ld b,(hl)      ; 0 f32, 1 integer
  inc hl
  ld a,(hl)      ; the namespace
  or a           ; a scalar?
  jr z,VCSCAL
  ld b,1         ; a block address
  cp 4           ; a function?
  jr nz,VCSCAL
  ld b,2         ; its 3-byte cell

VCSCAL:
  xor a          ; zero cell
  rst $08
  rst $08        ; integers take two
  dec b
  jr z,VCNEXT    ; two bytes only
  rst $08        ; descriptors three
  inc b
  jr nz,VCNEXT   ; three bytes only
  rst $08        ; f32 values four

VCNEXT:
  ld hl,(CVITER)
  ld de,8        ; the next row
  add hl,de
  ld (CVITER),hl
  jp VCLOOP      ; the next row
