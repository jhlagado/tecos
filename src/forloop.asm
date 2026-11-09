; FOR and NEXT. The loop state lives in
; run-time frames, as in Microsoft
; BASIC, so NEXT may appear anywhere and
; finds its loop by variable when it
; runs.

; Lower FOR with HL after its token. The
; variable is an f32 or integer scalar:
; array elements are SYNTAX and $ is
; TYPE MISMATCH. Assign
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
  ld (FORKIND),a
  cp 2           ; string variable
  jp z,TYPERR
  call NISST     ; read-only ST
  jp z,SYNERR
  ld a,(hl)
  cp $B2         ; tokenized equals
  jp nz,SYNERR
  ld a,(FORKIND)
  call VCELL     ; its cell
  ld (FORCELL),de
  call FORUSE    ; FOR and what it uses
  inc hl         ; past equals
  call FXPR      ; start value
  ld (SRCCELL),de
  ld de,(FORCELL)
  ld (TARGCELL),de
  push hl        ; source cursor
  ld a,(FORKIND)
  or a           ; an integer?
  jr nz,FORSTI
  call NCOPYVAL  ; variable = start
  jr FORSTD

FORSTI:
  ld de,(SRCCELL)
  call LDHLW     ; LD HL,slot
  ld de,(FORCELL)
  call LDDEW     ; LD DE,integer cell
  ld de,I6_TOI   ; F32I16 checks it
  call I16CALL

FORSTD:
  call XPEMPTY   ; release the slot
  pop hl
  call SPACES
  cp $A4         ; TO
  jp nz,SYNERR
  inc hl
  call FXPR      ; limit
  push hl
  call LDHLW     ; LD HL,limit slot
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
  call LDDEW     ; LD DE,step or zero
  ld de,(FORCELL)
  call LDHLW     ; LD HL,variable cell
  ld de,FR_PSH   ; FORPUSH enters body
  ld a,(FORKIND)
  or a           ; an integer?
  jr z,FORPSHE
  ld de,FR_PSI   ; FORPUSHI for one

FORPSHE:
  call FORCALL
  jp POPNXT      ; next statement

; Lower NEXT with HL after its token.
; Bare NEXT closes the innermost loop;
; listed variables are closed in turn,
; left to right. A variable with no loop
; is NEXT WITHOUT FOR at run time. Main
; registers change.

TRYNEXT:
  call FORUSE    ; FOR and what it uses
  call SPACES
  call ENDST     ; a bare NEXT?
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
  jp POPNXT      ; next statement

; Emit LD HL,DE then CALL FORNEXT. Main
; registers change.

NXEMIT:
  call LDHLW     ; LD HL,cell or zero
  ld de,FR_NXT

; Emit CALL to the FOR module's entry at
; offset DE. Main registers change.

FORCALL:
  ld hl,(NOUTFOR)
  jp CALLREL     ; relocated entry

; Select the FOR module and what it
; uses: control frames, transfer for
; errors, compare, add and the integer
; conversions. HL survives.

FORUSE:
  ld a,1         ; frames need control
  ld (MODCTRL),a
  ld (MODGO),a   ; errors use transfer
  push hl        ; source cursor
  ld a,128+64+16+8+4+1
  call XPSELECT  ; FOR, compare, add
  pop hl         ; source cursor
  ret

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

; Turn parser status A into its error:
; 4 is OVERFLOW, 1 SYNTAX, 3 capacity
; and any other nonzero value not yet
; implemented. Zero returns with DE and
; HL as they were.

XPSTAT:
  cp 4
  jp z,OVERR     ; literal overflow wins
  cp 1
  jp z,SYNERR
  cp 3
  jp z,CAPACITY  ; bounded parser
  or a
  jp nz,SLICE    ; unimplemented form
  ret
