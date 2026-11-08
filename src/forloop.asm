; FOR and NEXT. The loop state lives in
; run-time frames, as in Microsoft
; BASIC, so NEXT may appear anywhere and
; finds its loop by variable when it
; runs.

; Lower FOR with HL after its token. The
; variable must be an unsuffixed f32
; scalar: % and array elements are
; SYNTAX and $ is TYPE MISMATCH. Assign
; the start, then keep the limit and
; push the frame with the step, so the
; body runs at least once. Main
; registers change.

TRYFOR:
  call NAMEKEY   ; control variable
  jp c,SYNERR
  ld (TARGTYPE),a
  ld a,(hl)
  cp '('         ; array element
  jp z,SYNERR
  ld a,(TARGTYPE)
  cp 1           ; integer variable
  jp z,SYNERR
  cp 2           ; string variable
  jp z,TYPERR
  call NISST     ; read-only ST
  jp z,SYNERR
  ld a,(hl)
  cp $B2         ; tokenized equals
  jp nz,SYNERR
  xor a          ; f32 scalar
  call VCELL
  ld (FORCELL),de
  ld a,1         ; frames need control
  ld (MODCTRL),a
  ld (MODGO),a   ; errors use transfer
  push hl        ; source cursor
  ld a,128+16+4+1
  call XPSELECT  ; FOR, compare, add
  pop hl
  inc hl         ; past equals
  call FXPR      ; start value
  ld (SRCCELL),de
  ld de,(FORCELL)
  ld (TARGCELL),de
  push hl        ; source cursor
  call NCOPYVAL  ; variable = start
  call XPEMPTY   ; release the slot
  pop hl
  call SPACES
  cp $A4         ; TO
  jp nz,SYNERR
  inc hl
  call FXPR      ; limit
  push hl
  ld a,$21       ; LD HL,limit slot
  call EMIT
  call WORDOUT
  ld de,FR_LIM   ; FORLIM keeps it
  call FORCALL
  call XPEMPTY   ; release the slot
  pop hl
  call SPACES
  ld de,0        ; no STEP: 1 is used
  cp $A9         ; STEP
  jr nz,FORPUSHE
  inc hl
  call FXPR      ; step value

FORPUSHE:
  push hl
  push de        ; step slot or zero
  call XPEMPTY   ; bytes stay put
  pop de
  ld a,$11       ; LD DE,step or zero
  call EMIT
  call WORDOUT
  ld a,$21       ; LD HL,variable cell
  call EMIT
  ld de,(FORCELL)
  call WORDOUT
  ld de,FR_PSH   ; FORPUSH enters body
  call FORCALL
  pop hl
  jp NEXTSTMT

; Lower NEXT with HL after its token.
; Bare NEXT closes the innermost loop;
; listed variables are closed in turn,
; left to right. A variable with no loop
; is NEXT WITHOUT FOR at run time. Main
; registers change.

TRYNEXT:
  ld a,1         ; frames need control
  ld (MODCTRL),a
  ld (MODGO),a   ; errors use transfer
  push hl        ; source cursor
  ld a,128+16+4+1
  call XPSELECT  ; FOR, compare, add
  pop hl
  call SPACES
  or a           ; bare NEXT at line end
  jr z,NXBARE
  cp ':'         ; bare NEXT before :
  jr z,NXBARE

NXLOOP:
  call NAMEKEY   ; listed variable
  jp c,SYNERR
  ld b,a         ; its kind
  ld a,(hl)
  cp '('         ; array element
  jp z,SYNERR
  ld a,b         ; kind for VCELL
  call VCELL     ; its cell
  push hl
  call NXEMIT    ; LD HL,cell: NEXT
  pop hl
  call SPACES
  cp ','         ; another variable
  jp nz,NEXTSTMT
  inc hl         ; past the comma
  call SPACES
  jr NXLOOP

NXBARE:
  push hl        ; source cursor
  ld de,0        ; innermost loop
  call NXEMIT
  pop hl
  jp NEXTSTMT

; Emit LD HL,DE then CALL FORNEXT. Main
; registers change.

NXEMIT:
  ld a,$21       ; LD HL,cell or zero
  call EMIT
  call WORDOUT
  ld de,FR_NXT

; Emit CALL to the FOR module's entry at
; offset DE. Main registers change.

FORCALL:
  ld a,$CD       ; CALL FOR module
  call EMIT
  ld hl,(NOUTFOR)
  add hl,de      ; relocated entry
  ex de,hl
  jp WORDOUT

; Compile the expression at HL into slot
; 0 and return DE at its payload and HL
; after it. A malformed or unsupported
; expression ends compilation with its
; error. Main registers change.

FXPR:
  call FXPRANY
  ld a,(XPRTYPE)
  or a           ; a number?
  jp nz,TYPERR
  ret

; As FXPR, of either type, leaving the
; type in XPRTYPE.

FXPRANY:
  call SPACES
  ld (XPSOURCE),hl
  call XPRUN     ; slot 0 holds it
  cp 4
  jp z,OVERR     ; literal overflow wins
  cp 1
  jp z,SYNERR
  cp 3
  jp z,CAPACITY  ; bounded parser
  or a
  jp nz,SLICE    ; unimplemented form
  ret
