; FOR and NEXT, and FXPR and XPSTAT,
; the expression entry the other
; statements share. The loop state lives
; in run-time frames in the control
; arena, as in Microsoft BASIC, so NEXT
; may appear anywhere and finds its loop
; by variable when it runs. A frame
; holds the variable's cell, the body's
; address, the FOR line, the f32 limit
; and the f32 step, as fornext.asm in
; src/runtime describes.

; Code is emitted through EMIT, WORDOUT
; and LDHLW (RST 1, 2 and 5). Each
; advances POS and may write a record
; through the BDOS, so IX, IY and the
; alternates may change. Pass 1 writes
; nothing, but every sequence has the
; same length in both passes. XPEMPTY
; emits the reset of the run-time slot
; top, so slot 0 is free again.

; Compile FOR with HL after its token.
; The variable is an f32 or integer
; scalar: an element is SYNTAX and a
; string TYPE MISMATCH, as is a string
; start, limit or step. The code stores
; the start, keeps the limit, then
; pushes the frame, whose return enters
; the body, so the body runs at least
; once. A missing = or TO is SYNTAX.
; Jumps on to the next statement. Main
; registers change.

TRYFOR:
  call NAMEKS    ; A = the kind
  ld (TARGTYPE),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,SYNERR
  ld a,(TARGTYPE)
  ld (FORKIND),a
  cp 2           ; a string variable
  jp z,TYPERR
  ld a,(hl)
  cp $B2         ; the = token
  jp nz,SYNERR
  ld a,(FORKIND)
  call VCELL     ; DE = its cell
  ld (FORCELL),de
  call FORUSE    ; the FOR module
  inc hl         ; past =
  call FORSHRT   ; a constant FOR?
  call FXPR      ; the start in slot 0
  ld (SRCCELL),de
  ld de,(FORCELL)
  ld (TARGCELL),de
  push hl        ; the source cursor
  ld a,(FORKIND)
  or a           ; an integer?
  jr nz,FORSTI
  call NCOPYVAL  ; variable = start
  jr FORSTD

; An integer variable takes the floor
; of the start, which must fit 16 bits
; or it is ILLEGAL QUANTITY.

FORSTI:
  ld de,(SRCCELL)
  rst $28        ; LD HL,start slot
  ld de,(FORCELL)
  call LDDEW     ; LD DE,integer cell
  ld de,I6_TOI   ; CALL F32I16
  call I16CALL

; The limit's parse resets the slot top
; before it, so the start's slot needs
; no reset of its own.

FORSTD:
  pop hl
  call EXPECT    ; the TO token
  DB $A4
  call FXPR      ; the limit in slot 0
  push hl

; FORLIM copies the limit out of the
; slot at run time, so the step can
; use slot 0 after it. The step's parse,
; or FORPUSHE without one, resets the
; slot top.

  rst $28        ; LD HL,limit slot
  ld de,FR_LIM   ; CALL FORLIM
  call FORCALL
  pop hl
  rst $20
  ld de,0        ; zero means STEP 1
  cp $A9         ; the STEP token?
  jr nz,FORPUSHE
  inc hl         ; past STEP
  call FXPR      ; the step in slot 0

; The body starts with no slots in use.
; Resetting the slot top leaves the
; step's bytes in place for FORPUSH to
; copy.

FORPUSHE:
  push hl
  push de        ; step slot or zero
  call XPEMPTY
  pop de
  call LDDEW     ; LD DE,step or zero
  ld de,(FORCELL)
  rst $28        ; LD HL,variable cell
  ld de,FR_PSH   ; CALL FORPUSH
  ld a,(FORKIND)
  or a           ; an f32 variable?
  jr z,FORPSHE
  ld de,FR_PSI   ; CALL FORPUSHI

FORPSHE:
  call FORCALL
  jp POPNXT      ; next statement

; The short form, for an integer
; variable whose start is digits up to
; 32767, then TO and a limit of digits
; that ends the statement: the slot
; reset, CALL FORCONST, the cell, the
; start and the limit's f32, 12 bytes
; where the long form takes 45. The
; same values reach the same frame.
; Any other FOR returns with HL after
; the =, for the long form. Main
; registers change.

FORSHRT:
  ld a,(FORKIND)
  or a           ; an f32 variable?
  ret z
  push hl        ; the cursor after =
  rst $20
  call INTDIGS   ; DE = the start
  jr c,FSNO
  bit 7,d        ; past 32767?
  jr nz,FSNO
  ld (SRCCELL),de
  rst $20
  cp $A4         ; the TO token?
  jr nz,FSNO
  inc hl
  rst $20
  push hl        ; the limit's digits
  call INTDIGS
  pop de         ; DE = the first
  jr c,FSNO
  ld a,l
  sub e          ; their count
  ld b,a
  rst $20        ; the byte after
  or a           ; the line's end?
  jr z,FSYES
  cp ':'         ; the next statement?
  jr z,FSYES
  cp $CC         ; ELSE?
  jr nz,FSNO

; This is the whole statement: drop
; the cursor and the return, and keep
; the statement's end for POPNXT.

FSYES:
  pop af         ; the cursor after =
  pop af         ; TRYFOR's return
  push hl        ; the statement's end
  ex de,hl       ; HL = the limit
  call NLPARSE   ; NLVALUE = its f32
  call XPEMPTY   ; the slot reset
  ld de,FR_CON   ; CALL FORCONST
  call FORCALL
  ld de,(FORCELL)
  rst $10        ; the cell
  ld de,(SRCCELL)
  rst $10        ; the start
  call NLVOUT    ; the limit
  jp POPNXT      ; next statement

FSNO:
  pop hl         ; the cursor after =
  ret

; Compile NEXT with HL after its token.
; Bare NEXT closes the innermost loop.
; Each listed variable gets its own
; FORNEXT call, left to right, as NEXT
; I followed by NEXT J would. An element
; is SYNTAX. A variable with no open
; loop is NEXT WITHOUT FOR at run time.
; Jumps on to the next statement. Main
; registers change.

TRYNEXT:
  call FORUSE    ; the FOR module
  call SPENDST   ; no variable?
  jr z,NXBARE

NXLOOP:
  call NAMEKS    ; A = the kind
  ld b,a         ; kept for VCELL
  ld a,(hl)
  cp '('         ; an array element
  jp z,SYNERR
  ld a,b         ; the kind
  call VCELL     ; DE = its cell
  push hl
  call NXEMIT    ; NEXT this variable
  pop hl
  rst $20
  cp ','         ; another variable?
  jp nz,NEXTSTMT
  inc hl         ; past the comma
  rst $20
  jr NXLOOP

NXBARE:
  push hl        ; POPNXT takes it back
  ld de,0        ; the innermost loop
  call NXEMIT
  jp POPNXT      ; next statement

; Emit LD HL,DE then CALL FORNEXT. DE is
; the variable's cell, or zero for the
; innermost loop. Main registers change.

NXEMIT:
  rst $28        ; LD HL,cell or zero
  ld de,FR_NXT   ; CALL FORNEXT

; Emit a CALL to the FOR module's entry
; at offset DE, relocated by its base
; in NOUTFOR. Main registers change.

FORCALL:
  ld hl,(NOUTFOR)
  jp CALLREL     ; CALL base+DE

; Select the FOR module and what it
; needs: control frames, the transfer
; module that raises its errors, and the
; math groups below. Pass 1 records
; them. A later pass that asks for more
; is CHANGED, as XPSELECT. HL survives.

FORUSE:
  call SETCTRL   ; frames need control

; FOR 128, conversions 64, compare 16,
; floor 8, the slot arena 4 and the
; binary core 1.

  push hl        ; the source cursor
  ld a,128+64+16+8+4+1
  call XPSELECT
  pop hl         ; the source cursor
  ret

; Compile the expression at HL, after
; spaces, into slot 0. Return DE at the
; slot's value and HL after the
; expression. A string is TYPE MISMATCH,
; and a parser failure is its error, as
; XPSTAT. Main registers change.

FXPR:
  call FXPRANY
  ld a,(XPRTYPE)
  or a           ; not a number?
  jp nz,TYPERR
  ret

; As FXPR, of either type, leaving the
; type in XPRTYPE: zero for a number.

FXPRANY:
  rst $20
  ld (XPSOURCE),hl
  call XPRUN     ; A = the status

; Turn parser status A into its error.
; 4 is a literal out of range, OVERFLOW,
; 1 SYNTAX and 3 a parser limit,
; CAPACITY. Any other nonzero status is
; a form this compiler does not take,
; SLICE's "Not implemented". Zero
; returns with DE and HL unchanged.

XPSTAT:
  cp 4           ; a literal too large
  jp z,OVERR
  cp 1
  jp z,SYNERR
  cp 3
  jp z,CAPACITY  ; a parser limit
  or a
  jp nz,SLICE    ; a form not taken
  ret
